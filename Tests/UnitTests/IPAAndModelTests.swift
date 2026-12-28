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
            if case .invalidArchive = error {
                return
            }
            XCTFail("Unexpected error: \(error)")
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
            if case .invalidArchive = error {
                return
            }
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testIPAProcessorAcceptsValidZipHeaderAndFlagsPhase2ForInspect() async throws {
        let logger = DiagnosticLogger()
        let processor = IPAProcessor(logger: logger)
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("sample.ipa")
        try Data([0x50, 0x4B, 0x03, 0x04, 0x14, 0x00, 0x00, 0x00]).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try await processor.validateArchive(at: tempURL)

        do {
            _ = try await processor.inspectIPA(at: tempURL)
            XCTFail("Expected notImplemented error for deep inspection in Phase 1")
        } catch let error as LocSignError {
            guard case .notImplemented = error else {
                return XCTFail("Unexpected error: \(error)")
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

    func testManagedAppNeverFabricatesExpiration() {
        let app = ManagedApp(
            id: "com.wstudio.locsign",
            name: "LocSign",
            bundleIdentifier: "com.wstudio.locsign",
            version: "0.1.0",
            signingStatus: .unsigned,
            provisioningExpirationDate: nil
        )
        XCTAssertNil(app.remainingValidity())
    }
}
