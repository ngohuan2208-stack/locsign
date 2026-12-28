import Foundation

/// Non-sensitive signing certificate summary.
public struct SigningCertificateInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let commonName: String
    public let certificateType: String
    public let teamIdentifier: String?
    public let serialNumber: String?
    public let validFrom: Date?
    public let expirationDate: Date?
    public let associatedProfileIDs: [String]
    public let associatedAppIDs: [String]
    public let isValid: Bool

    public init(
        id: String,
        commonName: String,
        certificateType: String = "Development",
        teamIdentifier: String? = nil,
        serialNumber: String? = nil,
        validFrom: Date? = nil,
        expirationDate: Date? = nil,
        associatedProfileIDs: [String] = [],
        associatedAppIDs: [String] = [],
        isValid: Bool
    ) {
        self.id = id
        self.commonName = commonName
        self.certificateType = certificateType
        self.teamIdentifier = teamIdentifier
        self.serialNumber = serialNumber
        self.validFrom = validFrom
        self.expirationDate = expirationDate
        self.associatedProfileIDs = associatedProfileIDs
        self.associatedAppIDs = associatedAppIDs
        self.isValid = isValid
    }

    public func warningLevel(relativeTo referenceDate: Date = Date()) -> ExpirationWarningLevel {
        ExpirationEvaluator.warningLevel(expirationDate: expirationDate, relativeTo: referenceDate)
    }

    public func daysRemaining(relativeTo referenceDate: Date = Date()) -> Int? {
        ExpirationEvaluator.daysRemaining(expirationDate: expirationDate, relativeTo: referenceDate)
    }
}

/// Non-sensitive provisioning profile summary.
public struct ProvisioningProfileInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let applicationIdentifier: String
    public let teamIdentifier: String?
    public let creationDate: Date?
    public let expirationDate: Date?
    public let entitlements: [String: String]
    public let supportedDevices: [String]
    public let associatedCertificateID: String?

    public init(
        id: String,
        name: String,
        applicationIdentifier: String,
        teamIdentifier: String? = nil,
        creationDate: Date? = nil,
        expirationDate: Date? = nil,
        entitlements: [String: String] = [:],
        supportedDevices: [String] = [],
        associatedCertificateID: String? = nil
    ) {
        self.id = id
        self.name = name
        self.applicationIdentifier = applicationIdentifier
        self.teamIdentifier = teamIdentifier
        self.creationDate = creationDate
        self.expirationDate = expirationDate
        self.entitlements = entitlements
        self.supportedDevices = supportedDevices
        self.associatedCertificateID = associatedCertificateID
    }

    public func warningLevel(relativeTo referenceDate: Date = Date()) -> ExpirationWarningLevel {
        ExpirationEvaluator.warningLevel(expirationDate: expirationDate, relativeTo: referenceDate)
    }

    public func daysRemaining(relativeTo referenceDate: Date = Date()) -> Int? {
        ExpirationEvaluator.daysRemaining(expirationDate: expirationDate, relativeTo: referenceDate)
    }

    /// Checks whether this profile's application-identifier matches a target bundle identifier (supports wildcard `*`).
    public func matches(bundleIdentifier: String) -> Bool {
        let stripped: String
        if let team = teamIdentifier, applicationIdentifier.hasPrefix(team + ".") {
            stripped = String(applicationIdentifier.dropFirst(team.count + 1))
        } else if let dot = applicationIdentifier.firstIndex(of: ".") {
            let prefix = applicationIdentifier[..<dot]
            if prefix.allSatisfy({ $0.isUppercase || $0.isNumber }) && prefix.count >= 8 {
                stripped = String(applicationIdentifier[applicationIdentifier.index(after: dot)...])
            } else {
                stripped = applicationIdentifier
            }
        } else {
            stripped = applicationIdentifier
        }

        if stripped == "*" { return true }
        if stripped.hasSuffix(".*") {
            let base = String(stripped.dropLast(1))
            return bundleIdentifier.hasPrefix(base)
        }
        return stripped == bundleIdentifier
    }
}

/// Pairing record validation status.
public struct PairingStatus: Equatable, Sendable {
    public let isImported: Bool
    public let isValid: Bool
    public let lastValidatedAt: Date?
    public let detail: String

    public init(
        isImported: Bool,
        isValid: Bool,
        lastValidatedAt: Date? = nil,
        detail: String
    ) {
        self.isImported = isImported
        self.isValid = isValid
        self.lastValidatedAt = lastValidatedAt
        self.detail = detail
    }

    public static let unconfigured = PairingStatus(
        isImported: false,
        isValid: false,
        lastValidatedAt: nil,
        detail: "No pairing record imported. Native installation transport requires sandbox validation."
    )
}

/// Result returned after inspecting signing requirements for an IPA.
public struct SigningRequirementsReport: Equatable, Sendable {
    public let bundleIdentifier: String
    public let requiredEntitlements: [String]
    public let warnings: [String]
    public let canSignOnDeviceNow: Bool

    public init(
        bundleIdentifier: String,
        requiredEntitlements: [String],
        warnings: [String],
        canSignOnDeviceNow: Bool
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.requiredEntitlements = requiredEntitlements
        self.warnings = warnings
        self.canSignOnDeviceNow = canSignOnDeviceNow
    }
}
