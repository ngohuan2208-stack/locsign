import Foundation

/// Tracks active, completed, and failed tasks inside LocSign.
public enum ManagedTaskState: String, Codable, CaseIterable, Sendable {
    case queued
    case running
    case completed
    case failed
    case cancelled

    public var displayName: String { rawValue.capitalized }
}

public struct ManagedTaskItem: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let category: String
    public var state: ManagedTaskState
    public let startedAt: Date
    public var finishedAt: Date?
    public var errorDetail: String?

    public init(
        id: UUID = UUID(),
        title: String,
        category: String,
        state: ManagedTaskState = .running,
        startedAt: Date = Date(),
        finishedAt: Date? = nil,
        errorDetail: String? = nil
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.state = state
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.errorDetail = errorDetail.map(Redactor.sanitize)
    }

    public var durationSeconds: TimeInterval? {
        guard let finishedAt else { return nil }
        return finishedAt.timeIntervalSince(startedAt)
    }
}

public actor TaskManagerService {
    private var items: [ManagedTaskItem] = []

    public init() {}

    public func start(title: String, category: String) -> UUID {
        let item = ManagedTaskItem(title: title, category: category, state: .running)
        items.insert(item, at: 0)
        return item.id
    }

    public func finish(id: UUID, state: ManagedTaskState, errorDetail: String? = nil) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].state = state
        items[idx].finishedAt = Date()
        items[idx].errorDetail = errorDetail.map(Redactor.sanitize)
    }

    public func allTasks() -> [ManagedTaskItem] {
        items
    }

    public func clearFinished() {
        items.removeAll { $0.state == .completed || $0.state == .failed || $0.state == .cancelled }
    }
}
