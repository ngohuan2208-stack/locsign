import Foundation

/// Validates semantic version tags (e.g. v0.1.0) against project MARKETING_VERSION.
public enum ReleaseVersionValidator {
    public static func isValidTag(_ tag: String) -> Bool {
        let pattern = #"^v(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(-[0-9A-Za-z.-]+)?$"#
        return tag.range(of: pattern, options: .regularExpression) != nil
    }

    public static func normalizedVersion(from tag: String) -> String? {
        guard isValidTag(tag) else { return nil }
        return String(tag.dropFirst())
    }

    public static func matches(tag: String, marketingVersion: String) -> Bool {
        guard let normalized = normalizedVersion(from: tag) else { return false }
        return normalized == marketingVersion
    }
}
