import Foundation

/// Lifecycle state of an application managed by LocSign.
public enum AppSigningStatus: String, Codable, Sendable, Equatable {
    case unknown
    case unsigned
    case signed
    case expiringSoon
    case expired
    case failed
    case refreshing

    public var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .unsigned: return "Unsigned"
        case .signed: return "Signed"
        case .expiringSoon: return "Expiring Soon"
        case .expired: return "Expired"
        case .failed: return "Failed"
        case .refreshing: return "Refreshing"
        }
    }
}

/// Verified record for an installed or managed application.
/// Provisioning dates are optional so LocSign never fabricates expiration dates.
public struct ManagedApp: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String
    public let version: String
    public let buildNumber: String?
    public let signingStatus: AppSigningStatus
    public let provisioningExpirationDate: Date?
    public let lastRefreshedDate: Date?
    public let isSelfApp: Bool
    public let diagnosticsNote: String?

    public init(
        id: String,
        name: String,
        bundleIdentifier: String,
        version: String,
        buildNumber: String? = nil,
        signingStatus: AppSigningStatus,
        provisioningExpirationDate: Date? = nil,
        lastRefreshedDate: Date? = nil,
        isSelfApp: Bool = false,
        diagnosticsNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.buildNumber = buildNumber
        self.signingStatus = signingStatus
        self.provisioningExpirationDate = provisioningExpirationDate
        self.lastRefreshedDate = lastRefreshedDate
        self.isSelfApp = isSelfApp
        self.diagnosticsNote = diagnosticsNote
    }

    public func remainingValidity(relativeTo referenceDate: Date = Date()) -> TimeInterval? {
        guard let provisioningExpirationDate else { return nil }
        return provisioningExpirationDate.timeIntervalSince(referenceDate)
    }
}
