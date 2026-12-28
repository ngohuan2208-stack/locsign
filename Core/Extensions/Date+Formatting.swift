import Foundation

public extension Date {
    /// Human-readable short date and time string.
    var locSignShortDateTime: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: self)
    }

    /// Formats a remaining validity interval cleanly without fabricating data.
    static func locSignFormattedRemaining(_ interval: TimeInterval) -> String {
        if interval <= 0 {
            return "Expired"
        }
        let totalHours = Int(interval / 3600)
        let days = totalHours / 24
        let hours = totalHours % 24
        if days > 0 {
            return "\(days)d \(hours)h remaining"
        }
        let minutes = max(1, (Int(interval) % 3600) / 60)
        if hours > 0 {
            return "\(hours)h \(minutes)m remaining"
        }
        return "\(minutes)m remaining"
    }
}
