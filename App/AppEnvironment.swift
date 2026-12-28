import Foundation

/// Dependency injection container holding LocSign's modular services.
@MainActor
public final class AppEnvironment: ObservableObject {
    public let logger: DiagnosticLogging
    public let activityCenter: ActivityRecording
    public let taskManager: TaskManagerService
    public let storageManager: StorageManagerService
    public let keychain: KeychainStoring
    public let ipaProcessor: IPAProcessing
    public let accountService: AppleAccountProvider
    public let twoFactorService: TwoFactorAuthenticationProvider
    public let anisetteService: AnisetteProvider & AnisetteServerProvider
    public let signingEngine: SigningEngine
    public let provisioningService: CertificateManaging & ProvisioningManaging
    public let pairingService: PairingManaging
    public let deviceInstaller: DeviceInstalling
    public let sourceRepository: SourceRepositoryManaging
    public let appRepository: ManagedAppRepositoryManaging
    public let vpnMonitor: LocalVPNMonitoring
    public let autoRefreshService: AutoRefreshService

    public init(
        logger: DiagnosticLogging,
        activityCenter: ActivityRecording,
        taskManager: TaskManagerService,
        storageManager: StorageManagerService,
        keychain: KeychainStoring,
        ipaProcessor: IPAProcessing,
        accountService: AppleAccountProvider,
        twoFactorService: TwoFactorAuthenticationProvider,
        anisetteService: AnisetteProvider & AnisetteServerProvider,
        signingEngine: SigningEngine,
        provisioningService: CertificateManaging & ProvisioningManaging,
        pairingService: PairingManaging,
        deviceInstaller: DeviceInstalling,
        sourceRepository: SourceRepositoryManaging,
        appRepository: ManagedAppRepositoryManaging,
        vpnMonitor: LocalVPNMonitoring,
        autoRefreshService: AutoRefreshService
    ) {
        self.logger = logger
        self.activityCenter = activityCenter
        self.taskManager = taskManager
        self.storageManager = storageManager
        self.keychain = keychain
        self.ipaProcessor = ipaProcessor
        self.accountService = accountService
        self.twoFactorService = twoFactorService
        self.anisetteService = anisetteService
        self.signingEngine = signingEngine
        self.provisioningService = provisioningService
        self.pairingService = pairingService
        self.deviceInstaller = deviceInstaller
        self.sourceRepository = sourceRepository
        self.appRepository = appRepository
        self.vpnMonitor = vpnMonitor
        self.autoRefreshService = autoRefreshService
    }

    public static func live() -> AppEnvironment {
        let logger = DiagnosticLogger()
        let activityCenter = ActivityCenterService()
        let taskManager = TaskManagerService()
        let storageManager = StorageManagerService()
        let keychain = KeychainStore()
        let ipaProcessor = IPAProcessor(logger: logger, activity: activityCenter)
        let anisetteService = AnisetteService(logger: logger)
        let accountService = AppleAccountService(keychain: keychain, logger: logger, anisetteService: anisetteService)
        let signingService = SigningService()
        let provisioningService = ProvisioningService()
        let pairingService = PairingService(keychain: keychain, logger: logger)
        let installerService = DeviceInstallerService()
        let sourceRepository = SourceRepositoryService(logger: logger)
        let appRepository = ManagedAppRepository()
        let vpnMonitor = LocalVPNMonitorService()
        let autoRefreshService = AutoRefreshService(
            vpnMonitor: vpnMonitor,
            accountService: accountService,
            pairingService: pairingService,
            deviceInstaller: installerService,
            appRepository: appRepository,
            activityCenter: activityCenter,
            logger: logger
        )

        return AppEnvironment(
            logger: logger,
            activityCenter: activityCenter,
            taskManager: taskManager,
            storageManager: storageManager,
            keychain: keychain,
            ipaProcessor: ipaProcessor,
            accountService: accountService,
            twoFactorService: accountService,
            anisetteService: anisetteService,
            signingEngine: signingService,
            provisioningService: provisioningService,
            pairingService: pairingService,
            deviceInstaller: installerService,
            sourceRepository: sourceRepository,
            appRepository: appRepository,
            vpnMonitor: vpnMonitor,
            autoRefreshService: autoRefreshService
        )
    }
}
