import Foundation

/// Safe, redacted summary of an imported `.mobiledevicepairing` record.
/// Private keys (`HostPrivateKey`, `RootPrivateKey`) are never exposed or logged.
public struct PairingRecordSummary: Equatable, Sendable {
    public let maskedHostID: String?
    public let maskedUDID: String?
    public let hasSystemBUID: Bool
    public let hasDeviceCertificate: Bool
    public let hasHostCertificate: Bool
    public let hasRootCertificate: Bool
    public let importedAt: Date

    public init(
        maskedHostID: String?,
        maskedUDID: String?,
        hasSystemBUID: Bool,
        hasDeviceCertificate: Bool,
        hasHostCertificate: Bool,
        hasRootCertificate: Bool,
        importedAt: Date = Date()
    ) {
        self.maskedHostID = maskedHostID
        self.maskedUDID = maskedUDID
        self.hasSystemBUID = hasSystemBUID
        self.hasDeviceCertificate = hasDeviceCertificate
        self.hasHostCertificate = hasHostCertificate
        self.hasRootCertificate = hasRootCertificate
        self.importedAt = importedAt
    }

    public var isStructurallyValid: Bool {
        hasSystemBUID && hasDeviceCertificate && hasHostCertificate && hasRootCertificate && maskedHostID != nil
    }
}

/// Indicates whether the current iOS version requires a computer-generated `.mobiledevicepairing` file
/// or is eligible for on-device (computer-free) pairing workflows on iOS 27+.
public enum PairingOSMode: Equatable, Sendable {
    case autoPairingEligible(majorVersion: Int)
    case manualFileRequired(majorVersion: Int)

    public var isAutoPairingEligible: Bool {
        if case .autoPairingEligible = self { return true }
        return false
    }

    public var badgeTitle: String {
        switch self {
        case let .autoPairingEligible(v): return "iOS \(v) • Auto-Pair"
        case let .manualFileRequired(v): return "iOS \(v) • File Required"
        }
    }

    public var explanation: String {
        switch self {
        case let .autoPairingEligible(v):
            return "iOS \(v) supports on-device pairing workflows without a computer. Stock sandbox permissions still apply; no fake pairing file is created."
        case let .manualFileRequired(v):
            return "iOS \(v) (below iOS 27) requires importing a `.mobiledevicepairing` file generated from a computer (Mac/Windows)."
        }
    }
}

