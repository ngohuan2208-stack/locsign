import SwiftUI

/// Entry point for LocSign.
/// Sign locally. Install freely.
/// WStudio / Huân Ngô (wioos28)
@main
struct LocSignApp: App {
    @StateObject private var environment = AppEnvironment.live()
    @StateObject private var coordinator = AppCoordinator()

    var body: some Scene {
        WindowGroup {
            Group {
                if coordinator.hasCompletedOnboarding {
                    RootTabView()
                } else {
                    LoginView()
                }
            }
            .environmentObject(environment)
            .environmentObject(coordinator)
            .preferredColorScheme(.dark)
            .task {
                let info = DeviceInfoProvider.current()
                await environment.logger.log(
                    level: .info,
                    category: "App",
                    message: "LocSign v\(info.appVersion) (\(info.appBuild)) launched."
                )
            }
        }
    }
}
