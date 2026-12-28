import Compression
import Foundation

/// Minimal, safe pure-Swift ZIP Central Directory reader for IPA inspection.
/// Never executes imported binaries. Enforces ZIP Slip, path traversal, entry count,
/// and compression ratio (archive bomb) limits before reading entry payloads.
public enum ZIPArchiveReader {
    public struct Entry: Equatable, Sendable {
        public let path: String
        public let compressionMethod: UInt16
        public let compressedSize: UInt64
        public let uncompressedSize: UInt64
        public let localHeaderOffset: UInt64
    }

    public struct Limits: Sendable {
        public let maxEntries: Int
        public let maxTotalUncompressedBytes: Int64
        public let maxCompressionRatio: Double

        public init(
            maxEntries: Int = 25_000,
            maxTotalUncompressedBytes: Int64 = 4 * 1024 * 1024 * 1024,
            maxCompressionRatio: Double = 200.0
        ) {
            self.maxEntries = maxEntries
            self.maxTotalUncompressedBytes = maxTotalUncompressedBytes
            self.maxCompressionRatio = maxCompressionRatio
        }
    }

    public static func readEntries(from url: URL, limits: Limits = Limits()) throws -> [Entry] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let fileSize = try handle.seekToEnd()
        guard fileSize >= 22 else {
            throw LocSignError.invalidArchive(reason: "Archive is smaller than minimum ZIP EOCD size.")
        }

        // Read up to last 65,557 bytes to locate End Of Central Directory signature (0x06054b50)
        let tailSize = min(fileSize, 65_557)
        try handle.seek(toOffset: fileSize - tailSize)
        guard let tail = try handle.read(upToCount: Int(tailSize)), tail.count >= 22 else {
            throw LocSignError.invalidArchive(reason: "Could not read ZIP directory footer.")
        }

        guard let eocdIndex = findEOCD(in: tail) else {
            throw LocSignError.invalidArchive(reason: "ZIP End of Central Directory record not found.")
        }

        let cdSize = UInt64(readUInt32(tail, at: eocdIndex + 12))
        let cdOffset = UInt64(readUInt32(tail, at: eocdIndex + 16))
        let totalEntries = Int(readUInt16(tail, at: eocdIndex + 10))

        guard totalEntries <= limits.maxEntries else {
            throw LocSignError.invalidArchive(reason: "Archive contains too many entries (\(totalEntries)).")
        }
        guard cdOffset + cdSize <= fileSize else {
            throw LocSignError.invalidArchive(reason: "Central Directory extends past end of file.")
        }

        try handle.seek(toOffset: cdOffset)
        guard let cdData = try handle.read(upToCount: Int(cdSize)), cdData.count == Int(cdSize) else {
            throw LocSignError.invalidArchive(reason: "Failed to read Central Directory.")
        }

        var entries: [Entry] = []
        entries.reserveCapacity(min(totalEntries, 1024))
        var cursor = 0
        var totalUncompressed: Int64 = 0

        for _ in 0..<totalEntries {
            guard cursor + 46 <= cdData.count else {
                throw LocSignError.invalidArchive(reason: "Truncated Central Directory entry.")
            }
            let sig = readUInt32(cdData, at: cursor)
            guard sig == 0x02014B50 else {
                throw LocSignError.invalidArchive(reason: "Invalid Central Directory entry signature.")
            }

            let method = readUInt16(cdData, at: cursor + 10)
            let compSize = UInt64(readUInt32(cdData, at: cursor + 20))
            let uncompSize = UInt64(readUInt32(cdData, at: cursor + 24))
            let nameLen = Int(readUInt16(cdData, at: cursor + 28))
            let extraLen = Int(readUInt16(cdData, at: cursor + 30))
            let commentLen = Int(readUInt16(cdData, at: cursor + 32))
            let localOffset = UInt64(readUInt32(cdData, at: cursor + 42))

            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd + extraLen + commentLen <= cdData.count else {
                throw LocSignError.invalidArchive(reason: "Corrupt entry bounds in Central Directory.")
            }

            let nameData = cdData.subdata(in: nameStart..<nameEnd)
            guard let path = String(data: nameData, encoding: .utf8) else {
                throw LocSignError.invalidArchive(reason: "Archive entry filename is not valid UTF-8.")
            }

            guard PathValidator.isSafeArchiveEntryPath(path) else {
                throw LocSignError.pathTraversalDetected(entry: path)
            }

            totalUncompressed += Int64(min(uncompSize, UInt64(Int64.max)))
            if totalUncompressed > limits.maxTotalUncompressedBytes {
                throw LocSignError.fileTooLarge(
                    bytes: totalUncompressed,
                    limitBytes: limits.maxTotalUncompressedBytes
                )
            }

            if compSize > 0 && uncompSize > 0 {
                let ratio = Double(uncompSize) / Double(compSize)
                if ratio > limits.maxCompressionRatio {
                    throw LocSignError.invalidArchive(
                        reason: "Suspicious compression ratio (\(Int(ratio))x) detected for '\(path)' (possible archive bomb)."
                    )
                }
            }

            entries.append(
                Entry(
                    path: path,
                    compressionMethod: method,
                    compressedSize: compSize,
                    uncompressedSize: uncompSize,
                    localHeaderOffset: localOffset
                )
            )
            cursor = nameEnd + extraLen + commentLen
        }

