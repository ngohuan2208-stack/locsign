import SwiftUI

/// Tab 4 — Settings (v0.2.0 Central Hub)
/// Links to Account Center, Anisette, Certificates, Refresh, Diagnostics,
/// Task Manager, Storage Manager, Activity Center, Device Info, and Release Info.
public struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var coordinator: AppCoordinator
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
                    Section("Account & Signing") {
                        NavigationLink {
                            AppleAccountCenterView()
                        } label: {
                            Label("Apple Account Center", systemImage: "person.crop.circle")
                        }
                        NavigationLink {
                            AnisetteCenterView()
                        } label: {
                            Label("Anisette Center", systemImage: "network.badge.shield.half.filled")
                        }
                        NavigationLink {
                            CertificateManagerView()
                        } label: {
                            Label("Certificates & Profiles", systemImage: "checkmark.seal")
                        }
                        NavigationLink {
                            PairingCenterView()
                        } label: {
                            Label("Pairing Center", systemImage: "link.badge.plus")
                        }
                        NavigationLink {
                            AirLocInstallerView()
                        } label: {
                            Label("AirLoc Installer", systemImage: "arrow.down.app")
                        }
                        Button(role: .destructive) {
                            Task {
                                try? await environment.accountService.signOut()
                                coordinator.returnToLogin()
                            }
                        } label: {
                            Label(coordinator.isOfflineMode ? "Return to Sign In Screen" : "Sign Out & Return to Login", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("Operations") {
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

                    Section("Device & Storage") {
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

                    Section("About") {
                        NavigationLink {
                            ReleaseInfoView()
                        } label: {
                            Label("Release Information", systemImage: "shippingbox")
                        }
                        LabeledContent("Version", value: "\(deviceInfo.appVersion) (\(deviceInfo.appBuild))")
                        LabeledContent("Mode", value: coordinator.isOfflineMode ? "Offline" : authState.displayTitle)
                        LabeledContent("Author", value: "Huân Ngô (wioos28)")
                        LabeledContent("Studio", value: "WStudio")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Settings")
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
