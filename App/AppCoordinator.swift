import Foundation

/// Coordinates top-level navigation and first-launch login/onboarding state across LocSign.
/// Only non-sensitive boolean preferences are stored in UserDefaults; secrets live in Keychain only.
@MainActor
public final class AppCoordinator: ObservableObject {
    private static let onboardingKey = "locsign.hasCompletedOnboarding"
    private static let offlineModeKey = "locsign.isOfflineMode"

    @Published public var selectedTab: AppTab = .myApps
    @Published public var hasCompletedOnboarding: Bool
    @Published public var isOfflineMode: Bool

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: Self.onboardingKey)
        self.isOfflineMode = defaults.bool(forKey: Self.offlineModeKey)
    }

    public func openTab(_ tab: AppTab) {
        selectedTab = tab
    }

    public func completeAuthenticatedOnboarding() {
        hasCompletedOnboarding = true
        isOfflineMode = false
        defaults.set(true, forKey: Self.onboardingKey)
        defaults.set(false, forKey: Self.offlineModeKey)
    }

    public func continueInOfflineMode() {
        hasCompletedOnboarding = true
        isOfflineMode = true
        defaults.set(true, forKey: Self.onboardingKey)
        defaults.set(true, forKey: Self.offlineModeKey)
    }

    public func returnToLogin() {
        hasCompletedOnboarding = false
        isOfflineMode = false
        selectedTab = .myApps
        defaults.set(false, forKey: Self.onboardingKey)
        defaults.set(false, forKey: Self.offlineModeKey)
    }
}
