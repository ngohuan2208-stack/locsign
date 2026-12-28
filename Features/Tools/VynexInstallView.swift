import SwiftUI

/// Integrates the real `ngohuan2208-stack/VYNEX` GitHub repository:
/// Fetches the latest release via GitHub API, downloads the HTTPS `.ipa` asset,
/// inspects it with `IPAProcessor`, and saves it to My Apps honestly.
public struct VynexInstallView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager

    private let service = VynexIntegrationService()

    @State private var release: VynexReleaseInfo?
    @State private var selectedAsset: VynexReleaseAsset?
    @State private var isLoading = false
    @State private var isDownloading = false
    @State private var downloadedURL: URL?
    @State private var inspectionReport: IPAInspectionReport?
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    heroCard

                    if let release {
                        releaseCard(release)
                    } else if isLoading {
                        GlassCard {
                            HStack(spacing: 12) {
                                LocSignSpinnerRing(size: 22, lineWidth: 2.5)
                                Text(l10n.language == .vietnamese ? "Đang tải phiên bản mới nhất từ GitHub..." : "Fetching latest VYNEX release from GitHub...")
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if let report = inspectionReport {
                        NavigationLink {
                            IPAInspectorView(report: report)
                        } label: {
                            GlassCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(report.metadata?.appName ?? report.fileName)
                                            .font(.headline)
                                            .foregroundColor(LocSignTheme.textPrimary)
                                        if let meta = report.metadata {
                                            Text("\(meta.bundleIdentifier) • v\(meta.version)")
                                                .font(.caption2)
                                                .foregroundColor(LocSignTheme.textSecondary)
                                        }
                                        Text(l10n.language == .vietnamese ? "Nhấn để xem báo cáo kiểm tra IPA" : "Tap to open IPA inspection report")
                                            .font(.caption2)
                                            .foregroundColor(LocSignTheme.accentSecondary)
                                    }
                                    Spacer()
                                    StatusBadge(
                                        title: report.hasBlockingIssues ? "ISSUES" : "VERIFIED",
                                        color: report.hasBlockingIssues ? LocSignTheme.statusError : LocSignTheme.statusSuccess
                                    )
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    if let statusMessage {
                        GlassCard(padding: 12) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(LocSignTheme.statusSuccess)
                                Text(statusMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                            }
                        }
                    }

                    if let errorMessage {
                        GlassCard(padding: 12) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(LocSignTheme.statusError)
                                Text(errorMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                            }
                        }
                    }

                    GlassCard(padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(l10n.language == .vietnamese ? "Lưu ý trung thực" : "Honest Capability Note")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(LocSignTheme.statusWarning)
                            Text(
                                l10n.language == .vietnamese
                                    ? "LocSign tải trực tiếp file IPA thật từ GitHub Release mới nhất của VYNEX qua HTTPS, tự kiểm tra an toàn (ZIP Slip / Info.plist) và lưu vào My Apps. Việc ký & cài đặt trực tiếp trên iOS không jailbreak vẫn yêu cầu signer + installation_proxy."
                                    : "LocSign downloads the real HTTPS IPA directly from VYNEX's latest GitHub Release, inspects it for ZIP Slip & Info.plist integrity, and adds it to My Apps. Direct on-device installation still requires signing + installation_proxy transport."
                            )
                            .font(.caption2)
                            .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("VYNEX")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await loadLatestRelease() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isLoading || isDownloading)
            }
        }
        .task {
            if release == nil {
                await loadLatestRelease()
            }
        }
    }

    private var heroCard: some View {
        GlassCard {
            HStack(spacing: 14) {
                LocSignAssets.Heroes.sourceCatalog
                    .resizable()
                    .scaledToFill()
                    .frame(width: 68, height: 68)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("VYNEX")
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        if let release {
                            StatusBadge(title: release.tagName, color: LocSignTheme.accentSecondary)
                        }
                    }
                    Text("github.com/ngohuan2208-stack/VYNEX")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                        .lineLimit(1)
                    Text(l10n.language == .vietnamese ? "Tự động lấy bản phát hành mới nhất" : "Live latest GitHub Release integration")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.accentSecondary)
                }
                Spacer()
            }
        }
        .locSignShimmer(active: isLoading || isDownloading, intensity: 0.2)
    }

    private func releaseCard(_ info: VynexReleaseInfo) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(info.name.isEmpty ? info.tagName : info.name)
                        .font(LocSignTypography.sectionHeader)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    StatusBadge(title: "LATEST", color: LocSignTheme.statusSuccess)
                }

                if let pub = info.publishedAt {
                    Text("Published: \(pub.prefix(10))")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                }

                if info.ipaAssets.isEmpty {
                    Text("No .ipa assets found in the latest release.")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.statusWarning)
                } else {
                    ForEach(info.ipaAssets) { asset in
                        Button {
                            selectedAsset = asset
                        } label: {
                            HStack {
                                Image(systemName: selectedAsset?.id == asset.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selectedAsset?.id == asset.id ? LocSignTheme.accentSecondary : LocSignTheme.textSecondary)
                                Text(asset.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(asset.formattedSize)
                                    .font(.caption2)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                            .padding(10)
                            .background(LocSignTheme.backgroundPrimary.opacity(0.6))
                            .cornerRadius(LocSignTheme.cornerRadiusSmall)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Task { await downloadAndInspect() }
                    } label: {
                        HStack(spacing: 8) {
                            if isDownloading {
                                LocSignSpinnerRing(size: 16, lineWidth: 2, color: .white)
                            } else {
                                Image(systemName: "arrow.down.circle.fill")
                            }
                            Text(
                                isDownloading
                                    ? (l10n.language == .vietnamese ? "Đang tải & kiểm tra IPA..." : "Downloading & Inspecting...")
                                    : (l10n.language == .vietnamese ? "Tải & Chuẩn bị VYNEX" : "Download & Stage VYNEX")
                            )
                            .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    .disabled(isDownloading || selectedAsset == nil)
                }
            }
        }
    }

    private func loadLatestRelease() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let info = try await service.fetchLatestRelease()
            release = info
            selectedAsset = info.ipaAssets.first(where: { $0.name.lowercased().contains("unsigned") }) ?? info.ipaAssets.first
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func downloadAndInspect() async {
        guard let asset = selectedAsset else { return }
        isDownloading = true
        errorMessage = nil
        statusMessage = nil
        defer { isDownloading = false }

        let taskID = await environment.taskManager.start(title: "Download \(asset.name)", category: "VYNEX")
        do {
            let localURL = try await service.downloadIPA(asset: asset)
            downloadedURL = localURL
            let report = try await environment.ipaProcessor.analyzeIPA(at: localURL)
            inspectionReport = report

            if let meta = report.metadata {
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
                    fileSizeBytes: asset.size,
                    isSelfApp: false,
                    diagnosticsNote: "Downloaded from ngohuan2208-stack/VYNEX \(release?.tagName ?? "") (\(asset.name)). Inspected and staged; requires signing & installation_proxy to install."
                )
                await environment.appRepository.saveApp(app)
            }

            await environment.activityCenter.record(
                ActivityRecord(taskType: .ipaImported, status: .succeeded, summary: "Downloaded VYNEX \(release?.tagName ?? "") (\(asset.name))")
            )
            await environment.taskManager.finish(id: taskID, state: .completed)
            statusMessage = l10n.language == .vietnamese
                ? "Đã tải & kiểm tra xong \(asset.name). Đã lưu vào My Apps (chưa ký/cài đặt)."
                : "Downloaded & inspected \(asset.name). Saved to My Apps (not yet signed/installed)."
        } catch {
            errorMessage = error.localizedDescription
            await environment.taskManager.finish(id: taskID, state: .failed, errorDetail: error.localizedDescription)
        }
    }
}