        return entries
    }

    public static func readEntryData(
        _ entry: Entry,
        from url: URL,
        maxEntryBytes: Int64 = 16 * 1024 * 1024
    ) throws -> Data {
        guard Int64(entry.uncompressedSize) <= maxEntryBytes else {
            throw LocSignError.fileTooLarge(bytes: Int64(entry.uncompressedSize), limitBytes: maxEntryBytes)
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        try handle.seek(toOffset: entry.localHeaderOffset)
        guard let header = try handle.read(upToCount: 30), header.count == 30 else {
            throw LocSignError.invalidArchive(reason: "Truncated local file header for '\(entry.path)'.")
        }
        guard readUInt32(header, at: 0) == 0x04034B50 else {
            throw LocSignError.invalidArchive(reason: "Invalid local file header signature for '\(entry.path)'.")
        }

        let nameLen = UInt64(readUInt16(header, at: 26))
        let extraLen = UInt64(readUInt16(header, at: 28))
        let dataOffset = entry.localHeaderOffset + 30 + nameLen + extraLen

        try handle.seek(toOffset: dataOffset)
        guard let compressedData = try handle.read(upToCount: Int(entry.compressedSize)) else {
            throw LocSignError.invalidArchive(reason: "Failed to read data for '\(entry.path)'.")
        }

        switch entry.compressionMethod {
        case 0: // STORED
            return compressedData
        case 8: // DEFLATE (raw)
            return try inflateRawDeflate(compressedData, expectedSize: Int(entry.uncompressedSize))
        default:
            throw LocSignError.invalidArchive(reason: "Unsupported ZIP compression method \(entry.compressionMethod) for '\(entry.path)'.")
        }
    }

    private static func inflateRawDeflate(_ data: Data, expectedSize: Int) throws -> Data {
        let capacity = max(expectedSize, 64 * 1024)
        var output = Data(count: capacity)
        let decodedCount = output.withUnsafeMutableBytes { dstBuf -> Int in
            data.withUnsafeBytes { srcBuf -> Int in
                guard let dstPtr = dstBuf.bindMemory(to: UInt8.self).baseAddress,
                      let srcPtr = srcBuf.bindMemory(to: UInt8.self).baseAddress else {
                    return 0
                }
                return compression_decode_buffer(
                    dstPtr,
                    capacity,
                    srcPtr,
                    data.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }
        }

        guard decodedCount > 0 else {
            throw LocSignError.invalidArchive(reason: "Failed to decompress DEFLATE entry.")
        }
        output.count = decodedCount
        return output
    }

    private static func findEOCD(in data: Data) -> Int? {
        guard data.count >= 22 else { return nil }
        for i in stride(from: data.count - 22, through: 0, by: -1) {
            if readUInt32(data, at: i) == 0x06054B50 {
                return i
            }
        }
        return nil
    }

    private static func readUInt16(_ data: Data, at offset: Int) -> UInt16 {
        let b0 = UInt16(data[data.startIndex + offset])
        let b1 = UInt16(data[data.startIndex + offset + 1])
        return b0 | (b1 << 8)
    }

    private static func readUInt32(_ data: Data, at offset: Int) -> UInt32 {
        let b0 = UInt32(data[data.startIndex + offset])
        let b1 = UInt32(data[data.startIndex + offset + 1])
        let b2 = UInt32(data[data.startIndex + offset + 2])
        let b3 = UInt32(data[data.startIndex + offset + 3])
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
}
