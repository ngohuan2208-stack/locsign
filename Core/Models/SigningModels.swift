import Foundation

/// Non-sensitive signing certificate summary.
public struct SigningCertificateInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let commonName: String
    public let serialNumber: String?
    public let expirationDate: Date?
    public let isValid: Bool

    public init(
        id: String,
        commonName: String,
        serialNumber: String? = nil,
        expirationDate: Date? = nil,
        isValid: Bool
    ) {
        self.id = id
        self.commonName = commonName
        self.serialNumber = serialNumber
        self.expirationDate = expirationDate
        self.isValid = isValid
    }
}

/// Non-sensitive provisioning profile summary.
public struct ProvisioningProfileInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String
    public let teamIdentifier: String?
    public let creationDate: Date?
    public let expirationDate: Date?

    public init(
        id: String,
        name: String,
        bundleIdentifier: String,
        teamIdentifier: String? = nil,
        creationDate: Date? = nil,
        expirationDate: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.teamIdentifier = teamIdentifier
        self.creationDate = creationDate
        self.expirationDate = expirationDate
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
        detail: "No pairing record imported. Pairing validation is planned for Phase 5."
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
