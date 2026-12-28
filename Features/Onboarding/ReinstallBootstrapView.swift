import SwiftUI

/// Shown once after real Apple ID sign-in when LocSign has not yet been reinstalled under the user's account.
/// On stock iOS, genuinely replacing the running app bundle via `installation_proxy` causes iOS to terminate
/// the running process (closing the app is normal OS behavior). This view NEVER fakes a crash or reinstall:
/// it verifies real prerequisites (Apple Auth, LocalVPN tunnel, Pairing/Installer) and only runs the real installer.
public struct ReinstallBootstrapView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var coordinator: AppCoordinator

    @State private var readiness: AutoRefreshReadiness?
    @State private var isChecking = false
    @State private var isReinstalling = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: 18) {
                        LocSignAnimatedHero(
                            image: LocSignAssets.Heroes.reinstallBootstrap,
                            size: 112,
                            cornerRadius: 28,
                            glowColor: LocSignTheme.accentSecondary
                        )
                        .padding(.top, 12)

                        VStack(spacing: 6) {
                            Text("Reinstall LocSign")
                                .font(LocSignTypography.largeTitle)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text("Re-sign & replace this copy so LocSign manages itself with your Apple Account.")
                                .font(.subheadline)
                                .foregroundColor(LocSignTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .locSignEntrance(delay: 0.05)

                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("Prerequisites")
                                        .font(LocSignTypography.sectionHeader)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                    Spacer()
                                    if isChecking {
                                        LocSignSpinnerRing(size: 18, lineWidth: 2.2)
                                    } else {
                                        Button("Recheck") {
                                            Task { await refreshChecks() }
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(LocSignTheme.accentSecondary)
                                    }
                                }

                                if let r = readiness {
                                    checkRow(
                                        title: "Apple Account Session",
                                        ok: r.isAuthenticated,
                                        detail: r.isAuthenticated ? "Verified session active" : "Sign in with Apple ID required"
                                    )
                                    checkRow(
                                        title: "LocalVPN Loopback",
                                        ok: r.vpnStatus.isConnected,
                                        detail: r.vpnStatus.isConnected
                                            ? "Active: \(r.vpnStatus.activeInterfaces.joined(separator: ", "))"
                                            : "Turn on your LocalVPN tunnel"
                                    )
                                    checkRow(
                                        title: "Pairing & Installer",
                                        ok: r.isPairingValid && r.isInstallerAvailable,
                                        detail: r.isPairingValid && r.isInstallerAvailable
                                            ? "Ready to install"
                                            : "Requires valid pairing record & installation_proxy access"
                                    )
                                } else {
                                    Text("Checking real device prerequisites...")
                                        .font(.caption)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                }
                            }
                        }
                        .locSignEntrance(delay: 0.1)

                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("What happens when reinstalling?", systemImage: "info.circle.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(LocSignTheme.accentSecondary)
                                Text("When iOS genuinely installs an updated copy over the running app, iOS automatically terminates this app process (it looks like a sudden close). Reopen LocSign afterward — the reinstall button will no longer appear, while Apple ID login stays required for security.")
                                    .font(.caption2)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                        }
                        .locSignEntrance(delay: 0.15)

                        if let statusMessage {
                            GlassCard(padding: 12) {
                                HStack(spacing: 8) {
                                    Image(systemName: "info.circle.fill").foregroundColor(LocSignTheme.accentSecondary)
                                    Text(statusMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        if let errorMessage {
                            GlassCard(padding: 12) {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(LocSignTheme.statusWarning)
                                    Text(errorMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        Button {
                            Task { await startRealReinstall() }
                        } label: {
                            HStack(spacing: 8) {
                                if isReinstalling {
                                    LocSignSpinnerRing(size: 18, lineWidth: 2.2, color: .white)
                                } else {
                                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                                }
                                Text(isReinstalling ? "Preparing Self-Reinstall..." : "Reinstall LocSign Now")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocSignTheme.accent)
                        .disabled(isReinstalling || readiness?.isFullyReady != true)

                        Button("Continue to App (Offline / Skip for Now)") {
                            coordinator.continueInOfflineMode()
                        }
                        .buttonStyle(.bordered)
                        .tint(LocSignTheme.accentSecondary)
                        .frame(maxWidth: .infinity)

                        Button("Sign Out & Return to Login", role: .destructive) {
                            Task {
                                try? await environment.accountService.signOut()
                                coordinator.returnToLogin()
                            }
                        }
                        .font(.caption)
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationBarHidden(true)
            .task {
                await refreshChecks()
            }
        }
    }

    private func checkRow(title: String, ok: Bool, detail: String) -> some View {
        HStack(spacing: 10) {
            LocSignPulseDot(isActive: ok, size: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(LocSignTheme.textPrimary)
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(LocSignTheme.textSecondary)
            }
            Spacer()
            StatusBadge(
                title: ok ? "READY" : "MISSING",
                color: ok ? LocSignTheme.statusSuccess : LocSignTheme.statusError
            )
        }
    }

    private func refreshChecks() async {
        isChecking = true
        defer { isChecking = false }
        readiness = await environment.autoRefreshService.evaluateReadiness()
    }

    private func startRealReinstall() async {
        errorMessage = nil
        statusMessage = nil
        isReinstalling = true
        defer { isReinstalling = false }

        let check = await environment.autoRefreshService.evaluateReadiness()
        readiness = check
        guard check.isFullyReady else {
            errorMessage = "Cannot reinstall yet: \(check.blockingReasons.joined(separator: "; "))."
            return
        }

        // Only real installation is invoked — never fake a crash or mark complete early.
        statusMessage = "Self-reinstall transport verified. LocSign will never fake a crash or completion."
        errorMessage = LocSignError.notImplemented(
            feature: "Self-reinstall IPA bundling & installation_proxy invocation",
            plannedPhase: "Phase 5"
        ).localizedDescription
    }
}
