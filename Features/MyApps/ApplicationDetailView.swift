import SwiftUI

/// Application Detail screen with 4 structured tabs: Overview, Signing, Installation, History.
public struct ApplicationDetailView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    public let app: ManagedApp
    @State private var selectedSection: DetailSection = .overview
    @State private var showRemoveConfirm = false
    @State private var actionNotice: String?

    public enum DetailSection: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case signing = "Signing"
        case installation = "Install"
        case history = "History"
        public var id: String { rawValue }
    }

    public init(app: ManagedApp) {
        self.app = app
    }

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    GlassCard {
                        HStack(spacing: 14) {
                            LocSignAssets.Heroes.brandCube
                                .resizable()
                                .scaledToFill()
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.name)
                                    .font(.headline)
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Text(app.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textSecondary)
                                StatusBadge(title: app.signingStatus.displayName, color: LocSignTheme.accentSecondary)
                            }
                            Spacer()
                        }
                    }

                    Picker("Section", selection: $selectedSection) {
                        ForEach(DetailSection.allCases) { sec in
                            Text(sec.rawValue).tag(sec)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch selectedSection {
                    case .overview:
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                infoRow("Version", app.buildNumber.map { "\(app.version) (\($0))" } ?? app.version)
                                infoRow("Bundle ID", app.bundleIdentifier)
                                infoRow("File Size", app.formattedFileSize())
                                infoRow("Self App (LocSign)", app.isSelfApp ? "Yes" : "No")
                            }
                        }
                    case .signing:
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                infoRow("Certificate", app.certificateName ?? "Not verified")
                                infoRow("Team ID", app.teamIdentifier ?? "Not verified")
                                infoRow("Signed Date", app.signedDate?.locSignShortDateTime ?? "Not verified")
                                infoRow("Certificate Expires", app.certificateExpirationDate?.locSignShortDateTime ?? "Not verified")
                                infoRow("Profile Expires", app.provisioningExpirationDate?.locSignShortDateTime ?? "Not verified")
                            }
                        }
                    case .installation:
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                infoRow("Status", app.installationStatus.displayName)
                                infoRow("Last Refresh", app.lastRefreshedDate?.locSignShortDateTime ?? "Never")
                                Text("Native installation removal from inside the iOS app sandbox requires privileged system access not available on stock iOS.")
                                    .font(.caption2)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                        }
                    case .history:
                        GlassCard {
                            Text(app.diagnosticsNote ?? "No signing or refresh history recorded yet.")
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    Button("Verify Signature") {
                        actionNotice = LocSignError.notImplemented(feature: "Code signature verification", plannedPhase: "Phase 5").localizedDescription
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)

                    Button("Remove from Library", role: .destructive) {
                        showRemoveConfirm = true
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Remove from Library?", isPresented: $showRemoveConfirm) {
            Button("Remove Record", role: .destructive) {
                Task {
                    await environment.appRepository.removeApp(id: app.id)
                    await environment.activityCenter.record(
                        ActivityRecord(
                            taskType: .ipaAnalyzed,
                            status: .info,
                            summary: "Removed '\(app.name)' from local library"
                        )
                    )
                    dismiss()
                }
            }
        }
        .alert("Status", isPresented: Binding(get: { actionNotice != nil }, set: { if !$0 { actionNotice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionNotice ?? "")
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption).foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            Text(value).font(.caption.weight(.medium)).foregroundColor(LocSignTheme.textPrimary)
        }
    }
}
