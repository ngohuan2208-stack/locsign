import SwiftUI

/// Primary tab destinations for LocSign.
public enum AppTab: String, CaseIterable, Identifiable {
    case myApps
    case install
    case sources
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .myApps: return "My Apps"
        case .install: return "Install"
        case .sources: return "Sources"
        case .settings: return "Settings"
        }
    }

    public var systemImage: String {
        switch self {
        case .myApps: return "square.grid.2x2.fill"
        case .install: return "arrow.down.app.fill"
        case .sources: return "tray.full.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Four-tab root shell with native SwiftUI TabView.
public struct RootTabView: View {
    @EnvironmentObject private var coordinator: AppCoordinator

    public init() {}

    public var body: some View {
        TabView(selection: $coordinator.selectedTab) {
            MyAppsView()
                .tabItem {
                    Label(AppTab.myApps.title, systemImage: AppTab.myApps.systemImage)
                }
                .tag(AppTab.myApps)

            InstallView()
                .tabItem {
                    Label(AppTab.install.title, systemImage: AppTab.install.systemImage)
                }
                .tag(AppTab.install)

            SourcesView()
                .tabItem {
                    Label(AppTab.sources.title, systemImage: AppTab.sources.systemImage)
                }
                .tag(AppTab.sources)

            SettingsView()
                .tabItem {
                    Label(AppTab.settings.title, systemImage: AppTab.settings.systemImage)
                }
                .tag(AppTab.settings)
        }
        .tint(LocSignTheme.accent)
        .preferredColorScheme(.dark)
    }
}
