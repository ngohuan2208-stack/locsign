import SwiftUI
import UniformTypeIdentifiers

/// Device Pairing Center ("Ghép nối") — import, validate, inspect (redacted), and remove `.mobiledevicepairing` files.
/// Raw pairing records and private keys are stored strictly in the iOS Keychain and never logged or displayed.
public struct PairingCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment

    @State private var status: PairingStatus = .unconfigured
    @State private var summary: PairingRecordSummary?
    @State private var isShowingImporter = false
    @State private var showDeleteConfirm = false
    @State private var feedbackMessage: String?
    @State private var isError = false

    public init() {}

    public var body: some View {
        ZStack {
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
                                Text(status.isValid ? "Pairing Record Valid" : "Not Paired")
                                    .font(.headline)
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                StatusBadge(
                                    title: status.isValid ? "READY" : "MISSING",
                                    color: status.isValid ? LocSignTheme.statusSuccess : LocSignTheme.statusError
                                )
                            }
                            Text(status.detail)
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    GlassCard {
                        let osMode = PairingService.currentOSPairingMode()
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                LocSignPulseDot(isActive: osMode.isAutoPairingEligible, size: 8)
                                Text(osMode.isAutoPairingEligible ? "On-Device Pairing Eligible" : "Computer Pairing File Required")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                StatusBadge(
                                    title: osMode.badgeTitle,
                                    color: osMode.isAutoPairingEligible ? LocSignTheme.statusSuccess : LocSignTheme.statusWarning
                                )
                            }
                            Text(osMode.explanation)
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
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

                    Button {
                        isShowingImporter = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.badge.plus")
                            Text(status.isImported ? "Replace Pairing File" : "Import Pairing File")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)

                    if status.isImported {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Remove Pairing Record", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.bordered)
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Security & Sandbox Note", systemImage: "lock.shield.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(LocSignTheme.accentSecondary)
                            Text("Your `.mobiledevicepairing` file is stored only inside the encrypted iOS Keychain. Private keys are never displayed or logged. Active LocalVPN loopback + pairing record are required for sideloading tools, though direct `lockdownd` access remains restricted on stock iOS without a verified tunnel transport.")
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Pairing Center")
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
            Text(label)
                .font(.caption)
                .foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            Text(value)
                .font(LocSignTypography.monospace)
                .foregroundColor(ok ? LocSignTheme.textPrimary : LocSignTheme.statusError)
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
