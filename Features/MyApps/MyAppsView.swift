import SwiftUI

/// Tab 1 — My Apps
/// Displays the signed-in Apple ID account, Free App Slots gauge (including LocSign self-slot),
/// live LocalVPN & Auto-Refresh Green/Red status, quick actions, and tracked applications
/// (always showing LocSign itself so `1/3 SLOTS` matches the visible list).
public struct MyAppsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager
    @State private var managedApps: [ManagedApp] = []
    @State private var authState: AuthenticationState = .signedOut
    @State private var hasCustomCert = false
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

                        if useGrid {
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
            .navigationTitle(l10n.t("myapps.title"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: l10n.t("myapps.search_prompt"))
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
                Button(l10n.t("common.ok"), role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .task {
                await reload()
            }
            .onAppear {
                Task { await reload() }
            }
        }
    }

    private func reload() async {
        managedApps = await environment.appRepository.loadApps()
        authState = await environment.accountService.currentAuthenticationState()
        if let prov = environment.provisioningService as? ProvisioningService {
            hasCustomCert = await prov.hasCustomNonFreeCertificate()
        } else {
            hasCustomCert = false
        }
    }

    private var selfAppRecord: ManagedApp {
        let info = DeviceInfoProvider.current()
        return ManagedApp(
            id: AppSlotCalculator.locSignBundleID,
            name: "LocSign",
            bundleIdentifier: AppSlotCalculator.locSignBundleID,
            version: info.appVersion,
            buildNumber: info.appBuild,
            signingStatus: .installed,
            installationStatus: .installed,
            certificateName: nil,
            teamIdentifier: nil,
            signedDate: nil,
            certificateExpirationDate: nil,
            provisioningExpirationDate: nil,
            lastRefreshedDate: nil,
            fileSizeBytes: nil,
            isSelfApp: true,
            diagnosticsNote: l10n.t("myapps.self_note")
        )
    }

    private var combinedApps: [ManagedApp] {
        if managedApps.contains(where: { $0.bundleIdentifier == AppSlotCalculator.locSignBundleID }) {
            return managedApps
        }
        return [selfAppRecord] + managedApps
    }

    private var accountAndSlotDashboard: some View {
        let summary = AppSlotCalculator.calculate(
            account: nil,
            apps: managedApps,
            trackedAppIDCount: managedApps.count,
            includeLocSignSelfSlot: true
        )
        return NavigationLink {
            AppleAccountCenterView()
        } label: {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        LocSignSlotHeroView(
                            usedSlots: summary.usedAppSlots,
                            isUnlimited: hasCustomCert,
                            size: 80
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(hasCustomCert ? "CUSTOM / PAID CERT" : l10n.t("myapps.policy_free"))
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(hasCustomCert ? LocSignTheme.statusSuccess : LocSignTheme.accentSecondary)
                                StatusBadge(
                                    title: hasCustomCert ? "UNLIMITED" : "\(summary.usedAppSlots)/3 SLOTS",
                                    color: hasCustomCert ? LocSignTheme.statusSuccess : (summary.usedAppSlots >= 3 ? LocSignTheme.statusError : LocSignTheme.accentSecondary)
                                )
                            }
                            if case let .signedIn(email) = authState {
                                HStack(spacing: 5) {
                                    LocSignPulseDot(isActive: true, size: 6)
                                    Text(email)
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(LocSignTheme.textPrimary)
                                        .lineLimit(1)
                                }
                            } else {
                                Text(l10n.t("myapps.not_signed_in"))
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                            Text(hasCustomCert ? "No 3-app slot limit" : (summary.availableAppSlots.map { "\($0) Available Slot(s)" } ?? "Unlimited"))
                                .font(.headline)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text(l10n.t("myapps.self_slot_note"))
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    if !hasCustomCert, let maxIDs = summary.policy.maxAppIDsPerWindow {
                        UsageProgressBar(used: summary.trackedAppIDsUsed, limit: maxIDs, label: "App IDs tracked (7-day window)")
                    }
                }
            }
            .locSignShimmer(active: true, intensity: 0.14)
        }
        .buttonStyle(.plain)
    }

    private var quickActionsRow: some View {
        HStack(spacing: 8) {
            NavigationLink {
                PairingCenterView()
            } label: {
                quickTile(icon: "link.badge.plus", title: l10n.t("myapps.quick_pairing"))
            }
            .buttonStyle(.plain)

            NavigationLink {
                RefreshCenterView()
            } label: {
                quickTile(icon: "arrow.clockwise", title: l10n.t("myapps.quick_refresh"))
            }
            .buttonStyle(.plain)

            NavigationLink {
                CertificateManagerView()
            } label: {
                quickTile(icon: "checkmark.seal", title: l10n.t("myapps.quick_certs"))
            }
            .buttonStyle(.plain)

            NavigationLink {
                VynexInstallView()
            } label: {
                quickTile(icon: "arrow.down.app.fill", title: "VYNEX")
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
        let base = combinedApps
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return base }
        let q = searchText.lowercased()
        return base.filter { $0.name.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q) }
    }

    private func appCard(_ app: ManagedApp) -> some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if useGrid {
                    Text(app.name)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                        .lineLimit(1)
                    StatusBadge(
                        title: app.isSelfApp ? l10n.t("myapps.self_badge") : app.signingStatus.displayName,
                        color: app.isSelfApp ? LocSignTheme.accentSecondary : color(for: app.signingStatus)
                    )
                    .lineLimit(1)
                } else {
                    HStack {
                        Text(app.name)
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                            .lineLimit(1)
                        if app.isSelfApp {
                            StatusBadge(title: l10n.t("myapps.self_badge"), color: LocSignTheme.accentSecondary)
                                .lineLimit(1)
                        }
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
                        .font(.caption2.weight(.medium))
                        .foregroundColor(expirationColor(for: exp))
                }
                if let certExp = app.certificateExpirationDate {
                    Text("Cert: \(Date.locSignFormattedRemaining(certExp.timeIntervalSinceNow))")
                        .font(.caption2)
                        .foregroundColor(expirationColor(for: certExp))
                }
                if app.provisioningExpirationDate == nil && app.certificateExpirationDate == nil {
                    Text(l10n.language == .vietnamese ? "Hạn dùng: Chưa xác minh" : "Expires: Not verified")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary.opacity(0.85))
                }
            }
        }
    }

    private func expirationColor(for date: Date) -> Color {
        let remaining = date.timeIntervalSinceNow
        if remaining <= 0 { return LocSignTheme.statusError }
        if remaining <= 24 * 3600 { return LocSignTheme.statusError }
        if remaining <= 3 * 24 * 3600 { return LocSignTheme.statusWarning }
        return LocSignTheme.statusSuccess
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
