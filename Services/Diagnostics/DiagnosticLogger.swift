import Foundation

/// Thread-safe in-memory structured logger that redacts sensitive fields before storage.
public actor DiagnosticLogger: DiagnosticLogging {
    private var entries: [DiagnosticEntry] = []
    private let maxEntries: Int

    public init(maxEntries: Int = 500) {
        self.maxEntries = max(1, maxEntries)
    }

    public func log(level: DiagnosticLevel, category: String, message: String) {
        let sanitized = Redactor.sanitize(message)
        let entry = DiagnosticEntry(level: level, category: category, message: sanitized)
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func recentEntries(limit: Int = 100) -> [DiagnosticEntry] {
        guard limit > 0 else { return [] }
        return Array(entries.suffix(limit)).reversed()
    }

    public func clear() {
        entries.removeAll(keepingCapacity: true)
    }
}
