import Foundation

/// Coordinates top-level tab navigation across LocSign.
@MainActor
public final class AppCoordinator: ObservableObject {
    @Published public var selectedTab: AppTab = .myApps

    public init() {}

    public func openTab(_ tab: AppTab) {
        selectedTab = tab
    }
}
