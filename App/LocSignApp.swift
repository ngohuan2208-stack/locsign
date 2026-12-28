import SwiftUI

/// Entry point for LocSign.
/// Sign locally. Install freely.
/// WStudio / Huân Ngô (wioos28)
@main
struct LocSignApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var environment = AppEnvironment.live()
    @StateObject private var coordinator = AppCoordinator()
    @StateObject private var l10n = LocalizationManager()

    var body: some Scene {
        WindowGroup {
            Group {
                switch coordinator.currentBootstrapState {
                case .needsLogin:
                    LoginView()
                case .readyToReinstall:
                    ReinstallBootstrapView()
                case .completed:
                    RootTabView()
                }
            }
            .environmentObject(environment)
            .environmentObject(coordinator)
            .environmentObject(l10n)
            .preferredColorScheme(.dark)
            .task {
                let info = DeviceInfoProvider.current()
                await environment.logger.log(
                    level: .info,
                    category: "App",
                    message: "LocSign v\(info.appVersion) (\(info.appBuild)) launched."
                )
                await environment.autoRefreshService.runIfEligible(trigger: "Launch")
            }
            .onChange(of: scenePhase) { newPhase in
                if newPhase == .active {
                    Task {
                        await environment.autoRefreshService.runIfEligible(trigger: "Foreground")
                    }
                }
            }
        }
    }
}
