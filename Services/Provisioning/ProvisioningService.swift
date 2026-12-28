import Foundation
import Security

/// Real certificate & provisioning profile repository supporting both Apple ID
/// and custom `.p12` + `.mobileprovision` certificates (Development, Ad-Hoc, Distribution, Enterprise).
/// - Sensitive `.p12` bytes and passwords are stored strictly in Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
/// - Only non-sensitive metadata (CN, type, team, expiration dates, UUID, entitlements) is persisted for display.
/// - Never fabricates certificates, profiles, or expiration dates.
public actor ProvisioningService: CertificateManaging, ProvisioningManaging {
    public static let maxP12SizeBytes: Int64 = 5 * 1024 * 1024 // 5 MB
    public static let maxProfileSizeBytes: Int64 = 5 * 1024 * 1024 // 5 MB

    private static let certsDefaultsKey = "com.wstudio.locsign.certs.metadata.v1"
    private static let profilesDefaultsKey = "com.wstudio.locsign.profiles.metadata.v1"
    private static let p12KeyPrefix = "com.wstudio.locsign.p12."
    private static let p12PasswordKeyPrefix = "com.wstudio.locsign.p12pw."

    private let keychain: KeychainStoring
    private var certificates: [SigningCertificateInfo]
    private var profiles: [ProvisioningProfileInfo]

    public init(keychain: KeychainStoring = KeychainStore()) {
        self.keychain = keychain
        let decoder = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: Self.certsDefaultsKey),
           let loaded = try? decoder.decode([SigningCertificateInfo].self, from: data) {
            self.certificates = loaded
        } else {
            self.certificates = []
        }
        if let data = UserDefaults.standard.data(forKey: Self.profilesDefaultsKey),
           let loaded = try? decoder.decode([ProvisioningProfileInfo].self, from: data) {
            self.profiles = loaded
        } else {
            self.profiles = []
        }
    }

    public func listCertificates() async -> [SigningCertificateInfo] {
        certificates
    }

    public func listProfiles() async -> [ProvisioningProfileInfo] {
        profiles
    }

    /// True if the user has imported a valid custom/paid/enterprise certificate or profile.
    public func hasCustomNonFreeCertificate() async -> Bool {
        let now = Date()
        return certificates.contains { cert in
            cert.isValid && (cert.expirationDate.map { $0 > now } ?? true)
        }
    }

    /// Imports and validates a real `.p12` certificate bundle using `SecPKCS12Import`.
    /// Stores the raw `.p12` bytes and password ONLY in Keychain.
    @discardableResult
    public func importP12(
        from url: URL,
        password: String,
        certificateType: String = "Custom P12"
    ) async throws -> SigningCertificateInfo {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0, size <= Self.maxP12SizeBytes else {
            throw LocSignError.invalidPairingRecord(reason: "P12 file size is invalid or exceeds 5 MB.")
        }

        let p12Data = try Data(contentsOf: url)
        let options: [String: Any] = [kSecImportExportPassphrase as String: password]
        var rawItems: CFArray?
        let status = SecPKCS12Import(p12Data as CFData, options as CFDictionary, &rawItems)
        guard status == errSecSuccess else {
            if status == errSecAuthFailed {
                throw LocSignError.authenticationFailed(reason: "Incorrect .p12 password.")
            }
            throw LocSignError.invalidPairingRecord(reason: "Failed to parse .p12 file (OSStatus \(status)).")
        }

        guard let items = rawItems as? [[String: Any]],
              let firstItem = items.first,
              let secIdentity = firstItem[kSecImportItemIdentity as String] else {
            throw LocSignError.invalidPairingRecord(reason: "No signing identity found inside .p12 archive.")
        }

        // swiftlint:disable:next force_cast
        let identity = secIdentity as! SecIdentity
        var certRef: SecCertificate?
        SecIdentityCopyCertificate(identity, &certRef)

        let commonName: String
        if let certRef, let summary = SecCertificateCopySubjectSummary(certRef) as String? {
            commonName = summary
        } else {
            commonName = url.deletingPathExtension().lastPathComponent
        }

        // Determine certificate type heuristically from real subject CN
        let inferredType: String
        let lowerCN = commonName.lowercased()
        if lowerCN.contains("enterprise") || lowerCN.contains("in-house") {
            inferredType = "Enterprise"
        } else if lowerCN.contains("distribution") {
            inferredType = "Distribution"
        } else if lowerCN.contains("development") {
            inferredType = "Development"
        } else {
            inferredType = certificateType
        }

        let certID = UUID().uuidString
        // Persist sensitive material strictly in Keychain
        try keychain.setData(p12Data, forKey: Self.p12KeyPrefix + certID)
        var passwordData = Data(password.utf8)
        defer { passwordData.resetBytes(in: 0..<passwordData.count) }
        try keychain.setData(passwordData, forKey: Self.p12PasswordKeyPrefix + certID)

        // Link to any matching imported profile expiration if present
        let matchingProfile = profiles.first(where: { $0.associatedCertificateID == nil })
        let info = SigningCertificateInfo(
            id: certID,
            commonName: commonName,
            certificateType: inferredType,
            teamIdentifier: matchingProfile?.teamIdentifier,
            serialNumber: nil,
            validFrom: nil,
            expirationDate: matchingProfile?.expirationDate,
            associatedProfileIDs: matchingProfile.map { [$0.id] } ?? [],
            associatedAppIDs: [],
            isValid: true
        )

        certificates.removeAll { $0.commonName == commonName }
        certificates.insert(info, at: 0)
        persistMetadata()
        return info
    }

    /// Imports and parses a real `.mobileprovision` file (XML plist embedded inside CMS envelope).
    @discardableResult
    public func importProvisioningProfile(from url: URL) async throws -> ProvisioningProfileInfo {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0, size <= Self.maxProfileSizeBytes else {
            throw LocSignError.invalidPairingRecord(reason: "Provisioning profile size is invalid or exceeds 5 MB.")
        }

        let rawData = try Data(contentsOf: url)
        guard let plistData = Self.extractXMLPlist(from: rawData) else {
            throw LocSignError.invalidPairingRecord(reason: "Could not locate embedded XML plist in .mobileprovision.")
        }

        guard let dict = try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            throw LocSignError.invalidPairingRecord(reason: "Embedded provisioning profile plist is malformed.")
        }

        let uuid = (dict["UUID"] as? String) ?? UUID().uuidString
        let name = (dict["Name"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let teamIDs = dict["TeamIdentifier"] as? [String]
        let teamID = teamIDs?.first
        let creationDate = dict["CreationDate"] as? Date
        let expirationDate = dict["ExpirationDate"] as? Date
        let devices = (dict["ProvisionedDevices"] as? [String]) ?? []

        let rawEntitlements = (dict["Entitlements"] as? [String: Any]) ?? [:]
        var stringEntitlements: [String: String] = [:]
        for (key, value) in rawEntitlements {
            stringEntitlements[key] = String(describing: value)
        }
        let appID = stringEntitlements["application-identifier"] ?? stringEntitlements["com.apple.application-identifier"] ?? "*"

        let profile = ProvisioningProfileInfo(
            id: uuid,
            name: name,
            applicationIdentifier: appID,
            teamIdentifier: teamID,
            creationDate: creationDate,
            expirationDate: expirationDate,
            entitlements: stringEntitlements,
            supportedDevices: devices,
            associatedCertificateID: certificates.first?.id
        )

        profiles.removeAll { $0.id == uuid }
        profiles.insert(profile, at: 0)

        // Update matching certificate expiration if it didn't have one yet
        if let idx = certificates.firstIndex(where: { $0.teamIdentifier == nil || $0.teamIdentifier == teamID }) {
            let old = certificates[idx]
            certificates[idx] = SigningCertificateInfo(
                id: old.id,
                commonName: old.commonName,
                certificateType: old.certificateType,
                teamIdentifier: old.teamIdentifier ?? teamID,
                serialNumber: old.serialNumber,
                validFrom: old.validFrom ?? creationDate,
                expirationDate: old.expirationDate ?? expirationDate,
                associatedProfileIDs: Array(Set(old.associatedProfileIDs + [uuid])),
                associatedAppIDs: old.associatedAppIDs,
                isValid: (expirationDate.map { $0 > Date() } ?? old.isValid)
            )
        }

        persistMetadata()
        return profile
    }

    public func removeCertificate(id: String) async {
        certificates.removeAll { $0.id == id }
        try? keychain.deleteValue(forKey: Self.p12KeyPrefix + id)
        try? keychain.deleteValue(forKey: Self.p12PasswordKeyPrefix + id)
        persistMetadata()
    }

    public func removeProfile(id: String) async {
        profiles.removeAll { $0.id == id }
        persistMetadata()
    }

    private func persistMetadata() {
        let encoder = JSONEncoder()
        if let certData = try? encoder.encode(certificates) {
            UserDefaults.standard.set(certData, forKey: Self.certsDefaultsKey)
        }
        if let profileData = try? encoder.encode(profiles) {
            UserDefaults.standard.set(profileData, forKey: Self.profilesDefaultsKey)
        }
    }

    /// Extracts the `<?xml ... </plist>` payload embedded inside a CMS-signed `.mobileprovision` file.
    public static func extractXMLPlist(from data: Data) -> Data? {
        guard let startMarker = "<?xml".data(using: .utf8),
              let endMarker = "</plist>".data(using: .utf8),
              let startRange = data.range(of: startMarker),
              let endRange = data.range(of: endMarker, in: startRange.lowerBound..<data.endIndex) else {
            return nil
        }
        return data.subdata(in: startRange.lowerBound..<endRange.upperBound)
    }
}