/// Real `.mobiledevicepairing` / `.plist` parser, validator, and Keychain-backed store.
/// Note: Storing a valid pairing file does NOT bypass iOS sandbox restrictions on `lockdownd` / `installation_proxy`.
public actor PairingService: PairingManaging {
    public static let autoPairingMinimumIOSMajor = 27

    public static func currentOSPairingMode(majorVersion: Int = ProcessInfo.processInfo.operatingSystemVersion.majorVersion) -> PairingOSMode {
        if majorVersion >= autoPairingMinimumIOSMajor {
            return .autoPairingEligible(majorVersion: majorVersion)
        }
        return .manualFileRequired(majorVersion: majorVersion)
    }
    private static let keychainKey = "locsign.pairing_record_plist"
    private static let importedDateKey = "locsign.pairing_imported_at"

    private let keychain: KeychainStoring
    private let logger: DiagnosticLogging?
    private let defaults: UserDefaults

    public init(
        keychain: KeychainStoring = KeychainStore(),
        logger: DiagnosticLogging? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.keychain = keychain
        self.logger = logger
        self.defaults = defaults
    }

    public func currentPairingStatus() async -> PairingStatus {
        guard let data = try? keychain.data(forKey: Self.keychainKey) else {
            return .unconfigured
        }
        guard let summary = try? Self.parseAndSummarize(data: data, importedAt: storedImportedDate()) else {
            return PairingStatus(
                isImported: true,
                isValid: false,
                lastValidatedAt: Date(),
                detail: "Stored pairing record could not be parsed. Please re-import a valid .mobiledevicepairing file."
            )
        }
        return PairingStatus(
            isImported: true,
            isValid: summary.isStructurallyValid,
            lastValidatedAt: Date(),
            detail: summary.isStructurallyValid
                ? "Pairing record validated in Keychain (HostID: \(summary.maskedHostID ?? "present"))."
                : "Pairing record is missing required certificate or HostID/SystemBUID fields."
        )
    }

    public func currentSummary() async -> PairingRecordSummary? {
        guard let data = try? keychain.data(forKey: Self.keychainKey) else {
            return nil
        }
        return try? Self.parseAndSummarize(data: data, importedAt: storedImportedDate())
    }

    public func importPairingFile(from url: URL) async throws -> PairingStatus {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        let maxBytes = 1024 * 1024 // 1 MB safety cap for plist pairing files
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize, size > maxBytes {
            throw LocSignError.fileTooLarge(bytes: Int64(size), limitBytes: Int64(maxBytes))
        }

        let data = try Data(contentsOf: url)
        return try await importPairingData(data)
    }

    public func importPairingData(_ data: Data) async throws -> PairingStatus {
        let now = Date()
        let summary = try Self.parseAndSummarize(data: data, importedAt: now)
        guard summary.isStructurallyValid else {
            throw LocSignError.invalidPairingRecord(reason: "Pairing plist is missing HostID, SystemBUID, or required certificates.")
        }

        try keychain.setData(data, forKey: Self.keychainKey)
        defaults.set(now.timeIntervalSince1970, forKey: Self.importedDateKey)
        await logger?.log(
            level: .info,
            category: "Pairing",
            message: "Imported and validated pairing record into Keychain (HostID: \(summary.maskedHostID ?? "redacted"))."
        )
        return PairingStatus(
            isImported: true,
            isValid: true,
            lastValidatedAt: now,
            detail: "Pairing record stored securely in Keychain."
        )
    }

    public func validateCurrentPairing() async throws -> PairingStatus {
        let status = await currentPairingStatus()
        guard status.isImported else {
            throw LocSignError.missingPairingRecord
        }
        return status
    }

    public func clearPairing() async throws {
        try keychain.deleteValue(forKey: Self.keychainKey)
        defaults.removeObject(forKey: Self.importedDateKey)
        await logger?.log(level: .info, category: "Pairing", message: "Cleared stored pairing record from Keychain.")
    }

    private func storedImportedDate() -> Date {
        let ts = defaults.double(forKey: Self.importedDateKey)
        return ts > 0 ? Date(timeIntervalSince1970: ts) : Date()
    }

    public static func parseAndSummarize(data: Data, importedAt: Date = Date()) throws -> PairingRecordSummary {
        var format: PropertyListSerialization.PropertyListFormat = .xml
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: &format) as? [String: Any] else {
            throw LocSignError.invalidPairingRecord(reason: "Pairing file is not a valid property list dictionary.")
        }

        let hostID = plist["HostID"] as? String
        let udid = (plist["UDID"] as? String) ?? (plist["DeviceID"] as? String)
        let systemBUID = (plist["SystemBUID"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let hasDeviceCert = (plist["DeviceCertificate"] as? Data)?.isEmpty == false
        let hasHostCert = (plist["HostCertificate"] as? Data)?.isEmpty == false
        let hasRootCert = (plist["RootCertificate"] as? Data)?.isEmpty == false

        return PairingRecordSummary(
            maskedHostID: hostID.map { maskIdentifier($0) },
            maskedUDID: udid.map { maskIdentifier($0) },
            hasSystemBUID: systemBUID?.isEmpty == false,
            hasDeviceCertificate: hasDeviceCert,
            hasHostCertificate: hasHostCert,
            hasRootCertificate: hasRootCert,
            importedAt: importedAt
        )
    }

    private static func maskIdentifier(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 8 else { return "••••" }
        return "\(trimmed.prefix(4))••••\(trimmed.suffix(4))"
    }
}
