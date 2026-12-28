import Foundation

/// Severity level for structured redacted diagnostic logs.
public enum DiagnosticLevel: String, Codable, CaseIterable, Sendable {
    case debug
    case info
    case warning
    case error
}

/// Structured, redacted diagnostic log entry.
public struct DiagnosticEntry: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let level: DiagnosticLevel
    public let category: String
    public let message: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: DiagnosticLevel,
        category: String,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.category = category
        self.message = message
    }
}
