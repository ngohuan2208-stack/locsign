import Foundation

/// Reports real local storage usage and clears ONLY safe cache/temp files.
/// Never deletes user-imported library records or Keychain items during Clear Cache.
public struct StorageUsageSnapshot: Equatable, Sendable {
    public let importedIPAsBytes: Int64
    public let temporaryFilesBytes: Int64
    public let cachedMetadataBytes: Int64
    public let totalCacheBytes: Int64

    public init(
        importedIPAsBytes: Int64,
        temporaryFilesBytes: Int64,
        cachedMetadataBytes: Int64
    ) {
        self.importedIPAsBytes = importedIPAsBytes
        self.temporaryFilesBytes = temporaryFilesBytes
        self.cachedMetadataBytes = cachedMetadataBytes
        self.totalCacheBytes = temporaryFilesBytes + cachedMetadataBytes
    }
}

public final class StorageManagerService: Sendable {
    public init() {}

    public func inspectUsage() -> StorageUsageSnapshot {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
        let tmp = fm.temporaryDirectory

        return StorageUsageSnapshot(
            importedIPAsBytes: docs.map { directorySize(at: $0) } ?? 0,
            temporaryFilesBytes: directorySize(at: tmp),
            cachedMetadataBytes: caches.map { directorySize(at: $0) } ?? 0
        )
    }

    /// Removes temporary files and cache directory contents while preserving Documents & Application Support.
    public func clearCache() -> Int64 {
        let fm = FileManager.default
        var freed: Int64 = 0

        freed += clearDirectoryContents(at: fm.temporaryDirectory)
        if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
            freed += clearDirectoryContents(at: caches)
        }
        return freed
    }

    private func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true {
                total += Int64(values.fileSize ?? 0)
            }
        }
        return total
    }

    private func clearDirectoryContents(at url: URL) -> Int64 {
        let fm = FileManager.default
        let before = directorySize(at: url)
        guard let contents = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else {
            return 0
        }
        for item in contents {
            try? fm.removeItem(at: item)
        }
        let after = directorySize(at: url)
        return max(0, before - after)
    }
}
