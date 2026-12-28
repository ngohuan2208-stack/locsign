import Foundation

/// Phase 1 foundation for IPA validation.
/// Validates archive existence, extension, size limits, and ZIP header signature.
/// Full archive extraction, Info.plist parsing, framework/dylib discovery, and
/// embedded.mobileprovision inspection are scheduled for Phase 2.
public final class IPAProcessor: IPAProcessing, Sendable {
    public static let defaultMaxFileSizeBytes: Int64 = 2 * 1024 * 1024 * 1024 // 2 GiB
    private let logger: DiagnosticLogging

    public init(logger: DiagnosticLogging) {
        self.logger = logger
    }

    public func validateArchive(at url: URL, maxSizeBytes: Int64 = IPAProcessor.defaultMaxFileSizeBytes) async throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard url.pathExtension.lowercased() == "ipa" else {
            throw LocSignError.invalidArchive(reason: "Expected a file with the .ipa extension.")
        }

        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true else {
            throw LocSignError.invalidArchive(reason: "Selected item is not a regular file.")
        }
        let fileSize = Int64(values.fileSize ?? 0)
        guard fileSize > 4 else {
            throw LocSignError.invalidArchive(reason: "File is empty or truncated.")
        }
        if fileSize > maxSizeBytes {
            throw LocSignError.fileTooLarge(bytes: fileSize, limitBytes: maxSizeBytes)
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let header = try handle.read(upToCount: 4) ?? Data()
        let zipMagic: [UInt8] = [0x50, 0x4B, 0x03, 0x04]
        guard Array(header) == zipMagic else {
            throw LocSignError.invalidArchive(reason: "File does not begin with a valid ZIP local file header.")
        }

        await logger.log(level: .info, category: "IPAProcessor", message: "Validated IPA header (\(fileSize) bytes): \(url.lastPathComponent)")
    }

    public func inspectIPA(at url: URL) async throws -> IPAMetadata {
        try await validateArchive(at: url)
        throw LocSignError.notImplemented(
            feature: "Deep IPA extraction and Info.plist inspection",
            plannedPhase: "Phase 2"
        )
    }
}
