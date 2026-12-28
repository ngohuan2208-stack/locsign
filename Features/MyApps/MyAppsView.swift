import SwiftUI

/// Tab 1 — My Apps
/// Only displays verified managed app records. Certificate and provisioning expirations
/// are displayed separately and are never inferred or fabricated.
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
                            GlassCard(padding: 22) {
                                VStack(spacing: 12) {
                                    LocSignAssets.States.noApps
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 76, height: 76)
                                        .foregroundColor(LocSignTheme.accentSecondary)
                                        .accessibilityHidden(true)

                                    Text("No Managed Applications")
                                        .font(.headline)
                                        .foregroundColor(LocSignTheme.textPrimary)

                                    Text("LocSign only displays verified installed applications with real certificate and provisioning expiration dates. Use the Install tab to inspect IPA archives safely.")
                                        .font(.subheadline)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                        .multilineTextAlignment(.center)

                                    StatusBadge(title: "Verified Data Only", color: LocSignTheme.accentSecondary)
                                        .padding(.top, 2)
                                }
                                .frame(maxWidth: .infinity)
                            }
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
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        ActivityCenterView()
                    } label: {
                        LocSignAssets.Icons.activityHistory
                            .resizable()
                            .scaledToFit()
                            .frame(width: 22, height: 22)
                            .foregroundColor(LocSignTheme.accent)
                    }
                    .accessibilityLabel("Activity Center")
                }
            }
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
                LocSignAssets.logo
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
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
                        Text("\(app.bundleIdentifier) • v\(app.version)" + (app.buildNumber.map { " (\($0))" } ?? ""))
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Spacer()
                    StatusBadge(title: app.signingStatus.displayName, color: color(for: app.signingStatus))
                }

                HStack {
                    Text("Install: \(app.installationStatus.displayName)")
                    Spacer()
                    Text("Size: \(app.formattedFileSize())")
                }
                .font(.caption2)
                .foregroundColor(LocSignTheme.textSecondary)

                if let certExp = app.certificateExpirationDate {
                    Text("Certificate expires: \(certExp.locSignShortDateTime)")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                } else {
                    Text("Certificate expiration: Not verified")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }

                if let profileExp = app.provisioningExpirationDate {
                    let remaining = Date.locSignFormattedRemaining(profileExp.timeIntervalSinceNow)
                    Text("Profile expires: \(profileExp.locSignShortDateTime) (\(remaining))")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                } else {
                    Text("Provisioning profile expiration: Not verified")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
            }
        }
    }

    private func color(for status: AppSigningStatus) -> Color {
        switch status {
        case .signed, .installed: return LocSignTheme.statusSuccess
        case .expiringSoon, .refreshRequired: return LocSignTheme.statusWarning
        case .expired, .invalidSignature, .signingFailed: return LocSignTheme.statusError
        case .notInstalled: return LocSignTheme.statusNeutral
        }
    }

    private func requestRefreshAll() async {
        await environment.logger.log(
            level: .info,
            category: "MyApps",
            message: "Refresh All requested; lifecycle engine requires verified signing/install integration."
        )
        await environment.activityCenter.record(
            ActivityRecord(
                taskType: .refreshStarted,
                status: .warning,
                summary: "Refresh All unavailable until signing & installation engine integration is completed."
            )
        )
        alertMessage = LocSignError.notImplemented(
            feature: "Application refresh",
            plannedPhase: "Phase 5"
        ).localizedDescription
    }
}
