import SwiftUI

/// Detailed verified Device Information and Sandbox Capability view.
public struct DeviceInfoView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var info = DeviceInfoProvider.current()
    @State private var pairingStatus: PairingStatus = .unconfigured
    @State private var installerDetail = "Checking..."

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            List {
                Section("Hardware & Runtime") {
                    LabeledContent("Model Identifier", value: info.modelIdentifier)
                    LabeledContent("System", value: "\(info.systemName) \(info.systemVersion)")
                    LabeledContent("Architecture", value: info.architecture)
                    LabeledContent("Available Storage", value: info.formattedAvailableStorage)
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                Section("Application") {
                    LabeledContent("Bundle ID", value: info.bundleIdentifier)
                    LabeledContent("Version", value: "\(info.appVersion) (\(info.appBuild))")
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                Section("Installation Capability") {
                    LabeledContent("Pairing Status", value: pairingStatus.isValid ? "Valid" : "Not Imported")
                    Text(installerDetail)
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Device Information")
        .task {
            info = DeviceInfoProvider.current()
            pairingStatus = await environment.pairingService.currentPairingStatus()
            let availability = await environment.deviceInstaller.checkServiceAvailability()
            switch availability {
            case .success:
                installerDetail = "Installation service reported reachable."
            case let .failure(error):
                installerDetail = error.localizedDescription
            }
        }
    }
}
