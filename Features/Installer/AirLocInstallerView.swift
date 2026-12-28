import SwiftUI
import UIKit

/// AirLoc Companion Installer Wizard:
/// 1. Verify Apple ID session (real C SRP-6a + Anisette v3).
/// 2. Pair device (iOS 27+: 6-digit Developer Pairing Code flow; below iOS 27: computer `.mobiledevicepairing` file).
/// 3. Check Apple ID App Slots / usage (local estimate including LocSign self-slot).
/// 4. Start Install pipeline running real service checks step-by-step (never fakes installation success).
public struct AirLocInstallerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var l10n: LocalizationManager

    @StateObject private var pairingHost = RemotePairingHostService()
    @State private var authState: AuthenticationState = .signedOut
    @State private var pairingStatus: PairingStatus = .unconfigured
    @State private var vpnStatus: LocalVPNStatus?
    @State private var managedApps: [ManagedApp] = []
    @State private var hasCustomCert = false
    @State private var developerPairCode = ""
    @State private var pairFeedback: String?

    @State private var isInstalling = false
    @State private var installSteps: [InstallStepState] = InstallStepState.initial
    @State private var installNotice: String?
    @State private var installError: String?

    public struct InstallStepState: Identifiable, Equatable {
        public let id: Int
        public let title: String
        public var status: StepStatus

        public enum StepStatus: Equatable {
            case pending
            case running
            case passed
            case blocked(String)
        }

        public static let initial: [InstallStepState] = [
            .init(id: 1, title: "Verify Apple ID Session", status: .pending),
            .init(id: 2, title: "Verify LocalVPN Loopback", status: .pending),
            .init(id: 3, title: "Verify Device Pairing", status: .pending),
            .init(id: 4, title: "Check Available App Slots", status: .pending),
            .init(id: 5, title: "Sign App with Certificate", status: .pending),
            .init(id: 6, title: "Install to Device", status: .pending)
        ]
    }

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    LocSignAnimatedHero(
                        image: LocSignAssets.Heroes.reinstallBootstrap,
                        size: 98,
                        cornerRadius: 24,
                        glowColor: LocSignTheme.accentSecondary
                    )

                    VStack(spacing: 4) {
                        Text(l10n.t("airloc.title"))
                            .font(LocSignTypography.title)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text(l10n.t("airloc.subtitle"))
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    step1AppleIDCard
                    step2PairingCard
                    step3SlotCheckCard
                    step4InstallPipelineCard
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle(l10n.t("airloc.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await reloadStatus()
        }
    }

    private var isSignedIn: Bool {
        if case .signedIn = authState { return true }
        return false
    }

    private var step1AppleIDCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    LocSignPulseDot(isActive: isSignedIn, size: 8)
                    Text(l10n.t("airloc.step1"))
                        .font(LocSignTypography.sectionHeader)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    StatusBadge(
                        title: isSignedIn ? "Signed In" : "Required",
                        color: isSignedIn ? LocSignTheme.statusSuccess : LocSignTheme.statusError
                    )
                }
                if case let .signedIn(email) = authState {
                    Text(email)
                        .font(.caption)
                        .foregroundColor(LocSignTheme.accentSecondary)
                } else {
                    Text(l10n.language == .vietnamese
                        ? "Đăng nhập Apple ID để kiểm tra chứng chỉ và slot ứng dụng."
                        : "Sign in with your Apple ID first so LocSign can check certificates and slots.")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                    NavigationLink {
                        AppleAccountCenterView()
                    } label: {
                        Text(l10n.t("settings.account_center"))
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                }
            }
        }
    }

    private var step2PairingCard: some View {
        let osMode = PairingService.currentOSPairingMode()
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    LocSignPulseDot(isActive: pairingStatus.isValid, size: 8)
                    Text(l10n.t("airloc.step2"))
                        .font(LocSignTypography.sectionHeader)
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

                if osMode.isAutoPairingEligible {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(l10n.language == .vietnamese
                            ? "Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển → chọn LocSign Host."
                            : "Settings → Privacy & Security → Developer Mode → select LocSign Host.")
                            .font(.caption2)
                            .foregroundColor(LocSignTheme.textPrimary)

                        HStack(alignment: .top, spacing: 8) {
                            LocSignPulseDot(isActive: pairingHost.state.isAdvertising, size: 7)
                            Text(pairingHost.state.localizedDetail(language: l10n.language))
                                .font(.caption2)
                                .foregroundColor(pairingHost.state.isAdvertising ? LocSignTheme.accentSecondary : LocSignTheme.statusWarning)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)

                        HStack(spacing: 8) {
                            Button {
                                if pairingHost.state.isAdvertising {
                                    pairingHost.stopAdvertising()
                                } else {
                                    pairingHost.startAdvertising(serviceName: "LocSign Host")
                                }
                            } label: {
                                Label(pairingHost.state.isAdvertising ? "Stop Host" : "Start Host", systemImage: pairingHost.state.isAdvertising ? "stop.circle.fill" : "antenna.radiowaves.left.and.right")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(pairingHost.state.isAdvertising ? LocSignTheme.statusError : LocSignTheme.accent)

                            Button {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("Settings", systemImage: "gearshape.fill")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                            .tint(LocSignTheme.accentSecondary)
                        }
                    }
                } else {
                    NavigationLink {
                        PairingCenterView()
                    } label: {
                        Text("Import .mobiledevicepairing from Computer")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                }
            }
        }
    }

    private var step3SlotCheckCard: some View {
        let summary = AppSlotCalculator.calculate(
            account: nil,
            apps: managedApps,
            trackedAppIDCount: managedApps.count,
            includeLocSignSelfSlot: true
        )
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    LocSignSlotHeroView(
                        usedSlots: summary.usedAppSlots,
                        isUnlimited: hasCustomCert,
                        size: 76
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text("3. Apple ID App Slots")
                            .font(LocSignTypography.sectionHeader)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text(hasCustomCert ? "Unlimited (Custom / Paid Cert)" : (summary.availableAppSlots.map { "\($0) slot(s) remaining (local estimate)" } ?? "Unlimited"))
                            .font(.caption)
                            .foregroundColor(hasCustomCert ? LocSignTheme.statusSuccess : LocSignTheme.accentSecondary)
                        Text("Includes LocSign self-slot. Live Apple Developer Portal query is not yet integrated.")
                            .font(.caption2)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Spacer()
                }
                if !hasCustomCert, let maxIDs = summary.policy.maxAppIDsPerWindow {
                    UsageProgressBar(used: summary.trackedAppIDsUsed, limit: maxIDs, label: "App IDs tracked (7-day window)")
                }
            }
        }
    }

    private var step4InstallPipelineCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("4. Install LocSign")
                        .font(LocSignTypography.sectionHeader)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    if isInstalling {
                        LocSignSpinnerRing(size: 18, lineWidth: 2.2)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(installSteps) { step in
                        HStack(spacing: 8) {
                            stepIcon(step.status)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(step.id). \(step.title)")
                                    .font(.caption.weight(.medium))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                if case let .blocked(reason) = step.status {
                                    Text(reason)
                                        .font(.caption2)
                                        .foregroundColor(LocSignTheme.statusWarning)
                                }
                            }
                            Spacer()
                        }
                    }
                }

                if let installNotice {
                    Text(installNotice)
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.accentSecondary)
                }
                if let installError {
                    Text(installError)
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.statusError)
                }

                Button {
                    Task { await runInstallPipeline() }
                } label: {
                    HStack(spacing: 8) {
                        if isInstalling {
                            LocSignSpinnerRing(size: 18, lineWidth: 2.2, color: .white)
                        } else {
                            Image(systemName: "arrow.down.app.fill")
                        }
                        Text(isInstalling ? "Running Checks..." : "Start Installing LocSign")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(LocSignTheme.accent)
                .disabled(isInstalling)
            }
        }
    }

    @ViewBuilder
    private func stepIcon(_ status: InstallStepState.StepStatus) -> some View {
        switch status {
        case .pending:
            Circle().fill(LocSignTheme.statusNeutral.opacity(0.6)).frame(width: 10, height: 10)
        case .running:
            LocSignSpinnerRing(size: 12, lineWidth: 2)
        case .passed:
            Image(systemName: "checkmark.circle.fill").font(.caption).foregroundColor(LocSignTheme.statusSuccess)
        case .blocked:
            Image(systemName: "xmark.circle.fill").font(.caption).foregroundColor(LocSignTheme.statusError)
        }
    }

    private func reloadStatus() async {
        authState = await environment.accountService.currentAuthenticationState()
        pairingStatus = await environment.pairingService.currentPairingStatus()
        vpnStatus = environment.vpnMonitor.currentStatus()
        managedApps = await environment.appRepository.loadApps()
        if let prov = environment.provisioningService as? ProvisioningService {
            hasCustomCert = await prov.hasCustomNonFreeCertificate()
        } else {
            hasCustomCert = false
        }
    }

    private func submitDeveloperPairCode() {
        developerPairCode = ""
        pairFeedback = "iOS 27 on-device pairing requires privileged system pairing transport not yet permitted inside the standard app sandbox. No fake pairing record was created."
    }

    private func runInstallPipeline() async {
        isInstalling = true
        installNotice = nil
        installError = nil
        installSteps = InstallStepState.initial
        defer { isInstalling = false }

        // Step 1: Apple ID
        installSteps[0].status = .running
        authState = await environment.accountService.currentAuthenticationState()
        guard isSignedIn else {
            installSteps[0].status = .blocked("Apple ID is not signed in.")
            installError = "Sign in with Apple ID before installing."
            return
        }
        installSteps[0].status = .passed

        // Step 2: LocalVPN
        installSteps[1].status = .running
        let vpn = environment.vpnMonitor.currentStatus()
        vpnStatus = vpn
        guard vpn.isConnected else {
            installSteps[1].status = .blocked("Turn on LocalVPN (utun tunnel).")
            installError = "LocalVPN is not active."
            return
        }
        installSteps[1].status = .passed

        // Step 3: Pairing
        installSteps[2].status = .running
        pairingStatus = await environment.pairingService.currentPairingStatus()
        guard pairingStatus.isValid else {
            let osMode = PairingService.currentOSPairingMode()
            installSteps[2].status = .blocked(osMode.isAutoPairingEligible ? "Complete iOS 27 pairing first." : "Import computer .mobiledevicepairing file.")
            installError = "Valid pairing record is missing."
            return
        }
        installSteps[2].status = .passed

        // Step 4: App Slots
        installSteps[3].status = .running
        managedApps = await environment.appRepository.loadApps()
        let slots = AppSlotCalculator.calculate(account: nil, apps: managedApps, includeLocSignSelfSlot: true)
        if let avail = slots.availableAppSlots, avail <= 0 {
            installSteps[3].status = .blocked("No free app slots remaining (local track).")
            installError = "Free account reached active slot limit."
            return
        }
        installSteps[3].status = .passed

        // Step 5: Signing (honest check — not yet integrated)
        installSteps[4].status = .running
        installSteps[4].status = .blocked(LocSignError.notImplemented(feature: "Apple ID certificate signing", plannedPhase: "Phase 5").localizedDescription)
        installSteps[5].status = .blocked("Requires installation_proxy transport (sandbox restricted).")
        installNotice = "All available prerequisites passed. Real on-device certificate signing & installation_proxy transport are not yet integrated; LocSign never fakes installation."
    }
}
