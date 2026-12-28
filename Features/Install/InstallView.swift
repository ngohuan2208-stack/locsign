import SwiftUI
import UniformTypeIdentifiers

/// Tab 2 — Install
/// Provides real Phase 1 IPA file selection and header/size validation.
/// Deep archive extraction, Info.plist inspection, signing, and installation follow in Phases 2–5.
public struct InstallView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var isShowingImporter = false
    @State private var remoteURLText = ""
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
                HStack {
                    Text("Import Local IPA")
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Spacer()
                    StatusBadge(title: "Header Check Ready", color: LocSignTheme.statusSuccess)
                }

                Text("Select an .ipa file from Files to validate its extension, size limit, and ZIP archive header without modifying the original file.")
                    .font(.subheadline)
                    .foregroundColor(LocSignTheme.textSecondary)

                Button {
                    isShowingImporter = true
                } label: {
                    HStack {
                        if isWorking {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "doc.badge.plus")
                        }
                        Text("Choose IPA from Files")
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

    private var urlImportCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Import from HTTPS URL")
                    .font(.headline)
                    .foregroundColor(LocSignTheme.textPrimary)

                TextField("https://example.com/app.ipa", text: $remoteURLText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(Color.black.opacity(0.28))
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

                pipelineRow(title: "Archive header & size check", status: "Active", color: LocSignTheme.statusSuccess)
                pipelineRow(title: "Deep IPA & Info.plist inspection", status: "Phase 2", color: LocSignTheme.statusNeutral)
                pipelineRow(title: "Apple ID & Anisette auth", status: "Phase 3", color: LocSignTheme.statusNeutral)
                pipelineRow(title: "On-device code signing", status: "Phase 4", color: LocSignTheme.statusNeutral)
                pipelineRow(title: "Device installation", status: "Phase 5", color: LocSignTheme.statusNeutral)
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
                    try await environment.ipaProcessor.validateArchive(
                        at: url,
                        maxSizeBytes: IPAProcessor.defaultMaxFileSizeBytes
                    )
                    statusMessage = "Validated ZIP header for '\(url.lastPathComponent)'. Deep Info.plist and entitlement inspection is planned for Phase 2."
                } catch {
                    lastErrorMessage = error.localizedDescription
                    await environment.logger.log(
                        level: .error,
                        category: "Install",
                        message: "IPA validation failed: \(error.localizedDescription)"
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
            statusMessage = "Valid HTTPS URL: \(validated.absoluteString). Streaming IPA download is planned for Phase 2."
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }
}
