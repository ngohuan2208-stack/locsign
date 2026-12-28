import Foundation

/// Path traversal and ZIP Slip guard for archive inspection and extraction.
public enum PathValidator {
    /// Returns true if an archive entry path is safe to inspect or extract relative to a base directory.
    public static func isSafeArchiveEntryPath(_ entryPath: String) -> Bool {
        if entryPath.isEmpty { return false }
        if entryPath.contains("\0") { return false }
        if entryPath.hasPrefix("/") || entryPath.hasPrefix("\\") { return false }

        // Reject Windows drive prefixes such as "C:"
        if entryPath.count >= 2 {
            let chars = Array(entryPath.prefix(2))
            if chars[0].isLetter && chars[1] == ":" {
                return false
            }
        }

        let normalized = entryPath.replacingOccurrences(of: "\\", with: "/")
        let components = normalized.split(separator: "/", omittingEmptySubsequences: false)
        for component in components where component == ".." {
            return false
        }
        return true
    }

    /// Resolves `entryPath` inside `baseDirectory` and verifies the standardized path remains confined.
    public static func safeDestinationURL(for entryPath: String, inside baseDirectory: URL) throws -> URL {
        guard isSafeArchiveEntryPath(entryPath) else {
            throw LocSignError.pathTraversalDetected(entry: entryPath)
        }

        let base = baseDirectory.standardizedFileURL
        let candidate = base.appendingPathComponent(entryPath).standardizedFileURL
        let basePrefix = base.path.hasSuffix("/") ? base.path : base.path + "/"

        guard candidate.path == base.path || candidate.path.hasPrefix(basePrefix) else {
            throw LocSignError.pathTraversalDetected(entry: entryPath)
        }
        return candidate
    }
}
