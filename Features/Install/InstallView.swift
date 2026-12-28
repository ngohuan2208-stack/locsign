import SwiftUI
import UniformTypeIdentifiers

/// Tab 2 — Install (v0.2.0 Redesigned Workspace)
/// Supports real pure-Swift IPA inspection, Recent Imports, Pre-Signing Review,
/// and transparent 8-step signing readiness (never fakes progress or success).
public struct InstallView: View {
    public enum SigningSourceMode: String, CaseIterable, Identifiable {
        case appleID = "Apple ID"
        case customCert = ".p12 Cert"
        public var id: String { rawValue }
    }

    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager
    @State private var isShowingImporter = false
    @State private var remoteURLText = ""
    @State private var latestReport: IPAInspectionReport?
    @State private var recentReports: [IPAInspectionReport] = []
    @State private var authState: AuthenticationState = .signedOut
    @State private var certificates: [SigningCertificateInfo] = []
    @State private var profiles: [ProvisioningProfileInfo] = []
    @State private var signingMode: SigningSourceMode = .appleID
    @State private var statusMessage: String?
    @State private var lastErrorMessage: String?
    @State private var isWorking = false

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: 14) {
                        importHeroCard

                        NavigationLink {
                            VynexInstallView()
                        } label: {
                            GlassCard(padding: 12) {
                                HStack(spacing: 12) {
                                    LocSignAssets.Heroes.sourceCatalog
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Install Latest VYNEX")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(LocSignTheme.textPrimary)
                                        Text("Fetch latest release from ngohuan2208-stack/VYNEX")
                                            .font(.caption2)
                                            .foregroundColor(LocSignTheme.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.down.circle.fill")
                                        .foregroundColor(LocSignTheme.accentSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        if let report = latestReport {
                            NavigationLink {
                                IPAInspectorView(report: report)
                            } label: {
                                latestReportCard(report)
                            }
                            .buttonStyle(.plain)

                            preSigningReviewCard(report)
                        }

                        if recentReports.count > 1 {
                            recentImportsCard
                        }

                        urlImportCard
                        signingStepsCard

                        if let statusMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "info.circle.fill").foregroundColor(LocSignTheme.accentSecondary)
                                    Text(statusMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        if let lastErrorMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(LocSignTheme.statusWarning)
                                    Text(lastErrorMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("Install")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $isShowingImporter,
                allowedContentTypes: [UTType(filenameExtension: "ipa") ?? .data, .zip],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .task {
                authState = await environment.accountService.currentAuthenticationState()
                certificates = await environment.provisioningService.listCertificates()
                profiles = await environment.provisioningService.listProfiles()
            }
        }
    }

    private var importHeroCard: some View {
        GlassCard {
            VStack(spacing: 12) {
                HStack(spacing: 14) {
                    LocSignAssets.Heroes.ipaPackage
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("IPA Import & Inspector")
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text("ZIP Slip, bomb guard, Info.plist & SHA-256")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                        StatusBadge(title: "Inspector Active", color: LocSignTheme.statusSuccess)
                    }
                    Spacer()
                }

                Button {
                    isShowingImporter = true
                } label: {
                    HStack {
                        if isWorking { ProgressView().tint(.white) }
                        else { Image(systemName: "doc.badge.plus") }
                        Text(isWorking ? "Analyzing IPA..." : "Import IPA from Files")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                }
                .buttonStyle(.borderedProminent)
                .tint(LocSignTheme.accent)
                .disabled(isWorking)
            }
        }
    }

    private func latestReportCard(_ report: IPAInspectionReport) -> some View {
        GlassCard {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(report.metadata?.appName ?? report.fileName)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    if let meta = report.metadata {
                        Text("\(meta.bundleIdentifier) • v\(meta.version)")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Text("\(report.entryCount) entries • Tap to inspect full report")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.accentSecondary)
                }
                Spacer()
                StatusBadge(
                    title: report.hasBlockingIssues ? "Issues" : "Valid",
                    color: report.hasBlockingIssues ? LocSignTheme.statusError : LocSignTheme.statusSuccess
                )
            }
        }
    }

    private func preSigningReviewCard(_ report: IPAInspectionReport) -> some View {
        let slots = AppSlotCalculator.calculate(account: nil, apps: [], includeLocSignSelfSlot: true)
        let bundleID = report.metadata?.bundleIdentifier ?? ""
        let matchingProfile = profiles.first(where: { $0.matches(bundleIdentifier: bundleID) })
        let accountText: String = {
            if case let .signedIn(email) = authState { return email }
            return l10n.language == .vietnamese ? "Chưa đăng nhập" : "Not Signed In"
        }()

        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(l10n.language == .vietnamese ? "Kiểm tra trước khi ký & cài" : "Pre-Signing Review")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)

                Picker("Signing Source", selection: $signingMode) {
                    ForEach(SigningSourceMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                reviewRow("Target Bundle ID", bundleID.isEmpty ? "Unknown" : bundleID)
                reviewRow("Entitlements Found", "\(report.metadata?.entitlements.count ?? 0)")

                if signingMode == .appleID {
                    reviewRow("Apple ID", accountText)
                    reviewRow("Tracked App Slots", slots.availableAppSlots.map { "\($0) available (local)" } ?? "Unlimited")
                } else {
                    reviewRow("Imported .p12", certificates.first?.commonName ?? (l10n.language == .vietnamese ? "Chưa có .p12" : "None"))
                    reviewRow("Matching Profile", matchingProfile?.name ?? (l10n.language == .vietnamese ? "Chưa khớp" : "No match"))
                    if let exp = matchingProfile?.expirationDate {
                        reviewRow("Profile Expiry", Date.locSignFormattedRemaining(exp.timeIntervalSinceNow))
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await saveToLibrary(report) }
                    } label: {
                        Text(l10n.language == .vietnamese ? "Lưu vào Ứng dụng" : "Save to My Apps")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    .disabled(report.metadata == nil)

                    NavigationLink {
                        if signingMode == .appleID {
                            AppleAccountCenterView()
                        } else {
                            CertificateManagerView()
                        }
                    } label: {
                        Text(signingMode == .appleID ? "Apple ID" : "Certificates")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                }

                Text(
                    l10n.language == .vietnamese
                        ? "Lưu ý: Kiểm tra IPA, Apple ID & .p12 chạy thật 100%. Bước ký Mach-O & đẩy trực tiếp qua installation_proxy cần tích hợp thư viện gốc (idevice / minimuxer)."
                        : "Note: IPA inspection, Apple ID & .p12 validation are live. Final Mach-O signing & installation_proxy push require a native staticlib (idevice / minimuxer)."
                )
                .font(.caption2)
                .foregroundColor(LocSignTheme.textSecondary)
            }
        }
    }

    private var recentImportsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Recent Imports")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                ForEach(recentReports.prefix(5)) { item in
                    NavigationLink {
                        IPAInspectorView(report: item)
                    } label: {
                        HStack {
                            Text(item.metadata?.appName ?? item.fileName)
                                .font(.caption.weight(.medium))
                                .foregroundColor(LocSignTheme.textPrimary)
                            Spacer()
                            Text(item.analyzedAt.locSignShortDateTime)
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private var urlImportCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Validate HTTPS IPA URL")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                TextField("https://example.com/app.ipa", text: $remoteURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(10)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                    .cornerRadius(LocSignTheme.cornerRadiusSmall)
                Button("Validate URL") {
                    validateRemoteURL()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var signingStepsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Signing & Install Pipeline")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                stepRow("1. Preparing & Validating IPA", "Active", LocSignTheme.statusSuccess)
                stepRow("2. Validating Certificate", "Requires Auth", LocSignTheme.statusNeutral)
                stepRow("3. Validating Provisioning Profile", "Requires Auth", LocSignTheme.statusNeutral)
                stepRow("4. Resolving Entitlements", "Inspector Ready", LocSignTheme.statusSuccess)
                stepRow("5. Signing Frameworks", "Not Integrated", LocSignTheme.statusNeutral)
                stepRow("6. Signing Main Application", "Not Integrated", LocSignTheme.statusNeutral)
                stepRow("7. Verifying Signature", "Not Integrated", LocSignTheme.statusNeutral)
                stepRow("8. Device Installation", "Sandbox Limited", LocSignTheme.statusWarning)
            }
        }
    }

    private func reviewRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            Text(value).font(.caption.weight(.medium)).foregroundColor(LocSignTheme.textPrimary)
        }
    }

    private func stepRow(_ label: String, _ status: String, _ color: Color) -> some View {
        HStack {
            Text(label).font(.caption).foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            StatusBadge(title: status, color: color)
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        statusMessage = nil
        lastErrorMessage = nil
        switch result {
        case let .failure(error):
            lastErrorMessage = error.localizedDescription
        case let .success(urls):
            guard let url = urls.first else { return }
            isWorking = true
            Task {
                defer { isWorking = false }
                let taskID = await environment.taskManager.start(title: "Inspect \(url.lastPathComponent)", category: "IPA")
                do {
                    await environment.activityCenter.record(
                        ActivityRecord(taskType: .ipaImported, status: .info, summary: "Imported \(url.lastPathComponent)")
                    )
                    let report = try await environment.ipaProcessor.analyzeIPA(at: url)
                    latestReport = report
                    recentReports.insert(report, at: 0)
                    await environment.taskManager.finish(id: taskID, state: .completed)
                    statusMessage = "Inspection complete for '\(report.fileName)'."
                } catch {
                    lastErrorMessage = error.localizedDescription
                    await environment.taskManager.finish(id: taskID, state: .failed, errorDetail: error.localizedDescription)
                }
            }
        }
    }

    private func validateRemoteURL() {
        statusMessage = nil
        lastErrorMessage = nil
        do {
            let validated = try URLValidator.validateRemoteURL(remoteURLText, allowHTTP: false)
            statusMessage = "Valid HTTPS URL: \(validated.absoluteString)."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func saveToLibrary(_ report: IPAInspectionReport) async {
        guard let meta = report.metadata else { return }
        let app = ManagedApp(
            id: meta.bundleIdentifier,
            name: meta.appName,
            bundleIdentifier: meta.bundleIdentifier,
            version: meta.version,
            buildNumber: meta.buildNumber,
            signingStatus: .notInstalled,
            installationStatus: .notInstalled,
            certificateName: nil,
            teamIdentifier: nil,
            signedDate: nil,
            certificateExpirationDate: nil,
            provisioningExpirationDate: meta.provisioningExpirationDate,
            lastRefreshedDate: nil,
            fileSizeBytes: meta.fileSizeBytes,
            isSelfApp: meta.bundleIdentifier == AppSlotCalculator.locSignBundleID,
            diagnosticsNote: "Imported from '\(report.fileName)' via IPA Inspector. Not yet signed or verified on-device."
        )
        await environment.appRepository.saveApp(app)
        statusMessage = "Saved '\(app.name)' to My Apps (not signed/installed)."
    }
}
