import Foundation

/// Configurable developer account tier and policy constraints.
/// Limits are configurable rather than hardcoded immutable truths.
public enum AppleAccountTier: String, Codable, CaseIterable, Sendable {
    case freePersonal = "Free Developer Account"
    case paidDeveloper = "Paid Developer Account"
    case enterprise = "Enterprise Account"
    case unknown = "Unknown Account Type"
}

/// Configurable account resource limits. Defaults reflect commonly observed
/// Apple free developer constraints and must be clearly labeled as local policy
/// unless confirmed directly by Apple.
public struct AccountSlotPolicy: Codable, Equatable, Sendable {
    public let maxActiveAppSlots: Int?
    public let maxAppIDsPerWindow: Int?
    public let appIDWindowDays: Int?
    public let typicalProfileDays: Int?
    public let isVerifiedByApple: Bool

    public init(
        maxActiveAppSlots: Int?,
        maxAppIDsPerWindow: Int?,
        appIDWindowDays: Int?,
        typicalProfileDays: Int?,
        isVerifiedByApple: Bool = false
    ) {
        self.maxActiveAppSlots = maxActiveAppSlots
        self.maxAppIDsPerWindow = maxAppIDsPerWindow
        self.appIDWindowDays = appIDWindowDays
        self.typicalProfileDays = typicalProfileDays
        self.isVerifiedByApple = isVerifiedByApple
    }

    public static let defaultFreePersonal = AccountSlotPolicy(
        maxActiveAppSlots: 3,
        maxAppIDsPerWindow: 10,
        appIDWindowDays: 7,
        typicalProfileDays: 7,
        isVerifiedByApple: false
    )

    public static let defaultPaid = AccountSlotPolicy(
        maxActiveAppSlots: nil,
        maxAppIDsPerWindow: nil,
        appIDWindowDays: nil,
        typicalProfileDays: 365,
        isVerifiedByApple: false
    )

    public static func defaultPolicy(for tier: AppleAccountTier) -> AccountSlotPolicy {
        switch tier {
        case .freePersonal: return .defaultFreePersonal
        case .paidDeveloper, .enterprise: return .defaultPaid
        case .unknown: return .defaultFreePersonal
        }
    }
}

/// Multi-account isolated Apple Account profile (stores no passwords, OTPs, or tokens).
public struct AppleAccountProfile: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let displayEmail: String
    public let teamIdentifier: String?
    public let tier: AppleAccountTier
    public let policy: AccountSlotPolicy
    public let lastAuthenticatedAt: Date?
    public let lastRefreshedAt: Date?
    public let isSessionActive: Bool
    public let isVerifiedByApple: Bool

    public init(
        id: String = UUID().uuidString,
        displayEmail: String,
        teamIdentifier: String? = nil,
        tier: AppleAccountTier = .freePersonal,
        policy: AccountSlotPolicy? = nil,
        lastAuthenticatedAt: Date? = nil,
        lastRefreshedAt: Date? = nil,
        isSessionActive: Bool = false,
        isVerifiedByApple: Bool = false
    ) {
        self.id = id
        self.displayEmail = displayEmail
        self.teamIdentifier = teamIdentifier
        self.tier = tier
        self.policy = policy ?? .defaultPolicy(for: tier)
        self.lastAuthenticatedAt = lastAuthenticatedAt
        self.lastRefreshedAt = lastRefreshedAt
        self.isSessionActive = isSessionActive
        self.isVerifiedByApple = isVerifiedByApple
    }
}

/// Source attribution for an app occupying a slot.
public enum SlotAttribution: String, Codable, Equatable, Sendable {
    case locSignSelfDetected = "LocSign (Self-Detected)"
    case locSignUserTracked = "LocSign (User Tracked)"
    case verifiedAccountMatch = "Verified Team Match"
    case unverifiedTeam = "Installed (Unverified Team)"
}

/// Individual application slot record.
public struct AppSlotEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let appName: String
    public let bundleIdentifier: String
    public let accountID: String?
    public let teamIdentifier: String?
    public let attribution: SlotAttribution
    public let expirationDate: Date?
    public let consumesSlot: Bool

    public init(
        id: String,
        appName: String,
        bundleIdentifier: String,
        accountID: String? = nil,
        teamIdentifier: String? = nil,
        attribution: SlotAttribution,
        expirationDate: Date? = nil,
        consumesSlot: Bool = true
    ) {
        self.id = id
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.accountID = accountID
        self.teamIdentifier = teamIdentifier
        self.attribution = attribution
        self.expirationDate = expirationDate
        self.consumesSlot = consumesSlot
    }
}

/// Computed slot & App ID usage summary for an account.
public struct AppSlotSummary: Equatable, Sendable {
    public let accountID: String?
    public let tier: AppleAccountTier
    public let policy: AccountSlotPolicy
    public let entries: [AppSlotEntry]
    public let usedAppSlots: Int
    public let trackedAppIDsUsed: Int
    public let isLocalTrackingOnly: Bool
    public let warnings: [String]

    public var availableAppSlots: Int? {
        guard let maxSlots = policy.maxActiveAppSlots else { return nil }
        return max(0, maxSlots - usedAppSlots)
    }

    public var usageFraction: Double {
        guard let maxSlots = policy.maxActiveAppSlots, maxSlots > 0 else { return 0 }
        return min(1.0, Double(usedAppSlots) / Double(maxSlots))
    }
}

/// Redacted authentication history item.
public struct AuthenticationHistoryEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let accountIdentifier: String
    public let outcome: String
    public let detail: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        accountIdentifier: String,
        outcome: String,
        detail: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.accountIdentifier = accountIdentifier
        self.outcome = outcome
        self.detail = Redactor.sanitize(detail)
    }
}
