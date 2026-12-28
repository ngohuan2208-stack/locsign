import Foundation

/// Expiration warning thresholds for certificates and provisioning profiles.
public enum ExpirationWarningLevel: String, Codable, CaseIterable, Sendable, Equatable {
    case unknown
    case healthy
    case within7Days
    case within3Days
    case within1Day
    case expired

    public var displayName: String {
        switch self {
        case .unknown: return "Unknown"
        case .healthy: return "Valid"
        case .within7Days: return "≤ 7 Days"
        case .within3Days: return "≤ 3 Days"
        case .within1Day: return "≤ 1 Day"
        case .expired: return "Expired"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .expired: return 0
        case .within1Day: return 1
        case .within3Days: return 2
        case .within7Days: return 3
        case .healthy: return 4
        case .unknown: return 5
        }
    }
}

/// Evaluates expiration warning levels strictly from an explicit expiration date.
public enum ExpirationEvaluator {
    public static func warningLevel(
        expirationDate: Date?,
        relativeTo referenceDate: Date = Date()
    ) -> ExpirationWarningLevel {
        guard let expirationDate else { return .unknown }
        let remaining = expirationDate.timeIntervalSince(referenceDate)
        if remaining <= 0 {
            return .expired
        }
        let oneDay: TimeInterval = 24 * 60 * 60
        if remaining <= oneDay {
            return .within1Day
        }
        if remaining <= 3 * oneDay {
            return .within3Days
        }
        if remaining <= 7 * oneDay {
            return .within7Days
        }
        return .healthy
    }

    public static func daysRemaining(
        expirationDate: Date?,
        relativeTo referenceDate: Date = Date()
    ) -> Int? {
        guard let expirationDate else { return nil }
        let remaining = expirationDate.timeIntervalSince(referenceDate)
        if remaining <= 0 { return 0 }
        return Int(ceil(remaining / (24 * 60 * 60)))
    }
}
