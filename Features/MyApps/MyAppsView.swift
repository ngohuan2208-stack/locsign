import SwiftUI

/// Tab 1 — My Apps
/// Only displays verified managed app records. Expiration dates are never fabricated.
public struct MyAppsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var managedApps: [ManagedApp] = []
    @State private var alertMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: LocSignTheme.standardSpacing) {
                        headerSummaryCard

                        if managedApps.isEmpty {
                            EmptyStateCard(
                                systemImage: "app.badge.checkmark",
                                title: "No Managed Applications",
                                message: "LocSign only displays verified installed applications and real provisioning data. On-device signing and installation are planned for Phases 4–5.",
                                badgeTitle: "Phase 1 Foundation",
                                badgeColor: LocSignTheme.accentSecondary
                            )
                        } else {
                            ForEach(managedApps) { app in
                                appRowCard(app)
                            }
                        }

                        Button {
                            Task { await requestRefreshAll() }
                        } label: {
                            Label("Refresh All", systemImage: "arrow.clockwise")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocSignTheme.accent)
                        .accessibilityHint("Attempts to refresh managed applications")
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("My Apps")
            .alert("Refresh Unavailable", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    private var headerSummaryCard: some View {
        GlassCard {
            HStack(spacing: 14) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 28))
                    .foregroundColor(LocSignTheme.accent)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("LocSign")
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Text("Sign locally. Install freely.")
                        .font(.subheadline)
                        .foregroundColor(LocSignTheme.textSecondary)
                }

                Spacer()

                StatusBadge(title: "\(managedApps.count) Apps", color: LocSignTheme.statusNeutral)
            }
        }
    }

    private func appRowCard(_ app: ManagedApp) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name)
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text("\(app.bundleIdentifier) • v\(app.version)")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Spacer()
                    StatusBadge(title: app.signingStatus.displayName, color: color(for: app.signingStatus))
                }

                if let expiration = app.provisioningExpirationDate {
                    let remaining = Date.locSignFormattedRemaining(expiration.timeIntervalSinceNow)
                    Text("Expires: \(expiration.locSignShortDateTime) (\(remaining))")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                } else {
                    Text("Provisioning expiration: Not verified")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
            }
        }
    }

    private func color(for status: AppSigningStatus) -> Color {
        switch status {
        case .signed: return LocSignTheme.statusSuccess
        case .expiringSoon, .refreshing: return LocSignTheme.statusWarning
        case .expired, .failed: return LocSignTheme.statusError
        case .unknown, .unsigned: return LocSignTheme.statusNeutral
        }
    }

    private func requestRefreshAll() async {
        await environment.logger.log(
            level: .info,
            category: "MyApps",
            message: "Refresh All requested; lifecycle engine is scheduled for Phase 6."
        )
        alertMessage = LocSignError.notImplemented(
            feature: "Application refresh",
            plannedPhase: "Phase 6"
        ).localizedDescription
    }
}
