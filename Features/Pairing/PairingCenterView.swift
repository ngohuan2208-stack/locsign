import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// Device Pairing Center ("Ghép nối"):
/// - iOS 27+: Hides computer file import by default, shows **Start Pairing** with step-by-step
///   Settings instructions, **Open iOS Settings**, and 6-digit pairing code input.
/// - Below iOS 27: Prompts to import a `.mobiledevicepairing` file generated from a computer.
/// Never creates fake pairing records or logs private keys.
public struct PairingCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var pairingHost = RemotePairingHostService()
    @State private var status: PairingStatus = .unconfigured
    @State private var summary: PairingRecordSummary?
    @State private var isShowingImporter = false
    @State private var showDeleteConfirm = false
    @State private var showStartPairingGuide = false
    @State private var showAdvancedFileImport = false
    @State private var pairCode = ""
    @State private var feedbackMessage: String?
    @State private var isError = false

    public init() {}

    public var body: some View {
        let osMode = PairingService.currentOSPairingMode()
        return ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    LocSignAnimatedHero(
                        image: LocSignAssets.Heroes.localVPN,
                        size: 96,
                        cornerRadius: 24,
                        glowColor: status.isValid ? LocSignTheme.statusSuccess : LocSignTheme.accentSecondary
                    )

                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                LocSignPulseDot(isActive: status.isValid, size: 9)
                                Text(status.isValid ? l10n.t("pairing.valid") : l10n.t("pairing.not_paired"))
                                    .font(.headline)
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                StatusBadge(
                                    title: status.isValid ? "READY" : "MISSING",
                                    color: status.isValid ? LocSignTheme.statusSuccess : LocSignTheme.statusError
                                )
                            }
                            Text(
                                status.isImported
                                    ? status.detail
                                    : (l10n.language == .vietnamese
                                        ? "Chưa có file ghép nối. Chọn Bắt đầu ghép nối (iOS 27+) hoặc import file từ máy tính."
                                        : "No pairing record yet. Tap Start Pairing (iOS 27+) or import a computer pairing file.")
                            )
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                LocSignPulseDot(isActive: osMode.isAutoPairingEligible, size: 8)
                                Text(osMode.isAutoPairingEligible ? l10n.t("pairing.ios27_title") : l10n.t("pairing.legacy_title"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                StatusBadge(
                                    title: osMode.badgeTitle,
                                    color: osMode.isAutoPairingEligible ? LocSignTheme.statusSuccess : LocSignTheme.statusWarning
                                )
                            }
                            Text(osMode.isAutoPairingEligible ? l10n.t("pairing.ios27_desc") : l10n.t("pairing.legacy_desc"))
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    if osMode.isAutoPairingEligible {
                        // iOS 27+: Start/Stop real Bonjour _remotepairing._tcp host + guided Settings instructions
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                                if pairingHost.state.isAdvertising {
                                    pairingHost.stopAdvertising()
                                } else {
                                    showStartPairingGuide = true
                                    pairingHost.startAdvertising(serviceName: "LocSign Host", language: l10n.language)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: pairingHost.state.isAdvertising ? "stop.circle.fill" : "link.circle.fill")
                                Text(pairingHost.state.isAdvertising ? "Stop RemotePairing Host" : l10n.t("pairing.start_button"))
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(pairingHost.state.isAdvertising ? LocSignTheme.statusError : LocSignTheme.accent)

                        if showStartPairingGuide || pairingHost.state != .stopped {
                            GlassCard {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text(l10n.t("pairing.guide_title"))
                                            .font(LocSignTypography.sectionHeader)
                                            .foregroundColor(LocSignTheme.textPrimary)
                                        Spacer()
                                        StatusBadge(
                                            title: pairingHost.state.statusBadge,
                                            color: pairingHost.state.isAdvertising ? LocSignTheme.statusSuccess : LocSignTheme.statusWarning
                                        )
                                    }
                                    Text(l10n.t("pairing.guide_step1")).font(.caption).foregroundColor(LocSignTheme.textSecondary)
                                    Text(l10n.t("pairing.guide_step2")).font(.caption).foregroundColor(LocSignTheme.textSecondary)
                                    Text(l10n.t("pairing.guide_step3")).font(.caption).foregroundColor(LocSignTheme.textSecondary)
                                    Text(l10n.t("pairing.guide_step4")).font(.caption).foregroundColor(LocSignTheme.textSecondary)

                                    Button {
                                        if let url = URL(string: UIApplication.openSettingsURLString) {
                                            UIApplication.shared.open(url)
                                        }
                                    } label: {
                                        Label(l10n.t("pairing.open_settings"), systemImage: "gearshape.fill")
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(LocSignTheme.accentSecondary)

                                    if let pin = pairingHost.state.currentPIN {
                                        VStack(spacing: 8) {
                                            Text(l10n.language == .vietnamese ? "MÃ GHÉP NỐI 6 SỐ THẬT" : "REAL 6-DIGIT PAIRING PIN")
                                                .font(.caption2.weight(.bold))
                                                .foregroundColor(LocSignTheme.accentSecondary)
                                            Text(pin)
                                                .font(.system(size: 36, weight: .bold, design: .monospaced))
                                                .tracking(6)
                                                .foregroundColor(LocSignTheme.textPrimary)
                                            Button {
                                                UIPasteboard.general.string = pin
                                                feedbackMessage = l10n.language == .vietnamese ? "Đã copy mã ghép nối \(pin)." : "Copied pairing PIN."
                                                isError = false
                                            } label: {
                                                Label(l10n.language == .vietnamese ? "Copy mã" : "Copy PIN", systemImage: "doc.on.doc")
                                                    .font(.caption.weight(.semibold))
                                            }
                                            .buttonStyle(.bordered)
                                            .tint(LocSignTheme.accentSecondary)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(14)
                                        .background(LocSignTheme.accent.opacity(0.18))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusSmall)
                                                .stroke(LocSignTheme.accentSecondary.opacity(0.65), lineWidth: 1.2)
                                        )
                                        .cornerRadius(LocSignTheme.cornerRadiusSmall)
                                        .locSignShimmer(active: true, intensity: 0.18)
                                    }

                                    HStack(alignment: .top, spacing: 8) {
                                        LocSignPulseDot(isActive: pairingHost.state.isAdvertising || pairingHost.state.statusBadge == "PAIRED", size: 7)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pairingHost.state.localizedDetail(language: l10n.language))
                                                .font(.caption2)
                                                .foregroundColor(pairingHost.state.statusBadge == "PAIRED" ? LocSignTheme.statusSuccess : (pairingHost.state.isAdvertising ? LocSignTheme.accentSecondary : LocSignTheme.statusWarning))
                                        }
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                                    .cornerRadius(LocSignTheme.cornerRadiusSmall)
                                }
                            }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }

                        // Hidden by default on iOS 27+, available only under Advanced disclosure
                        DisclosureGroup(isExpanded: $showAdvancedFileImport) {
                            Button {
                                isShowingImporter = true
                            } label: {
                                Label(status.isImported ? l10n.t("pairing.replace_button") : l10n.t("pairing.import_button"), systemImage: "doc.badge.plus")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                            .padding(.top, 6)
                        } label: {
                            Text(l10n.t("pairing.have_file_toggle"))
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                        .padding(.horizontal, 4)
                    } else {
                        // Below iOS 27: Require computer-generated pairing file import
                        Button {
                            isShowingImporter = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.badge.plus")
                                Text(status.isImported ? l10n.t("pairing.replace_button") : l10n.t("pairing.import_button"))
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocSignTheme.accent)
                    }

                    if let s = summary {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Redacted Pairing Summary")
                                    .font(LocSignTypography.sectionHeader)
                                    .foregroundColor(LocSignTheme.textPrimary)

                                checkRow("Host ID", ok: s.maskedHostID != nil, value: s.maskedHostID ?? "Missing")
                                if let udid = s.maskedUDID {
                                    checkRow("Device UDID", ok: true, value: udid)
                                }
                                checkRow("System BUID", ok: s.hasSystemBUID, value: s.hasSystemBUID ? "Present" : "Missing")
                                checkRow("Device Certificate", ok: s.hasDeviceCertificate, value: s.hasDeviceCertificate ? "Present" : "Missing")
                                checkRow("Host Certificate", ok: s.hasHostCertificate, value: s.hasHostCertificate ? "Present" : "Missing")
                                checkRow("Root Certificate", ok: s.hasRootCertificate, value: s.hasRootCertificate ? "Present" : "Missing")
                                HStack {
                                    Text("Imported").font(.caption).foregroundColor(LocSignTheme.textSecondary)
                                    Spacer()
                                    Text(s.importedAt.locSignShortDateTime).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }
                    }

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

                    if status.isImported {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label(l10n.t("pairing.remove_button"), systemImage: "trash")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle(l10n.t("pairing.title"))
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $isShowingImporter,
            allowedContentTypes: [
                UTType(filenameExtension: "mobiledevicepairing") ?? .propertyList,
                .propertyList,
                .xml,
                .data
            ],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .confirmationDialog("Remove pairing record from Keychain?", isPresented: $showDeleteConfirm) {
            Button("Remove", role: .destructive) {
                Task { await removePairing() }
            }
        }
        .task {
            await reload()
        }
    }

    private func checkRow(_ label: String, ok: Bool, value: String) -> some View {
        HStack {
            LocSignPulseDot(isActive: ok, size: 6)
            Text(label).font(.caption).foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            Text(value).font(LocSignTypography.monospace).foregroundColor(ok ? LocSignTheme.textPrimary : LocSignTheme.statusError)
        }
    }

    private func reload() async {
        status = await environment.pairingService.currentPairingStatus()
        if let service = environment.pairingService as? PairingService {
            summary = await service.currentSummary()
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        feedbackMessage = nil
        isError = false
        switch result {
        case let .failure(error):
            isError = true
            feedbackMessage = error.localizedDescription
        case let .success(urls):
            guard let url = urls.first else { return }
            Task {
                do {
                    status = try await environment.pairingService.importPairingFile(from: url)
                    await reload()
                    feedbackMessage = "Pairing file validated and stored securely in Keychain."
                } catch {
                    isError = true
                    feedbackMessage = error.localizedDescription
                }
            }
        }
    }

    private func removePairing() async {
        guard let service = environment.pairingService as? PairingService else { return }
        do {
            try await service.clearPairing()
            summary = nil
            await reload()
            isError = false
            feedbackMessage = "Pairing record removed from Keychain."
        } catch {
            isError = true
            feedbackMessage = error.localizedDescription
        }
    }
}
