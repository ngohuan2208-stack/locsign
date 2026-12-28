import XCTest
@testable import LocSign

final class AccountAndSlotTests: XCTestCase {
    func testLocSignSelfSlotAccountingOnFreeAccount() {
        let account = AppleAccountProfile(
            id: "acc-1",
            displayEmail: "user@example.com",
            teamIdentifier: "TEAM123456",
            tier: .freePersonal,
            policy: .defaultFreePersonal,
            isSessionActive: false,
            isVerifiedByApple: false
        )

        let otherApp = ManagedApp(
            id: "com.example.other",
            name: "Other App",
            bundleIdentifier: "com.example.other",
            version: "1.0.0",
            signingStatus: .installed,
            installationStatus: .installed,
            teamIdentifier: "TEAM123456"
        )

        let summary = AppSlotCalculator.calculate(
            account: account,
            apps: [otherApp],
            trackedAppIDCount: 2,
            includeLocSignSelfSlot: true
        )

        // 1 (LocSign self-slot) + 1 (Other App) = 2 / 3 used, 1 available
        XCTAssertEqual(summary.usedAppSlots, 2)
        XCTAssertEqual(summary.availableAppSlots, 1)
        XCTAssertTrue(summary.isLocalTrackingOnly)
        XCTAssertTrue(summary.entries.contains(where: { $0.bundleIdentifier == AppSlotCalculator.locSignBundleID && $0.attribution == .locSignSelfDetected }))
        XCTAssertTrue(summary.warnings.contains(where: { $0.contains("1 app slot remaining") }))
    }

    func testMultiAccountIsolationExcludesOtherTeamApps() {
        let accountA = AppleAccountProfile(
            id: "acc-a",
            displayEmail: "a@example.com",
            teamIdentifier: "TEAMAAAAAA",
            tier: .freePersonal
        )

        let appFromB = ManagedApp(
            id: "com.example.teamB",
            name: "Team B App",
            bundleIdentifier: "com.example.teamB",
            version: "1.0",
            signingStatus: .installed,
            installationStatus: .installed,
            teamIdentifier: "TEAMBBBBBB"
        )

        let summary = AppSlotCalculator.calculate(
            account: accountA,
            apps: [appFromB],
            includeLocSignSelfSlot: false
        )

        XCTAssertEqual(summary.usedAppSlots, 0)
        XCTAssertTrue(summary.entries.isEmpty)
    }

    func testAppIDLimitWarningTriggersNearCap() {
        let account = AppleAccountProfile(
            id: "acc-1",
            displayEmail: "a@example.com",
            teamIdentifier: "TEAM123456",
            tier: .freePersonal,
            policy: .defaultFreePersonal
        )
        let summary = AppSlotCalculator.calculate(
            account: account,
            apps: [],
            trackedAppIDCount: 9,
            includeLocSignSelfSlot: true
        )
        XCTAssertEqual(summary.trackedAppIDsUsed, 9)
        XCTAssertTrue(summary.warnings.contains(where: { $0.contains("Approaching App ID limit") }))
    }

    func testTaskManagerLifecycleAndRedaction() async {
        let manager = TaskManagerService()
        let id = await manager.start(title: "Inspect Demo.ipa", category: "IPA")
        var tasks = await manager.allTasks()
        XCTAssertEqual(tasks.first?.state, .running)

        await manager.finish(id: id, state: .failed, errorDetail: "token=secretvalue")
        tasks = await manager.allTasks()
        XCTAssertEqual(tasks.first?.state, .failed)
        XCTAssertTrue(tasks.first?.errorDetail?.contains("REDACTED") == true)

        await manager.clearFinished()
        tasks = await manager.allTasks()
        XCTAssertTrue(tasks.isEmpty)
    }

    func testStorageManagerDoesNotCrash() {
        let storage = StorageManagerService()
        let usage = storage.inspectUsage()
        XCTAssertGreaterThanOrEqual(usage.totalCacheBytes, 0)
    }
}
