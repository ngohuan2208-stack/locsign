import Foundation

public enum InspectionSeverity: String, Codable, CaseIterable, Sendable, Equatable {
    case info
    case warning
    case error
    case critical

    public var displayName: String { rawValue.capitalized }
}

public struct InspectionFinding: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let severity: InspectionSeverity
    public let category: String
    public let message: String

    public init(
        id: UUID = UUID(),
        severity: InspectionSeverity,
        category: String,
        message: String
    ) {
        self.id = id
        self.severity = severity
        self.category = category
        self.message = message
    }
}

public struct IPAInspectionReport: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let fileName: String
    public let sha256: String
    public let metadata: IPAMetadata?
    public let entryCount: Int
    public let totalUncompressedBytes: Int64
    public let findings: [InspectionFinding]
    public let analyzedAt: Date

    public init(
        id: UUID = UUID(),
        fileName: String,
        sha256: String,
        metadata: IPAMetadata?,
        entryCount: Int,
        totalUncompressedBytes: Int64,
        findings: [InspectionFinding],
        analyzedAt: Date = Date()
    ) {
        self.id = id
        self.fileName = fileName
        self.sha256 = sha256
        self.metadata = metadata
        self.entryCount = entryCount
        self.totalUncompressedBytes = totalUncompressedBytes
        self.findings = findings
        self.analyzedAt = analyzedAt
    }

    public var hasBlockingIssues: Bool {
        findings.contains { $0.severity == .critical || $0.severity == .error }
    }
}
