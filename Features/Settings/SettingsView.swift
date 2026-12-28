import SwiftUI

/// Tab 4 — Settings
/// Keeps primary navigation clean while linking to Certificate Manager,
/// Activity Center, Device Information, Release Information, and Diagnostic Logs.
public struct SettingsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var deviceInfo = DeviceInfoProvider.current()
    @State private var authState: AuthenticationState = .signedOut
    @State private var pairingStatus: PairingStatus = .unconfigured
    @State private var logs: [DiagnosticEntry] = []

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                List {
                    Section("Management") {
                        NavigationLink {
                            CertificateManagerView()
                        } label: {
                            Label("Certificates & Profiles", systemImage: "seal")
                        }
                        NavigationLink {
                            ActivityCenterView()
                        } label: {
                            Label("Activity Center", systemImage: "clock.arrow.circlepath")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("Account") {
                        LabeledContent("Apple ID Status", value: authState.displayTitle)
                        LabeledContent("Two-Factor Auth", value: "Phase 5")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("Device & Pairing") {
                        NavigationLink {
                            DeviceInfoView()
                        } label: {
                            Label("Device Information", systemImage: "iphone")
                        }
                        LabeledContent("Pairing Status", value: pairingStatus.isValid ? "Valid" : "Not Imported")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("Network") {
                        LabeledContent("Local Loopback VPN", value: "Not Verified")
                        Text("LocSign never reports an external loopback VPN as active from a stored preference alone.")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                        LabeledContent("Anisette Endpoints", value: "None configured")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("Developer & Diagnostics") {
                        NavigationLink("Diagnostic Logs (\(logs.count))") {
                            DiagnosticLogsView(logs: $logs)
                        }
                        NavigationLink {
                            ReleaseInfoView()
                        } label: {
                            Label("Release Information", systemImage: "shippingbox")
                        }
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                    Section("About") {
                        LabeledContent("Version", value: "\(deviceInfo.appVersion) (\(deviceInfo.appBuild))")
                        LabeledContent("Author", value: "Huân Ngô (wioos28)")
                        LabeledContent("Studio", value: "WStudio")
                        LabeledContent("License", value: "MIT")
                    }
                    .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Settings")
            .task {
                deviceInfo = DeviceInfoProvider.current()
                authState = await environment.accountService.currentAuthenticationState()
                pairingStatus = await environment.pairingService.currentPairingStatus()
                logs = await environment.logger.recentEntries(limit: 100)
            }
        }
    }
}

private struct DiagnosticLogsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Binding var logs: [DiagnosticEntry]

    var body: some View {
        ZStack {
            LocSignBackdrop()

            List {
                if logs.isEmpty {
                    Text("No diagnostic entries recorded yet.")
                        .foregroundColor(LocSignTheme.textSecondary)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(logs) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(entry.level.rawValue.uppercased())
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(color(for: entry.level))
                                Text(entry.category)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                Text(entry.timestamp.locSignShortDateTime)
                                    .font(.caption2)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                            Text(entry.message)
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                        .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Diagnostic Logs")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    Task {
                        await environment.logger.clear()
                        logs = []
                    }
                }
            }
        }
    }

    private func color(for level: DiagnosticLevel) -> Color {
        switch level {
        case .debug: return LocSignTheme.statusNeutral
        case .info: return LocSignTheme.accentSecondary
        case .warning: return LocSignTheme.statusWarning
        case .error: return LocSignTheme.statusError
        }
    }
}
