import Foundation

/// Authentication state for the Apple ID provider.
public enum AuthenticationState: Equatable, Sendable {
    case signedOut
    case authenticating
    case awaitingTwoFactor
    case signedIn(accountIdentifier: String)
    case expired(accountIdentifier: String)
    case unavailable(reason: String)

    public var displayTitle: String {
        switch self {
        case .signedOut: return "Signed Out"
        case .authenticating: return "Authenticating"
        case .awaitingTwoFactor: return "2FA Required"
        case .signedIn: return "Signed In"
        case .expired: return "Session Expired"
        case .unavailable: return "Unavailable"
        }
    }
}

/// Non-sensitive Anisette endpoint configuration.
public struct AnisetteEndpoint: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let baseURL: URL
    public let isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        baseURL: URL,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.isEnabled = isEnabled
    }
}

/// Health check result for an Anisette endpoint.
public struct AnisetteHealthStatus: Equatable, Sendable {
    public let endpoint: AnisetteEndpoint
    public let isReachable: Bool
    public let latencyMilliseconds: Int?
    public let checkedAt: Date
    public let message: String

    public init(
        endpoint: AnisetteEndpoint,
        isReachable: Bool,
        latencyMilliseconds: Int? = nil,
        checkedAt: Date = Date(),
        message: String
    ) {
        self.endpoint = endpoint
        self.isReachable = isReachable
        self.latencyMilliseconds = latencyMilliseconds
        self.checkedAt = checkedAt
        self.message = message
    }
}

/// Opaque Anisette payload container. Never log raw header values.
public struct AnisetteData: Sendable {
    public let machineID: String
    public let oneTimePassword: String
    public let routingInfo: String
    public let deviceUniqueIdentifier: String
    public let localUserID: String
    public let clientInfo: String?
    public let generatedAt: Date

    public init(
        machineID: String,
        oneTimePassword: String,
        routingInfo: String,
        deviceUniqueIdentifier: String,
        localUserID: String,
        clientInfo: String? = nil,
        generatedAt: Date = Date()
    ) {
        self.machineID = machineID
        self.oneTimePassword = oneTimePassword
        self.routingInfo = routingInfo
        self.deviceUniqueIdentifier = deviceUniqueIdentifier
        self.localUserID = localUserID
        self.clientInfo = clientInfo
        self.generatedAt = generatedAt
    }

    public var redactedSummary: String {
        "AnisetteData(generatedAt: \(generatedAt), fields: \(clientInfo == nil ? 5 : 6) [REDACTED])"
    }
}
