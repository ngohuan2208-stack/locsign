import Foundation

/// Tracks the first-launch onboarding & self-reinstall bootstrap state.
public enum BootstrapFlowState: String, Equatable, Sendable {
    case needsLogin
    case readyToReinstall
    case completed
}

/// Coordinates top-level navigation, first-launch login gate, and self-reinstall bootstrap state.
/// Only non-sensitive boolean/enum flags are stored in UserDefaults; secrets live in Keychain only.
@MainActor
public final class AppCoordinator: ObservableObject {
    private static let onboardingKey = "locsign.hasCompletedOnboarding"
    private static let offlineModeKey = "locsign.isOfflineMode"
    private static let bootstrapCompletedKey = "locsign.hasCompletedSelfReinstall"

    @Published public var selectedTab: AppTab = .myApps
    @Published public var hasCompletedOnboarding: Bool
    @Published public var isOfflineMode: Bool
    @Published public var hasCompletedSelfReinstall: Bool

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasCompletedOnboarding = defaults.bool(forKey: Self.onboardingKey)
        self.isOfflineMode = defaults.bool(forKey: Self.offlineModeKey)
        self.hasCompletedSelfReinstall = defaults.bool(forKey: Self.bootstrapCompletedKey)
    }

    public var currentBootstrapState: BootstrapFlowState {
        if !hasCompletedOnboarding {
            return .needsLogin
        }
        if !isOfflineMode && !hasCompletedSelfReinstall {
            return .readyToReinstall
        }
        return .completed
    }

    public func openTab(_ tab: AppTab) {
        selectedTab = tab
    }

    /// Called ONLY after real authentication succeeds.
    /// If LocSign has not yet been reinstalled under the user's account, routes to ReinstallBootstrapView.
    public func completeAuthenticatedOnboarding() {
        hasCompletedOnboarding = true
        isOfflineMode = false
        defaults.set(true, forKey: Self.onboardingKey)
        defaults.set(false, forKey: Self.offlineModeKey)
    }

    /// Marks the self-reinstall bootstrap complete (only call after verified installation completes).
    /// After this, the reinstall prompt no longer appears, while Apple ID login stays enforced.
    public func markSelfReinstallCompleted() {
        hasCompletedSelfReinstall = true
        defaults.set(true, forKey: Self.bootstrapCompletedKey)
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
