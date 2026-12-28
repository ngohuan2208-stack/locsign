import SwiftUI
import UniformTypeIdentifiers

/// Tab 2 — Install
/// Imports an IPA archive and runs the real pure-Swift IPA Inspector (ZIP security,
/// SHA-256 checksum, Info.plist, frameworks/dylibs/extensions, embedded.mobileprovision).
public struct InstallView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var isShowingImporter = false
    @State private var remoteURLText = ""
    @State private var latestReport: IPAInspectionReport?
    @State private var statusMessage: String?
    @State private var lastErrorMessage: String?
    @State private var isWorking = false

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: LocSignTheme.standardSpacing) {
                        importCard

                        if let report = latestReport {
                            NavigationLink {
                                IPAInspectorView(report: report)
                            } label: {
                                latestReportCard(report)
                            }
                            .buttonStyle(.plain)
                        }

                        urlImportCard

                        if let statusMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "info.circle.fill")
                                        .foregroundColor(LocSignTheme.accentSecondary)
                                    Text(statusMessage)
                                        .font(.subheadline)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        if let lastErrorMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(LocSignTheme.statusWarning)
                                    Text(lastErrorMessage)
                                        .font(.subheadline)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        pipelineStatusCard
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("Install")
            .fileImporter(
                isPresented: $isShowingImporter,
                allowedContentTypes: [ipaContentType, .zip],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
    }

    private var ipaContentType: UTType {
        UTType(filenameExtension: "ipa") ?? .data
    }

    private var importCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    LocSignAssets.States.noIPA
                        .resizable()
                        .scaledToFit()
                        .frame(width: 44, height: 44)
                        .foregroundColor(LocSignTheme.accentSecondary)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Import & Inspect IPA")
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text("ZIP Slip, bomb, Info.plist & SHA-256")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Spacer()
                    StatusBadge(title: "Inspector Active", color: LocSignTheme.statusSuccess)
                }

                Button {
                    isShowingImporter = true
                } label: {
                    HStack {
                        if isWorking {
                            ProgressView().tint(.white)
                        } else {
                            LocSignAssets.Icons.installIPA
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: 18)
                        }
                        Text(isWorking ? "Analyzing IPA..." : "Choose IPA from Files")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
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
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.metadata?.appName ?? report.fileName)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    if let meta = report.metadata {
                        Text("\(meta.bundleIdentifier) • v\(meta.version)")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Text("\(report.entryCount) entries • Tap for full inspection report")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.accentSecondary)
                }
                Spacer()
                StatusBadge(
                    title: report.hasBlockingIssues ? "Issues" : "Inspected",
                    color: report.hasBlockingIssues ? LocSignTheme.statusError : LocSignTheme.statusSuccess
                )
            }
        }
    }

    private var urlImportCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Validate Remote HTTPS URL")
                    .font(.headline)
                    .foregroundColor(LocSignTheme.textPrimary)

                TextField("https://example.com/app.ipa", text: $remoteURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.6))
                    .cornerRadius(LocSignTheme.cornerRadiusMedium)
                    .foregroundColor(LocSignTheme.textPrimary)

                Button {
                    validateRemoteURL()
                } label: {
                    Label("Validate URL", systemImage: "link")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(LocSignTheme.accentSecondary)
            }
        }
    }

    private var pipelineStatusCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pipeline Readiness")
                    .font(.headline)
                    .foregroundColor(LocSignTheme.textPrimary)

                pipelineRow(title: "Archive security & Info.plist inspector", status: "Active", color: LocSignTheme.statusSuccess)
                pipelineRow(title: "SHA-256 verification", status: "Active", color: LocSignTheme.statusSuccess)
                pipelineRow(title: "Apple ID & Anisette auth", status: "Phase 5", color: LocSignTheme.statusNeutral)
                pipelineRow(title: "On-device code signing", status: "Phase 5", color: LocSignTheme.statusNeutral)
                pipelineRow(title: "Device installation", status: "Sandbox Limited", color: LocSignTheme.statusWarning)
            }
        }
    }

    private func pipelineRow(title: String, status: String, color: Color) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundColor(LocSignTheme.textSecondary)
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
                do {
                    await environment.activityCenter.record(
                        ActivityRecord(
                            taskType: .ipaImported,
                            status: .info,
                            summary: "Imported \(url.lastPathComponent)"
                        )
                    )
                    let report = try await environment.ipaProcessor.analyzeIPA(at: url)
                    latestReport = report
                    statusMessage = "Analysis complete for '\(report.fileName)'. Tap the report card above to inspect details."
                } catch {
                    lastErrorMessage = error.localizedDescription
                    await environment.logger.log(
                        level: .error,
                        category: "Install",
                        message: "IPA inspection failed: \(error.localizedDescription)"
                    )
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
}
