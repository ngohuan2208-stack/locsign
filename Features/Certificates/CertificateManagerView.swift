import SwiftUI
import UniformTypeIdentifiers

/// Certificate & Provisioning Manager screen.
/// Supports BOTH Apple ID certificates and custom `.p12` + `.mobileprovision` certificates
/// (Development, Ad-Hoc, Distribution, Enterprise — no forced 3-app cap for paid/custom certs).
/// Always displays real Validity, Expiration Date, and Days Remaining.
public struct CertificateManagerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager

    @State private var certificates: [SigningCertificateInfo] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var selectedFilter: ExpirationFilter = .all

    @State private var showP12Importer = false
    @State private var showProfileImporter = false
    @State private var pendingP12URL: URL?
    @State private var p12Password = ""
    @State private var showPasswordSheet = false

    @State private var feedbackMessage: String?
    @State private var isError = false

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
                        glowColor: certificates.isEmpty ? LocSignTheme.accentSecondary : LocSignTheme.statusSuccess
                    )

                    importActionsCard

                    if let feedbackMessage {
                        GlassCard(padding: 12) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .foregroundColor(isError ? LocSignTheme.statusError : LocSignTheme.statusSuccess)
                                Text(feedbackMessage)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textPrimary)
                            }
                        }
                    }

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
                            title: l10n.language == .vietnamese ? "Chưa có chứng chỉ nào" : "No Certificates Loaded",
                            message: l10n.language == .vietnamese
                                ? "Nhập file .p12 (chứng chỉ nhà phát triển, doanh nghiệp, chứng chỉ mua ngoài) để lưu an toàn trong Keychain. Không giới hạn 3 ứng dụng với chứng chỉ trả phí."
                                : "Import a .p12 certificate (Development, Distribution, Enterprise, or custom cert) stored securely in Keychain. Paid/custom certs have no 3-app limit.",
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
                            title: l10n.language == .vietnamese ? "Chưa có Provisioning Profile" : "No Provisioning Profiles",
                            message: l10n.language == .vietnamese
                                ? "Nhập file .mobileprovision để đọc thật ngày hết hạn, Team ID, Bundle ID và Entitlements."
                                : "Import a .mobileprovision file to parse real expiration date, Team ID, Bundle ID, and entitlements.",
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
        .fileImporter(
            isPresented: $showP12Importer,
            allowedContentTypes: [UTType(filenameExtension: "p12") ?? .pkcs12, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }
                pendingP12URL = url
                p12Password = ""
                showPasswordSheet = true
            case let .failure(error):
                isError = true
                feedbackMessage = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $showProfileImporter,
            allowedContentTypes: [UTType(filenameExtension: "mobileprovision") ?? .data, .data],
            allowsMultipleSelection: false
        ) { result in
            handleProfileImport(result)
        }
        .sheet(isPresented: $showPasswordSheet) {
            p12PasswordSheet
        }
        .task {
            await reload()
        }
    }

    private var importActionsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(l10n.language == .vietnamese ? "Nhập chứng chỉ & Profile (Không chỉ Apple ID)" : "Import Certificate & Profile (Custom / Paid / Apple ID)")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                Text(
                    l10n.language == .vietnamese
                        ? "Hỗ trợ mọi loại chứng chỉ .p12 & .mobileprovision. Dữ liệu nhạy cảm chỉ lưu trong Keychain."
                        : "Supports .p12 & .mobileprovision for Development, Distribution, and Enterprise. Secrets stay strictly in Keychain."
                )
                .font(.caption2)
                .foregroundColor(LocSignTheme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        showP12Importer = true
                    } label: {
                        Label("Import .p12", systemImage: "key.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)

                    Button {
                        showProfileImporter = true
                    } label: {
                        Label("Import Profile", systemImage: "doc.badge.plus")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                }
            }
        }
    }

    private var p12PasswordSheet: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()
                VStack(spacing: 16) {
                    Text(l10n.language == .vietnamese ? "Nhập mật khẩu file .p12" : "Enter .p12 Password")
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    if let pendingP12URL {
                        Text(pendingP12URL.lastPathComponent)
                            .font(.caption)
                            .foregroundColor(LocSignTheme.accentSecondary)
                    }
                    SecureField(l10n.language == .vietnamese ? "Mật khẩu chứng chỉ" : "Certificate password", text: $p12Password)
                        .textContentType(.password)
                        .padding(12)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.75))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)
                    Button {
                        Task { await confirmP12Import() }
                    } label: {
                        Text(l10n.language == .vietnamese ? "Xác thực & Lưu vào Keychain" : "Validate & Save to Keychain")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    Spacer()
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        p12Password = ""
                        pendingP12URL = nil
                        showPasswordSheet = false
                    }
                }
            }
        }
    }

    private func reload() async {
        certificates = await environment.provisioningService.listCertificates()
        profiles = await environment.provisioningService.listProfiles()
    }

    private func confirmP12Import() async {
        guard let url = pendingP12URL else { return }
        defer {
            p12Password = ""
            pendingP12URL = nil
            showPasswordSheet = false
        }
        guard let service = environment.provisioningService as? ProvisioningService else { return }
        do {
            let cert = try await service.importP12(from: url, password: p12Password)
            await reload()
            isError = false
            feedbackMessage = "Imported certificate '\(cert.commonName)' (\(cert.certificateType)) into Keychain."
        } catch {
            isError = true
            feedbackMessage = error.localizedDescription
        }
    }

    private func handleProfileImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .failure(error):
            isError = true
            feedbackMessage = error.localizedDescription
        case let .success(urls):
            guard let url = urls.first else { return }
            Task {
                guard let service = environment.provisioningService as? ProvisioningService else { return }
                do {
                    let profile = try await service.importProvisioningProfile(from: url)
                    await reload()
                    isError = false
                    feedbackMessage = "Imported profile '\(profile.name)'."
                } catch {
                    isError = true
                    feedbackMessage = error.localizedDescription
                }
            }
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
        let isExpired = level == .expired
        return GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(cert.commonName)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    StatusBadge(
                        title: cert.expirationDate == nil ? "KEYCHAIN" : (isExpired ? "EXPIRED" : "VALID"),
                        color: cert.expirationDate == nil ? LocSignTheme.statusSuccess : color(for: level)
                    )
                }
                Text("Type: \(cert.certificateType) • Team: \(cert.teamIdentifier ?? "Unlinked")")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)
                if let exp = cert.expirationDate {
                    HStack {
                        Text("Expires: \(exp.locSignShortDateTime)")
                            .font(.caption)
                            .foregroundColor(color(for: level))
                        Spacer()
                        Text(Date.locSignFormattedRemaining(exp.timeIntervalSinceNow))
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(color(for: level))
                    }
                } else {
                    Text("Expires: Import matching .mobileprovision to read expiry date")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
                HStack {
                    Text("Profiles: \(cert.associatedProfileIDs.count) • Apps: \(cert.associatedAppIDs.count)")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                    Spacer()
                    Button(role: .destructive) {
                        Task {
                            if let service = environment.provisioningService as? ProvisioningService {
                                await service.removeCertificate(id: cert.id)
                                await reload()
                            }
                        }
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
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
                        .lineLimit(1)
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
                    HStack {
                        Text("Expires: \(exp.locSignShortDateTime)")
                            .font(.caption)
                            .foregroundColor(color(for: level))
                        Spacer()
                        Text(Date.locSignFormattedRemaining(exp.timeIntervalSinceNow))
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(color(for: level))
                    }
                }
                HStack {
                    Text("Entitlements: \(profile.entitlements.count) • Devices: \(profile.supportedDevices.count)")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                    Spacer()
                    Button(role: .destructive) {
                        Task {
                            if let service = environment.provisioningService as? ProvisioningService {
                                await service.removeProfile(id: profile.id)
                                await reload()
                            }
                        }
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                }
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
