import XCTest
@testable import LocSign

final class IPAAndModelTests: XCTestCase {
    func testIPAProcessorRejectsNonIPAExtension() async throws {
        let logger = DiagnosticLogger()
        let processor = IPAProcessor(logger: logger)
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("test.txt")
        try Data([0x50, 0x4B, 0x03, 0x04, 0x00]).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        do {
            try await processor.validateArchive(at: tempURL)
            XCTFail("Expected invalidArchive error")
        } catch let error as LocSignError {
            guard case .invalidArchive = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testIPAProcessorRejectsCorruptHeader() async throws {
        let logger = DiagnosticLogger()
        let processor = IPAProcessor(logger: logger)
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("corrupt.ipa")
        try Data("not-a-zip-archive".utf8).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        do {
            try await processor.validateArchive(at: tempURL)
            XCTFail("Expected invalidArchive error")
        } catch let error as LocSignError {
            guard case .invalidArchive = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testIPAProcessorParsesRealStoredZIPWithInfoPlist() async throws {
        let plistDict: [String: Any] = [
            "CFBundleDisplayName": "DemoApp",
            "CFBundleIdentifier": "com.example.demo",
            "CFBundleShortVersionString": "1.2.3",
            "CFBundleVersion": "42",
            "MinimumOSVersion": "16.0"
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        let zipData = TestZIPBuilder.buildStoredZIP(entries: [
            ("Payload/DemoApp.app/Info.plist", plistData),
            ("Payload/DemoApp.app/Frameworks/CoreKit.framework/CoreKit", Data([0x01, 0x02])),
            ("Payload/DemoApp.app/PlugIns/Widget.appex/Info.plist", Data([0x03]))
        ])

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).ipa")
        try zipData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let logger = DiagnosticLogger()
        let activity = ActivityCenterService()
        let processor = IPAProcessor(logger: logger, activity: activity)

        let report = try await processor.analyzeIPA(at: tempURL)
        XCTAssertEqual(report.metadata?.appName, "DemoApp")
        XCTAssertEqual(report.metadata?.bundleIdentifier, "com.example.demo")
        XCTAssertEqual(report.metadata?.version, "1.2.3")
        XCTAssertEqual(report.metadata?.buildNumber, "42")
        XCTAssertEqual(report.metadata?.minimumOSVersion, "16.0")
        XCTAssertEqual(report.metadata?.embeddedFrameworks, ["CoreKit.framework"])
        XCTAssertEqual(report.metadata?.appExtensions, ["Widget.appex"])
        XCTAssertEqual(report.sha256.count, 64)

        let events = await activity.allEvents()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].taskType, .ipaAnalyzed)
    }

    func testZIPReaderRejectsPathTraversalEntry() throws {
        let zipData = TestZIPBuilder.buildStoredZIP(entries: [
            ("Payload/../../evil.plist", Data("bad".utf8))
        ])
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("slip-\(UUID().uuidString).ipa")
        try zipData.write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        XCTAssertThrowsError(try ZIPArchiveReader.readEntries(from: tempURL)) { error in
            guard case LocSignError.pathTraversalDetected = error else {
                return XCTFail("Expected pathTraversalDetected, got \(error)")
            }
        }
    }

    func testSigningServiceValidatesBundleIDAndFlagsEntitlements() {
        let service = SigningService()
        XCTAssertTrue(service.validateBundleIdentifier("com.wstudio.locsign"))
        XCTAssertTrue(service.validateBundleIdentifier("com.example.my-app"))
        XCTAssertFalse(service.validateBundleIdentifier("invalid"))
        XCTAssertFalse(service.validateBundleIdentifier("com..app"))
        XCTAssertFalse(service.validateBundleIdentifier(""))

        let warnings = service.analyzeEntitlements([
            "com.apple.security.application-groups": "group.com.example",
            "get-task-allow": "true"
        ])
        XCTAssertEqual(warnings.count, 1)
    }

    func testManagedAppTracksSeparateExpirationsWithoutFabrication() {
        let app = ManagedApp(
            id: "com.wstudio.locsign",
            name: "LocSign",
            bundleIdentifier: "com.wstudio.locsign",
            version: "0.1.0",
            signingStatus: .notInstalled,
            certificateExpirationDate: nil,
            provisioningExpirationDate: nil
        )
        XCTAssertNil(app.remainingCertificateValidity())
        XCTAssertNil(app.remainingProvisioningValidity())
    }
}

/// Minimal in-test helper to build valid uncompressed (STORED) ZIP archives.
enum TestZIPBuilder {
    static func buildStoredZIP(entries: [(String, Data)]) -> Data {
        var archive = Data()
        var centralDir = Data()
        var offset: UInt32 = 0

        for (path, payload) in entries {
            let nameData = Data(path.utf8)
            let size = UInt32(payload.count)

            // Local file header
            archive.appendUInt32(0x04034B50)
            archive.appendUInt16(20) // version needed
            archive.appendUInt16(0)  // flags
            archive.appendUInt16(0)  // method: STORED
            archive.appendUInt16(0)  // mod time
            archive.appendUInt16(0)  // mod date
            archive.appendUInt32(0)  // crc32 (unused by reader)
            archive.appendUInt32(size)
            archive.appendUInt32(size)
            archive.appendUInt16(UInt16(nameData.count))
            archive.appendUInt16(0)  // extra len
            archive.append(nameData)
            archive.append(payload)

            // Central directory header
            centralDir.appendUInt32(0x02014B50)
            centralDir.appendUInt16(20) // version made by
            centralDir.appendUInt16(20) // version needed
            centralDir.appendUInt16(0)  // flags
            centralDir.appendUInt16(0)  // method: STORED
            centralDir.appendUInt16(0)  // mod time
            centralDir.appendUInt16(0)  // mod date
            centralDir.appendUInt32(0)  // crc32
            centralDir.appendUInt32(size)
            centralDir.appendUInt32(size)
            centralDir.appendUInt16(UInt16(nameData.count))
            centralDir.appendUInt16(0)  // extra len
            centralDir.appendUInt16(0)  // comment len
            centralDir.appendUInt16(0)  // disk start
            centralDir.appendUInt16(0)  // internal attrs
            centralDir.appendUInt32(0)  // external attrs
            centralDir.appendUInt32(offset)
            centralDir.append(nameData)

            offset = UInt32(archive.count)
        }

        let cdOffset = UInt32(archive.count)
        let cdSize = UInt32(centralDir.count)
        archive.append(centralDir)

        // End of Central Directory
        archive.appendUInt32(0x06054B50)
        archive.appendUInt16(0)
        archive.appendUInt16(0)
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt16(UInt16(entries.count))
        archive.appendUInt32(cdSize)
        archive.appendUInt32(cdOffset)
        archive.appendUInt16(0)
        return archive
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    mutating func appendUInt32(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
