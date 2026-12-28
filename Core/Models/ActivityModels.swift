import Foundation

/// Event categories recorded in the LocSign Activity Center.
public enum ActivityTaskType: String, Codable, CaseIterable, Sendable {
    case ipaImported
    case ipaAnalyzed
    case signingStarted
    case signingCompleted
    case signingFailed
    case installationStarted
    case installationCompleted
    case refreshStarted
    case refreshCompleted
    case certificateExpiring
    case certificateExpired

    public var displayName: String {
        switch self {
        case .ipaImported: return "IPA Imported"
        case .ipaAnalyzed: return "IPA Analyzed"
        case .signingStarted: return "Signing Started"
        case .signingCompleted: return "Signing Completed"
        case .signingFailed: return "Signing Failed"
        case .installationStarted: return "Installation Started"
        case .installationCompleted: return "Installation Completed"
        case .refreshStarted: return "Refresh Started"
        case .refreshCompleted: return "Refresh Completed"
        case .certificateExpiring: return "Certificate Expiring"
        case .certificateExpired: return "Certificate Expired"
        }
    }
}

/// Execution outcome status for an Activity Center record.
public enum ActivityTaskStatus: String, Codable, CaseIterable, Sendable {
    case info
    case running
    case succeeded
    case warning
    case failed

    public var displayName: String {
        rawValue.capitalized
    }
}

/// Structured, non-sensitive activity record.
public struct ActivityRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let taskID: String
    public let taskType: ActivityTaskType
    public let status: ActivityTaskStatus
    public let summary: String
    public let durationSeconds: TimeInterval?
    public let errorCode: String?
    public let errorDescription: String?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        taskID: String = UUID().uuidString,
        taskType: ActivityTaskType,
        status: ActivityTaskStatus,
        summary: String,
        durationSeconds: TimeInterval? = nil,
        errorCode: String? = nil,
        errorDescription: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.taskID = taskID
        self.taskType = taskType
        self.status = status
        self.summary = Redactor.sanitize(summary)
        self.durationSeconds = durationSeconds
        self.errorCode = errorCode
        self.errorDescription = errorDescription.map(Redactor.sanitize)
    }
}
