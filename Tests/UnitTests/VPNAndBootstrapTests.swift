import XCTest
@testable import LocSign

private struct StubVPNMonitor: LocalVPNMonitoring {
    let status: LocalVPNStatus
    func currentStatus() -> LocalVPNStatus { status }
}

final class VPNAndBootstrapTests: XCTestCase {
    @MainActor
    func testBootstrapFlowTransitions() {
        let suiteName = "com.wstudio.locsign.tests.bootstrap.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coordinator = AppCoordinator(defaults: defaults)
        XCTAssertEqual(coordinator.currentBootstrapState, .needsLogin)

        // Authenticated sign-in routes to ReinstallBootstrapView once
        coordinator.completeAuthenticatedOnboarding()
        XCTAssertEqual(coordinator.currentBootstrapState, .readyToReinstall)

        // After genuine reinstall completes, button disappears permanently while login stays enforced
        coordinator.markSelfReinstallCompleted()
        XCTAssertEqual(coordinator.currentBootstrapState, .completed)

        // Logging out returns to LoginView, while remembering reinstall is already done
        coordinator.returnToLogin()
        XCTAssertEqual(coordinator.currentBootstrapState, .needsLogin)

        coordinator.completeAuthenticatedOnboarding()
        XCTAssertEqual(coordinator.currentBootstrapState, .completed)
    }

    func testAutoRefreshSkipsWhenPrerequisitesRed() async {
        let suiteName = "com.wstudio.locsign.tests.autorefresh.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let logger = DiagnosticLogger()
        let activity = ActivityCenterService()
        let keychain = KeychainStore(service: "com.wstudio.locsign.tests.ar")
        let auth = AppleAccountService(keychain: keychain, logger: logger)
        let pairing = PairingService()
        let installer = DeviceInstallerService()
        let repo = ManagedAppRepository(storageURL: FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json"))

        let disconnectedVPN = StubVPNMonitor(status: LocalVPNStatus(isConnected: false, activeInterfaces: [], detail: "No tunnel"))
        let service = AutoRefreshService(
            vpnMonitor: disconnectedVPN,
            accountService: auth,
            pairingService: pairing,
            deviceInstaller: installer,
            appRepository: repo,
            activityCenter: activity,
            logger: logger,
            defaults: defaults
        )

        let readiness = await service.evaluateReadiness()
        XCTAssertFalse(readiness.isFullyReady)
        XCTAssertFalse(readiness.vpnStatus.isConnected)
        XCTAssertFalse(readiness.isAuthenticated)
        XCTAssertTrue(readiness.blockingReasons.contains(where: { $0.contains("LocalVPN") }))

        let outcome = await service.runIfEligible(trigger: "Test")
        guard case let .skipped(reasons) = outcome else {
            return XCTFail("Expected .skipped when prerequisites are missing, got \(outcome)")
        }
        XCTAssertFalse(reasons.isEmpty)

        await service.setEnabled(false)
        let disabledOutcome = await service.runIfEligible(trigger: "Test")
        XCTAssertEqual(disabledOutcome, .disabled)
    }
}
