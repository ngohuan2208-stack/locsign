import CryptoKit
import Foundation

/// Real IPA validation and metadata inspector built on pure-Swift ZIPArchiveReader.
/// Never modifies the original IPA and never executes imported binaries.
public final class IPAProcessor: IPAProcessing, Sendable {
    public static let defaultMaxFileSizeBytes: Int64 = 2 * 1024 * 1024 * 1024 // 2 GiB
    private let logger: DiagnosticLogging
    private let activity: ActivityRecording?

    public init(logger: DiagnosticLogging, activity: ActivityRecording? = nil) {
        self.logger = logger
        self.activity = activity
    }

    public func validateArchive(at url: URL, maxSizeBytes: Int64 = IPAProcessor.defaultMaxFileSizeBytes) async throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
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
        guard Array(header) == [0x50, 0x4B, 0x03, 0x04] else {
            throw LocSignError.invalidArchive(reason: "File does not begin with a valid ZIP local file header.")
        }

        await logger.log(level: .info, category: "IPAProcessor", message: "Validated IPA header (\(fileSize) bytes): \(url.lastPathComponent)")
    }

    public func inspectIPA(at url: URL) async throws -> IPAMetadata {
        let report = try await analyzeIPA(at: url)
        guard let metadata = report.metadata else {
            throw LocSignError.missingInfoPlist
        }
        return metadata
    }

    /// Deeply analyzes an IPA archive and returns a severity-classified report.
    public func analyzeIPA(at url: URL) async throws -> IPAInspectionReport {
        let start = Date()
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        try await validateArchive(at: url)
        let sha256 = try computeSHA256(for: url)
        let entries = try ZIPArchiveReader.readEntries(from: url)

        var findings: [InspectionFinding] = []
        let totalUncompressed = entries.reduce(Int64(0)) { $0 + Int64(min($1.uncompressedSize, UInt64(Int64.max))) }

        // Locate Payload/<App>.app/
        let appRoots = Set(entries.compactMap { entry -> String? in
            let parts = entry.path.split(separator: "/")
            guard parts.count >= 2, parts[0] == "Payload", parts[1].hasSuffix(".app") else { return nil }
            return "Payload/\(parts[1])/"
        }).sorted()

        guard let appRoot = appRoots.first else {
            findings.append(InspectionFinding(severity: .critical, category: "Structure", message: "No Payload/*.app bundle found in archive."))
            return IPAInspectionReport(
                fileName: url.lastPathComponent,
                sha256: sha256,
                metadata: nil,
                entryCount: entries.count,
                totalUncompressedBytes: totalUncompressed,
                findings: findings
            )
        }

        if appRoots.count > 1 {
            findings.append(InspectionFinding(severity: .warning, category: "Structure", message: "Archive contains multiple .app bundles (\(appRoots.count)). Inspecting \(appRoot)."))
        }

        let infoPlistPath = "\(appRoot)Info.plist"
        guard let infoEntry = entries.first(where: { $0.path == infoPlistPath }) else {
            findings.append(InspectionFinding(severity: .critical, category: "Info.plist", message: "Missing \(infoPlistPath)."))
            return IPAInspectionReport(
                fileName: url.lastPathComponent,
                sha256: sha256,
                metadata: nil,
                entryCount: entries.count,
                totalUncompressedBytes: totalUncompressed,
                findings: findings
            )
        }

        let plistData = try ZIPArchiveReader.readEntryData(infoEntry, from: url)
        guard let plist = try PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            throw LocSignError.malformedInfoPlist(reason: "Root object is not a dictionary.")
        }

        let appName = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? "Unknown"
        let bundleID = (plist["CFBundleIdentifier"] as? String) ?? "unknown.bundle"
        let version = (plist["CFBundleShortVersionString"] as? String) ?? "0.0"
        let buildNumber = plist["CFBundleVersion"] as? String
        let minOS = plist["MinimumOSVersion"] as? String

        let frameworks = Array(Set(entries.compactMap { entry -> String? in
            let prefix = "\(appRoot)Frameworks/"
            guard entry.path.hasPrefix(prefix) else { return nil }
            let rest = entry.path.dropFirst(prefix.count)
            guard let first = rest.split(separator: "/").first, first.hasSuffix(".framework") else { return nil }
            return String(first)
        })).sorted()

        let dylibs = entries.filter {
            $0.path.hasPrefix(appRoot) && $0.path.hasSuffix(".dylib")
        }.map { ($0.path as NSString).lastPathComponent }.sorted()

        let extensions = Array(Set(entries.compactMap { entry -> String? in
            let prefix = "\(appRoot)PlugIns/"
            guard entry.path.hasPrefix(prefix) else { return nil }
            let rest = entry.path.dropFirst(prefix.count)
            guard let first = rest.split(separator: "/").first, first.hasSuffix(".appex") else { return nil }
            return String(first)
        })).sorted()

        let mobileProvisionPath = "\(appRoot)embedded.mobileprovision"
        let mobileProvisionEntry = entries.first(where: { $0.path == mobileProvisionPath })
        var provisioningExpiration: Date?
        var entitlements: [String: String] = [:]

        if let mobileProvisionEntry,
           let mpData = try? ZIPArchiveReader.readEntryData(mobileProvisionEntry, from: url, maxEntryBytes: 2 * 1024 * 1024),
           let xmlRange = extractXMLPlistRange(in: mpData),
           let mpPlist = try? PropertyListSerialization.propertyList(from: mpData.subdata(in: xmlRange), options: [], format: nil) as? [String: Any] {
            provisioningExpiration = mpPlist["ExpirationDate"] as? Date
            if let ent = mpPlist["Entitlements"] as? [String: Any] {
                for (k, v) in ent {
                    entitlements[k] = String(describing: v)
                }
            }
            if let exp = provisioningExpiration, exp < Date() {
                findings.append(InspectionFinding(severity: .warning, category: "Provisioning", message: "Embedded provisioning profile expired on \(exp.locSignShortDateTime)."))
            }
        } else if mobileProvisionEntry == nil {
            findings.append(InspectionFinding(severity: .info, category: "Provisioning", message: "No embedded.mobileprovision found (expected for unsigned IPA archives)."))
        }

        let hasCodeSignature = entries.contains { $0.path.hasPrefix("\(appRoot)_CodeSignature/") }
        if !hasCodeSignature {
            findings.append(InspectionFinding(severity: .info, category: "Signature", message: "No _CodeSignature directory found (archive appears unsigned)."))
        }

        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        let metadata = IPAMetadata(
            sourceURL: url,
            fileSizeBytes: Int64(values.fileSize ?? 0),
            appName: appName,
            bundleIdentifier: bundleID,
            version: version,
            buildNumber: buildNumber,
            minimumOSVersion: minOS,
            architectures: (plist["UIRequiredDeviceCapabilities"] as? [String]) ?? [],
            embeddedFrameworks: frameworks,
            dynamicLibraries: dylibs,
            appExtensions: extensions,
            entitlements: entitlements,
            hasEmbeddedProvisioningProfile: mobileProvisionEntry != nil,
            provisioningExpirationDate: provisioningExpiration
        )

        let report = IPAInspectionReport(
            fileName: url.lastPathComponent,
            sha256: sha256,
            metadata: metadata,
            entryCount: entries.count,
            totalUncompressedBytes: totalUncompressed,
            findings: findings
        )

        await logger.log(level: .info, category: "IPAInspector", message: "Analyzed \(url.lastPathComponent): \(bundleID) v\(version) (\(entries.count) entries).")
        await activity?.record(
            ActivityRecord(
                taskType: .ipaAnalyzed,
                status: report.hasBlockingIssues ? .warning : .succeeded,
                summary: "Analyzed \(appName) (\(bundleID))",
                durationSeconds: Date().timeIntervalSince(start)
            )
        )
        return report
    }

    private func computeSHA256(for url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func extractXMLPlistRange(in data: Data) -> Range<Data.Index>? {
        let startMarker = Data("<?xml".utf8)
        let endMarker = Data("</plist>".utf8)
        guard let start = data.range(of: startMarker)?.lowerBound,
              let end = data.range(of: endMarker, range: start..<data.endIndex)?.upperBound else {
            return nil
        }
        return start..<end
    }
}
