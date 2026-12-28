import XCTest
@testable import LocSign

final class ExpirationAndReleaseTests: XCTestCase {
    func testExpirationWarningLevels() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let day: TimeInterval = 24 * 60 * 60

        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: nil, relativeTo: now), .unknown)
        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: now.addingTimeInterval(-10), relativeTo: now), .expired)
        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: now.addingTimeInterval(0.5 * day), relativeTo: now), .within1Day)
        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: now.addingTimeInterval(2 * day), relativeTo: now), .within3Days)
        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: now.addingTimeInterval(6 * day), relativeTo: now), .within7Days)
        XCTAssertEqual(ExpirationEvaluator.warningLevel(expirationDate: now.addingTimeInterval(30 * day), relativeTo: now), .healthy)
    }

    func testProvisioningProfileBundleIDMatching() {
        let exact = ProvisioningProfileInfo(
            id: "uuid-1",
            name: "LocSign Dev",
            applicationIdentifier: "TEAM123456.com.wstudio.locsign",
            teamIdentifier: "TEAM123456"
        )
        XCTAssertTrue(exact.matches(bundleIdentifier: "com.wstudio.locsign"))
        XCTAssertFalse(exact.matches(bundleIdentifier: "com.wstudio.other"))

        let wildcard = ProvisioningProfileInfo(
            id: "uuid-2",
            name: "Wildcard Dev",
            applicationIdentifier: "TEAM123456.com.wstudio.*",
            teamIdentifier: "TEAM123456"
        )
        XCTAssertTrue(wildcard.matches(bundleIdentifier: "com.wstudio.locsign"))
        XCTAssertTrue(wildcard.matches(bundleIdentifier: "com.wstudio.helper"))
        XCTAssertFalse(wildcard.matches(bundleIdentifier: "org.other.app"))
    }

    func testReleaseVersionValidator() {
        XCTAssertTrue(ReleaseVersionValidator.isValidTag("v0.1.0"))
        XCTAssertTrue(ReleaseVersionValidator.isValidTag("v1.2.3-beta.1"))
        XCTAssertFalse(ReleaseVersionValidator.isValidTag("0.1.0"))
        XCTAssertFalse(ReleaseVersionValidator.isValidTag("v1.2"))
        XCTAssertTrue(ReleaseVersionValidator.matches(tag: "v0.1.0", marketingVersion: "0.1.0"))
        XCTAssertFalse(ReleaseVersionValidator.matches(tag: "v0.2.0", marketingVersion: "0.1.0"))
    }

    func testActivityRecordRedactsSensitiveFields() {
        let record = ActivityRecord(
            taskType: .signingFailed,
            status: .failed,
            summary: "Failed with password=secret",
            errorCode: "E001",
            errorDescription: "token=abc"
        )
        XCTAssertTrue(record.summary.contains("REDACTED"))
        XCTAssertTrue(record.errorDescription?.contains("REDACTED") == true)
    }
}
