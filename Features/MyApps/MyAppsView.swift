import SwiftUI

/// Tab 1 — My Apps (v0.2.0 Redesigned Dashboard)
/// Integrates Account Status, Free App Slots Gauge (with LocSign self-slot accounting),
/// Search, Filter, Grid/List toggle, and quick navigation to Account, Certificates, Refresh & Activity.
public struct MyAppsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var managedApps: [ManagedApp] = []
    @State private var searchText = ""
    @State private var useGrid = false
    @State private var alertMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: 14) {
                        accountAndSlotDashboard
                            .locSignEntrance(delay: 0.02)
                        LocalVPNStatusCard()
                            .locSignEntrance(delay: 0.06)
                        quickActionsRow
                            .locSignEntrance(delay: 0.1)

                        if filteredApps.isEmpty {
                            GlassCard(padding: 20) {
                                VStack(spacing: 10) {
                                    LocSignAssets.Heroes.appSlots
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 112, height: 112)
                                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                        .accessibilityHidden(true)

                                    Text("No Tracked Applications")
                                        .font(.headline)
                                        .foregroundColor(LocSignTheme.textPrimary)

                                    Text("LocSign never displays fabricated apps or guessed expiration dates. Inspect an IPA in the Install tab or sign in via Account Center when configured.")
                                        .font(.caption)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else if useGrid {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                                ForEach(filteredApps) { app in
                                    NavigationLink {
                                        ApplicationDetailView(app: app)
                                    } label: {
                                        appCard(app)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            ForEach(filteredApps) { app in
                                NavigationLink {
                                    ApplicationDetailView(app: app)
                                } label: {
                                    appCard(app)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("My Apps")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search apps or Bundle ID")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        useGrid.toggle()
                    } label: {
                        Image(systemName: useGrid ? "list.bullet" : "square.grid.2x2")
                    }
                    .accessibilityLabel(useGrid ? "Switch to list view" : "Switch to grid view")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        ActivityCenterView()
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("Activity Center")
                }
            }
            .alert("Unavailable", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .task {
                managedApps = await environment.appRepository.loadApps()
            }
            .onAppear {
                Task {
                    managedApps = await environment.appRepository.loadApps()
                }
            }
        }
    }

    private var accountAndSlotDashboard: some View {
        let summary = AppSlotCalculator.calculate(
            account: nil,
            apps: managedApps,
            trackedAppIDCount: 0,
            includeLocSignSelfSlot: true
        )
        return NavigationLink {
            AppleAccountCenterView()
        } label: {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        AppSlotGauge(used: summary.usedAppSlots, limit: summary.policy.maxActiveAppSlots, size: 74)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("FREE DEVELOPER POLICY")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(LocSignTheme.accentSecondary)
                                StatusBadge(title: "Local Track", color: LocSignTheme.statusNeutral)
                            }
                            Text(summary.availableAppSlots.map { "\($0) Available Slot(s)" } ?? "Unlimited")
                                .font(.headline)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text("Includes LocSign self-slot • Tap for Account Center")
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    if let maxIDs = summary.policy.maxAppIDsPerWindow {
                        UsageProgressBar(used: summary.trackedAppIDsUsed, limit: maxIDs, label: "App IDs tracked (7-day window)")
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var quickActionsRow: some View {
        HStack(spacing: 10) {
            NavigationLink {
                PairingCenterView()
            } label: {
                quickTile(icon: "link.badge.plus", title: "Pairing")
            }
            .buttonStyle(.plain)

            NavigationLink {
                RefreshCenterView()
            } label: {
                quickTile(icon: "arrow.clockwise", title: "Refresh")
            }
            .buttonStyle(.plain)

            NavigationLink {
                CertificateManagerView()
            } label: {
                quickTile(icon: "checkmark.seal", title: "Certs")
            }
            .buttonStyle(.plain)
        }
    }

    private func quickTile(icon: String, title: String) -> some View {
        GlassCard(padding: 12) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundColor(LocSignTheme.accentSecondary)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundColor(LocSignTheme.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var filteredApps: [ManagedApp] {
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return managedApps }
        let q = searchText.lowercased()
        return managedApps.filter { $0.name.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q) }
    }

    private func appCard(_ app: ManagedApp) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if useGrid {
                    Text(app.name)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                        .lineLimit(1)
                    StatusBadge(title: app.signingStatus.displayName, color: color(for: app.signingStatus))
                        .lineLimit(1)
                } else {
                    HStack {
                        Text(app.name)
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        StatusBadge(title: app.signingStatus.displayName, color: color(for: app.signingStatus))
                            .lineLimit(1)
                    }
                }
                Text("\(app.bundleIdentifier) • v\(app.version)")
                    .font(.caption2)
                    .foregroundColor(LocSignTheme.textSecondary)
                    .lineLimit(1)
                if let exp = app.provisioningExpirationDate {
                    Text("Profile: \(Date.locSignFormattedRemaining(exp.timeIntervalSinceNow))")
                        .font(.caption2)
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
}
