import Foundation

/// Live Green/Red readiness evaluation for automatic app refresh on launch/foreground.
public struct AutoRefreshReadiness: Equatable, Sendable {
    public let vpnStatus: LocalVPNStatus
    public let isAuthenticated: Bool
    public let isPairingValid: Bool
    public let isInstallerAvailable: Bool
    public let installerDetail: String
    public let checkedAt: Date

    public var isFullyReady: Bool {
        vpnStatus.isConnected && isAuthenticated && isPairingValid && isInstallerAvailable
    }

    public init(
        vpnStatus: LocalVPNStatus,
        isAuthenticated: Bool,
        isPairingValid: Bool,
        isInstallerAvailable: Bool,
        installerDetail: String,
        checkedAt: Date = Date()
    ) {
        self.vpnStatus = vpnStatus
        self.isAuthenticated = isAuthenticated
        self.isPairingValid = isPairingValid
        self.isInstallerAvailable = isInstallerAvailable
        self.installerDetail = installerDetail
        self.checkedAt = checkedAt
    }

    public var blockingReasons: [String] {
        var reasons: [String] = []
        if !vpnStatus.isConnected {
            reasons.append("LocalVPN is not active")
        }
        if !isAuthenticated {
            reasons.append("Apple Account is not signed in")
        }
        if !isPairingValid {
            reasons.append("Pairing record is not imported or invalid")
        }
        if !isInstallerAvailable {
            reasons.append(installerDetail)
        }
        return reasons
    }
}

public enum AutoRefreshOutcome: Equatable, Sendable {
    case disabled
    case skipped(reasons: [String])
    case noAppsDue
    case failed(reason: String)
}

/// Coordinates real prerequisite checks and triggers auto-refresh ONLY when all conditions are green.
/// Never simulates a successful refresh or fakes LocalVPN connectivity.
public actor AutoRefreshService {
    private static let enabledKey = "locsign.autoRefreshEnabled"

    private let vpnMonitor: LocalVPNMonitoring
    private let accountService: AppleAccountProvider
    private let pairingService: PairingManaging
    private let deviceInstaller: DeviceInstalling
    private let appRepository: ManagedAppRepositoryManaging
    private let activityCenter: ActivityRecording
    private let logger: DiagnosticLogging
    private let defaults: UserDefaults

    public init(
        vpnMonitor: LocalVPNMonitoring,
        accountService: AppleAccountProvider,
        pairingService: PairingManaging,
        deviceInstaller: DeviceInstalling,
        appRepository: ManagedAppRepositoryManaging,
        activityCenter: ActivityRecording,
        logger: DiagnosticLogging,
        defaults: UserDefaults = .standard
    ) {
        self.vpnMonitor = vpnMonitor
        self.accountService = accountService
        self.pairingService = pairingService
        self.deviceInstaller = deviceInstaller
        self.appRepository = appRepository
        self.activityCenter = activityCenter
        self.logger = logger
        self.defaults = defaults
    }

    public func isEnabled() -> Bool {
        if defaults.object(forKey: Self.enabledKey) == nil {
            return true // Enabled by default so readiness checks run automatically on open
        }
        return defaults.bool(forKey: Self.enabledKey)
    }

    public func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
    }

    public func evaluateReadiness() async -> AutoRefreshReadiness {
        let vpn = vpnMonitor.currentStatus()
        let authState = await accountService.currentAuthenticationState()
        let isAuthed: Bool
        if case .signedIn = authState {
            isAuthed = true
        } else {
            isAuthed = false
        }

        let pairing = await pairingService.currentPairingStatus()
        let installerAvailability = await deviceInstaller.checkServiceAvailability()
        let installerOK: Bool
        let installerDetail: String
        switch installerAvailability {
        case .success:
            installerOK = true
            installerDetail = "Available"
        case let .failure(error):
            installerOK = false
            installerDetail = error.localizedDescription
        }

        return AutoRefreshReadiness(
            vpnStatus: vpn,
            isAuthenticated: isAuthed,
            isPairingValid: pairing.isValid,
            isInstallerAvailable: installerOK,
            installerDetail: installerDetail
        )
    }

    @discardableResult
    public func runIfEligible(trigger: String = "Launch") async -> AutoRefreshOutcome {
        guard isEnabled() else {
            return .disabled
        }

        let readiness = await evaluateReadiness()
        guard readiness.isFullyReady else {
            let reasons = readiness.blockingReasons
            await logger.log(
                level: .info,
                category: "AutoRefresh",
                message: "[\(trigger)] Skipped auto-refresh: \(reasons.joined(separator: "; "))"
            )
            return .skipped(reasons: reasons)
        }

        let apps = await appRepository.loadApps()
        let dueApps = apps.filter { app in
            if app.signingStatus == .refreshRequired || app.signingStatus == .expiringSoon || app.signingStatus == .expired {
                return true
            }
            if let exp = app.provisioningExpirationDate, exp.timeIntervalSinceNow <= 2 * 24 * 3600 {
                return true
            }
            return false
        }

        guard !dueApps.isEmpty else {
            await logger.log(level: .info, category: "AutoRefresh", message: "[\(trigger)] Prerequisites green, no apps due for refresh.")
            return .noAppsDue
        }

        await activityCenter.record(
            ActivityRecord(
                taskType: .refreshStarted,
                status: .info,
                summary: "Auto-refresh started for \(dueApps.count) app(s) via \(trigger)"
            )
        )
        let reason = LocSignError.notImplemented(
            feature: "Automated re-sign & refresh execution",
            plannedPhase: "Phase 5"
        ).localizedDescription
        await logger.log(level: .warning, category: "AutoRefresh", message: reason)
        return .failed(reason: reason)
    }
}
