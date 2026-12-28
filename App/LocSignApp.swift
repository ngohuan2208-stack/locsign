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
            RootTabView()
                .environmentObject(environment)
                .environmentObject(coordinator)
                .task {
                    await environment.logger.log(
                        level: .info,
                        category: "App",
                        message: "LocSign v0.1.0 launched (Phase 1 foundation)."
                    )
                }
        }
    }
}
