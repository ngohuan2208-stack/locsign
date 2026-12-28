import SwiftUI

/// Entry point for **AirLoc** — the lightweight companion installer app for LocSign.
/// AirLoc focuses on: Apple ID sign-in -> Device Pairing (iOS 27+ Start Pairing / <27 file import)
/// -> Apple ID App Slots check -> Installing LocSign.
@main
struct AirLocApp: App {
    @StateObject private var environment = AppEnvironment.live()
    @StateObject private var coordinator = AppCoordinator()
    @StateObject private var l10n = LocalizationManager()

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                AirLocInstallerView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button {
                                l10n.toggleLanguage()
                            } label: {
                                Text(l10n.language == .english ? "VI" : "EN")
                                    .font(.caption.weight(.bold))
                            }
                            .accessibilityLabel("Switch language")
                        }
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
                    category: "AirLoc",
                    message: "AirLoc v\(info.appVersion) (\(info.appBuild)) launched."
                )
            }
        }
    }
}
