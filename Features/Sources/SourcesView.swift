import SwiftUI

/// Tab 3 — Sources
/// Manages AltStore-compatible HTTPS JSON source feeds with strict validation.
public struct SourcesView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var sources: [AppSource] = []
    @State private var newSourceURL = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: LocSignTheme.standardSpacing) {
                        addSourceCard

                        if let errorMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(LocSignTheme.statusError)
                                    Text(errorMessage)
                                        .font(.subheadline)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        if sources.isEmpty {
                            EmptyStateCard(
                                systemImage: "tray",
                                title: "No Sources Added",
                                message: "Add an AltStore-compatible HTTPS JSON source URL above to browse app catalogs safely. LocSign never executes downloaded code while browsing.",
                                badgeTitle: "HTTPS Required",
                                badgeColor: LocSignTheme.statusSuccess
                            )
                        } else {
                            ForEach(sources) { source in
                                sourceCard(source)
                            }
                        }
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("Sources")
            .task {
                sources = await environment.sourceRepository.loadSources()
            }
        }
    }

    private var addSourceCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add AltStore-Compatible Source")
                    .font(.headline)
                    .foregroundColor(LocSignTheme.textPrimary)

                TextField("https://example.com/apps.json", text: $newSourceURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(12)
                    .background(Color.black.opacity(0.28))
                    .cornerRadius(LocSignTheme.cornerRadiusMedium)
                    .foregroundColor(LocSignTheme.textPrimary)

                Button {
                    Task { await addSource() }
                } label: {
                    HStack {
                        if isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "plus.circle.fill")
                        }
                        Text("Add Source")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(LocSignTheme.accent)
                .disabled(isLoading || newSourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func sourceCard(_ source: AppSource) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.name)
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        if let subtitle = source.subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                    Spacer()
                    StatusBadge(title: "\(source.apps.count) apps", color: LocSignTheme.accentSecondary)
                }

                if let updated = source.lastUpdated {
                    Text("Updated \(updated.locSignShortDateTime)")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                }

                HStack(spacing: 12) {
                    Button("Refresh") {
                        Task { await refresh(source) }
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)

                    Button("Remove", role: .destructive) {
                        Task { await remove(source) }
                    }
                    .buttonStyle(.bordered)
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    private func addSource() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let url = try URLValidator.validateRemoteURL(newSourceURL, allowHTTP: false)
            _ = try await environment.sourceRepository.addSource(from: url)
            sources = await environment.sourceRepository.loadSources()
            newSourceURL = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refresh(_ source: AppSource) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await environment.sourceRepository.refreshSource(source)
            sources = await environment.sourceRepository.loadSources()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func remove(_ source: AppSource) async {
        do {
            try await environment.sourceRepository.removeSource(id: source.id)
            sources = await environment.sourceRepository.loadSources()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
