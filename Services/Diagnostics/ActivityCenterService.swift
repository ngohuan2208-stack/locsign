import Foundation

/// Thread-safe, redacted Activity Center recorder.
public protocol ActivityRecording: Sendable {
    func record(_ event: ActivityRecord) async
    func allEvents() async -> [ActivityRecord]
    func clear() async
}

public actor ActivityCenterService: ActivityRecording {
    private var records: [ActivityRecord] = []
    private let maxRecords: Int

    public init(maxRecords: Int = 500) {
        self.maxRecords = max(1, maxRecords)
    }

    public func record(_ event: ActivityRecord) {
        records.append(event)
        if records.count > maxRecords {
            records.removeFirst(records.count - maxRecords)
        }
    }

    public func allEvents() -> [ActivityRecord] {
        records.sorted { $0.timestamp > $1.timestamp }
    }

    public func clear() {
        records.removeAll(keepingCapacity: true)
    }
}
