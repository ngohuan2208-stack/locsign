import Foundation

/// Lifecycle state of an application managed by LocSign.
public enum AppSigningStatus: String, Codable, CaseIterable, Sendable, Equatable {
    case signed
    case installed
    case notInstalled
    case expiringSoon
    case expired
    case invalidSignature
    case signingFailed
    case refreshRequired

    public var displayName: String {
        switch self {
        case .signed: return "Signed"
        case .installed: return "Installed"
        case .notInstalled: return "Not Installed"
        case .expiringSoon: return "Expiring Soon"
        case .expired: return "Expired"
        case .invalidSignature: return "Invalid Signature"
        case .signingFailed: return "Signing Failed"
        case .refreshRequired: return "Refresh Required"
        }
    }
}

/// Verified installation status on the current device.
public enum AppInstallationStatus: String, Codable, Equatable, Sendable {
    case unknown
    case installed
    case notInstalled

    public var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .installed: return "Installed"
        case .notInstalled: return "Not Installed"
        }
    }
}

/// Verified record for an application in LocSign's library.
/// Certificate expiration and provisioning profile expiration are tracked SEPARATELY.
/// Dates are optional so LocSign never infers or fabricates expiration from signing date.
public struct ManagedApp: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String
    public let version: String
    public let buildNumber: String?
    public let signingStatus: AppSigningStatus
    public let installationStatus: AppInstallationStatus
    public let certificateName: String?
    public let teamIdentifier: String?
    public let signedDate: Date?
    public let certificateExpirationDate: Date?
    public let provisioningExpirationDate: Date?
    public let lastRefreshedDate: Date?
    public let fileSizeBytes: Int64?
    public let isSelfApp: Bool
    public let diagnosticsNote: String?

    public init(
        id: String,
        name: String,
        bundleIdentifier: String,
        version: String,
        buildNumber: String? = nil,
        signingStatus: AppSigningStatus,
        installationStatus: AppInstallationStatus = .unknown,
        certificateName: String? = nil,
        teamIdentifier: String? = nil,
        signedDate: Date? = nil,
        certificateExpirationDate: Date? = nil,
        provisioningExpirationDate: Date? = nil,
        lastRefreshedDate: Date? = nil,
        fileSizeBytes: Int64? = nil,
        isSelfApp: Bool = false,
        diagnosticsNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.buildNumber = buildNumber
        self.signingStatus = signingStatus
        self.installationStatus = installationStatus
        self.certificateName = certificateName
        self.teamIdentifier = teamIdentifier
        self.signedDate = signedDate
        self.certificateExpirationDate = certificateExpirationDate
        self.provisioningExpirationDate = provisioningExpirationDate
        self.lastRefreshedDate = lastRefreshedDate
        self.fileSizeBytes = fileSizeBytes
        self.isSelfApp = isSelfApp
        self.diagnosticsNote = diagnosticsNote
    }

    public func remainingCertificateValidity(relativeTo referenceDate: Date = Date()) -> TimeInterval? {
        guard let certificateExpirationDate else { return nil }
        return certificateExpirationDate.timeIntervalSince(referenceDate)
    }

    public func remainingProvisioningValidity(relativeTo referenceDate: Date = Date()) -> TimeInterval? {
        guard let provisioningExpirationDate else { return nil }
        return provisioningExpirationDate.timeIntervalSince(referenceDate)
    }

    public func formattedFileSize() -> String {
        guard let fileSizeBytes else { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}
