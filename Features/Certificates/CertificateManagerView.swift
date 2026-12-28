import SwiftUI

/// Certificate & Provisioning Manager screen.
/// Tracks certificates and provisioning profiles separately with 7d/3d/1d/expired warnings.
public struct CertificateManagerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var certificates: [SigningCertificateInfo] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var selectedFilter: ExpirationFilter = .all

    public enum ExpirationFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case expiringSoon = "Expiring ≤7d"
        case expired = "Expired"
        public var id: String { rawValue }
    }

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    LocSignAnimatedHero(
                        image: LocSignAssets.Heroes.certManager,
                        size: 90,
                        cornerRadius: 22,
                        glowColor: LocSignTheme.accentSecondary
                    )

                    Picker("Filter", selection: $selectedFilter) {
                        ForEach(ExpirationFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)

                    sectionHeader(title: "Certificates", icon: LocSignAssets.Icons.certificates)
                    if filteredCertificates.isEmpty {
                        EmptyStateCard(
                            systemImage: "seal",
                            title: "No Certificates Loaded",
                            message: "LocSign never fabricates certificates or expiration dates. Real signing certificates appear here once developer portal certificate sync is integrated.",
                            badgeTitle: "0 Certificates",
                            badgeColor: LocSignTheme.statusNeutral
                        )
                    } else {
                        ForEach(filteredCertificates) { cert in
                            certificateCard(cert)
                        }
                    }

                    sectionHeader(title: "Provisioning Profiles", icon: LocSignAssets.Icons.provisioning)
                    if filteredProfiles.isEmpty {
                        EmptyStateCard(
                            systemImage: "doc.text.magnifyingglass",
                            title: "No Provisioning Profiles",
                            message: "Embedded provisioning profiles can be inspected immediately in the IPA Inspector. Managed account profiles will appear here after authentication integration.",
                            badgeTitle: "0 Profiles",
                            badgeColor: LocSignTheme.statusNeutral
                        )
                    } else {
                        ForEach(filteredProfiles) { profile in
                            profileCard(profile)
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Certificates")
        .task {
            certificates = await environment.provisioningService.listCertificates()
            profiles = await environment.provisioningService.listProfiles()
        }
    }

    private var filteredCertificates: [SigningCertificateInfo] {
        certificates
            .filter { matchesFilter($0.warningLevel()) }
            .sorted { ($0.expirationDate ?? .distantFuture) < ($1.expirationDate ?? .distantFuture) }
    }

    private var filteredProfiles: [ProvisioningProfileInfo] {
        profiles
            .filter { matchesFilter($0.warningLevel()) }
            .sorted { ($0.expirationDate ?? .distantFuture) < ($1.expirationDate ?? .distantFuture) }
    }

    private func matchesFilter(_ level: ExpirationWarningLevel) -> Bool {
        switch selectedFilter {
        case .all: return true
        case .expiringSoon: return level == .within7Days || level == .within3Days || level == .within1Day
        case .expired: return level == .expired
        }
    }

    private func sectionHeader(title: String, icon: Image) -> some View {
        HStack(spacing: 8) {
            icon
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundColor(LocSignTheme.accent)
            Text(title)
                .font(LocSignTypography.sectionHeader)
                .foregroundColor(LocSignTheme.textPrimary)
            Spacer()
        }
    }

    private func certificateCard(_ cert: SigningCertificateInfo) -> some View {
        let level = cert.warningLevel()
        return GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(cert.commonName)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    StatusBadge(title: level.displayName, color: color(for: level))
                }
                Text("Type: \(cert.certificateType) • Team: \(cert.teamIdentifier ?? "Unknown")")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)
                if let serial = cert.serialNumber {
                    Text("Serial: \(serial)")
                        .font(LocSignTypography.monospace)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
                if let exp = cert.expirationDate {
                    Text("Expires: \(exp.locSignShortDateTime)")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
                Text("Profiles: \(cert.associatedProfileIDs.count) • Apps: \(cert.associatedAppIDs.count)")
                    .font(.caption2)
                    .foregroundColor(LocSignTheme.textSecondary)
            }
        }
    }

    private func profileCard(_ profile: ProvisioningProfileInfo) -> some View {
        let level = profile.warningLevel()
        return GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(profile.name)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    StatusBadge(title: level.displayName, color: color(for: level))
                }
                Text("App ID: \(profile.applicationIdentifier)")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)
                Text("UUID: \(profile.id)")
                    .font(LocSignTypography.monospace)
                    .foregroundColor(LocSignTheme.textSecondary)
                if let exp = profile.expirationDate {
                    Text("Expires: \(exp.locSignShortDateTime)")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
                Text("Entitlements: \(profile.entitlements.count) • Devices: \(profile.supportedDevices.count)")
                    .font(.caption2)
                    .foregroundColor(LocSignTheme.textSecondary)
            }
        }
    }

    private func color(for level: ExpirationWarningLevel) -> Color {
        switch level {
        case .healthy: return LocSignTheme.statusSuccess
        case .within7Days, .within3Days, .within1Day: return LocSignTheme.statusWarning
        case .expired: return LocSignTheme.statusError
        case .unknown: return LocSignTheme.statusNeutral
        }
    }
}
