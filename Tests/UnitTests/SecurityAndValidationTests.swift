import XCTest
@testable import LocSign

final class SecurityAndValidationTests: XCTestCase {
    func testPathValidatorRejectsTraversalAndAbsolutePaths() {
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("../evil.plist"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("Payload/../../etc/passwd"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("/etc/passwd"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("\\Windows\\System32"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("C:\\temp\\bad.dylib"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath("Payload/app\0.bin"))
        XCTAssertFalse(PathValidator.isSafeArchiveEntryPath(""))
    }

    func testPathValidatorAcceptsValidBundlePaths() {
        XCTAssertTrue(PathValidator.isSafeArchiveEntryPath("Payload/Example.app/Info.plist"))
        XCTAssertTrue(PathValidator.isSafeArchiveEntryPath("Payload/Example.app/Frameworks/Core.framework/Core"))
    }

    func testSafeDestinationURLConfinesInsideBaseDirectory() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("locsign-path-test")
        let resolved = try PathValidator.safeDestinationURL(for: "Payload/App.app/Info.plist", inside: base)
        XCTAssertTrue(resolved.path.hasPrefix(base.standardizedFileURL.path))

        XCTAssertThrowsError(try PathValidator.safeDestinationURL(for: "Payload/../../outside", inside: base)) { error in
            guard case LocSignError.pathTraversalDetected = error else {
                return XCTFail("Expected pathTraversalDetected, got \(error)")
            }
        }
    }

    func testURLValidatorEnforcesHTTPSByDefault() throws {
        let valid = try URLValidator.validateRemoteURL("https://example.com/apps.json")
        XCTAssertEqual(valid.scheme, "https")

        XCTAssertThrowsError(try URLValidator.validateRemoteURL("http://example.com/apps.json")) { error in
            guard case let LocSignError.insecureScheme(scheme) = error else {
                return XCTFail("Expected insecureScheme, got \(error)")
            }
            XCTAssertEqual(scheme, "http")
        }

        XCTAssertThrowsError(try URLValidator.validateRemoteURL("file:///etc/passwd"))
        XCTAssertThrowsError(try URLValidator.validateRemoteURL("not a url"))
    }

    func testRedactorSanitizesSensitiveMessages() {
        XCTAssertTrue(Redactor.sanitize("password=supersecret").contains("REDACTED"))
        XCTAssertTrue(Redactor.sanitize("X-Apple-I-MD: abc123").contains("REDACTED"))
        XCTAssertTrue(Redactor.sanitize("session token expired").contains("REDACTED"))
        XCTAssertEqual(Redactor.sanitize("IPA header validated."), "IPA header validated.")
    }
}
