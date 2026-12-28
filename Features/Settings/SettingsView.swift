import SwiftUI

/// Tab 4 — Settings (v0.2.0 Central Hub)
/// Links to Account Center, Anisette, Certificates, Refresh, Diagnostics,
/// Task Manager, Storage Manager, Activity Center, Device Info, and Release Info.
public struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var l10n: LocalizationManager
    @State private var deviceInfo = DeviceInfoProvider.current()
    @State private var authState: AuthenticationState = .signedOut
    @State private var pairingStatus: PairingStatus = .unconfigured
    @State private var logCount = 0

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                List {
                    Section(l10n.t("settings.section_prefs")) {
                        Picker(selection: $l10n.language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text(lang.displayName).tag(lang)
                            }
                        } label: {
                            Label(l10n.t("common.language"), systemImage: "globe")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section(l10n.t("settings.section_account")) {
                        NavigationLink {
                            AppleAccountCenterView()
                        } label: {
                            Label(l10n.t("settings.account_center"), systemImage: "person.crop.circle")
                        }
                        NavigationLink {
                            AnisetteCenterView()
                        } label: {
                            Label(l10n.t("settings.anisette_center"), systemImage: "network.badge.shield.half.filled")
                        }
                        NavigationLink {
                            CertificateManagerView()
                        } label: {
                            Label(l10n.t("settings.certificates"), systemImage: "checkmark.seal")
                        }
                        NavigationLink {
                            PairingCenterView()
                        } label: {
                            Label(l10n.t("settings.pairing_center"), systemImage: "link.badge.plus")
                        }
                        NavigationLink {
                            AirLocInstallerView()
                        } label: {
                            Label(l10n.t("settings.airloc_installer"), systemImage: "arrow.down.app")
                        }
                        Button(role: .destructive) {
                            Task {
                                try? await environment.accountService.signOut()
                                coordinator.returnToLogin()
                            }
                        } label: {
                            Label(coordinator.isOfflineMode ? l10n.t("settings.return_login") : l10n.t("settings.sign_out"), systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section(l10n.t("settings.section_ops")) {
                        NavigationLink {
                            RefreshCenterView()
                        } label: {
                            Label("Refresh Center", systemImage: "arrow.clockwise")
                        }
                        NavigationLink {
                            ActivityCenterView()
                        } label: {
                            Label("Activity Center", systemImage: "clock.arrow.circlepath")
                        }
                        NavigationLink {
                            TaskManagerView()
                        } label: {
                            Label("Task Manager", systemImage: "list.bullet.clipboard")
                        }
                        NavigationLink {
                            SigningDiagnosticsView()
                        } label: {
                            Label("Diagnostics (\(logCount))", systemImage: "stethoscope")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section(l10n.t("settings.section_device")) {
                        NavigationLink {
                            DeviceInfoView()
                        } label: {
                            Label("Device Information", systemImage: "iphone")
                        }
                        NavigationLink {
                            StorageManagerView()
                        } label: {
                            Label("Storage Manager", systemImage: "internaldrive")
                        }
                        LabeledContent("Pairing Status", value: pairingStatus.isValid ? "Valid" : "Not Imported")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section(l10n.t("settings.section_about")) {
                        NavigationLink {
                            ReleaseInfoView()
                        } label: {
                            Label("Release Information", systemImage: "shippingbox")
                        }
                        LabeledContent("Version", value: "\(deviceInfo.appVersion) (\(deviceInfo.appBuild))")
                        LabeledContent("Native Core", value: NativeCapabilitiesReport.current().hasIDeviceXCFramework ? "idevice v0.1.68 (MIT)" : "Swift/C only")
                        LabeledContent("Mode", value: coordinator.isOfflineMode ? "Offline" : authState.displayTitle)
                        LabeledContent("Author", value: "Huân Ngô (wioos28)")
                        LabeledContent("Studio", value: "WStudio")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle(l10n.t("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .task {
                deviceInfo = DeviceInfoProvider.current()
                authState = await environment.accountService.currentAuthenticationState()
                pairingStatus = await environment.pairingService.currentPairingStatus()
                logCount = await environment.logger.recentEntries(limit: 100).count
            }
        }
    }
}
