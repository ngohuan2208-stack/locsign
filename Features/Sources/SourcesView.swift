import SwiftUI

/// Tab 3 — Sources (v0.2.0 Redesigned Repository & Catalog)
public struct SourcesView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var sources: [AppSource] = []
    @State private var newSourceURL = ""
    @State private var searchQuery = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: 14) {
                        addSourceCard

                        if let errorMessage {
                            GlassCard {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(LocSignTheme.statusError)
                                    Text(errorMessage).font(.caption).foregroundColor(LocSignTheme.textPrimary)
                                }
                            }
                        }

                        if filteredSources.isEmpty {
                            GlassCard(padding: 20) {
                                VStack(spacing: 10) {
                                    LocSignAssets.Heroes.sourceCatalog
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 112, height: 112)
                                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                        .accessibilityHidden(true)

                                    Text("No Sources Added")
                                        .font(.headline)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                    Text("Add an AltStore-compatible HTTPS JSON source URL to browse catalogs safely. LocSign never executes downloaded code while browsing.")
                                        .font(.caption)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                        .multilineTextAlignment(.center)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            ForEach(filteredSources) { source in
                                sourceCard(source)
                            }
                        }
                    }
                    .padding(LocSignTheme.standardSpacing)
                }
            }
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchQuery, prompt: "Search sources or apps")
            .task {
                sources = await environment.sourceRepository.loadSources()
            }
        }
    }

    private var filteredSources: [AppSource] {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else { return sources }
        let q = searchQuery.lowercased()
        return sources.filter {
            $0.name.lowercased().contains(q) || $0.apps.contains(where: { $0.name.lowercased().contains(q) })
        }
    }

    private var addSourceCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add HTTPS JSON Source")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                HStack(spacing: 8) {
                    TextField("https://example.com/apps.json", text: $newSourceURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .padding(10)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)

                    Button {
                        Task { await addSource() }
                    } label: {
                        if isLoading { ProgressView().tint(.white) }
                        else { Image(systemName: "plus") }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    .disabled(isLoading || newSourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Add source")
                }
            }
        }
    }

    private func sourceCard(_ source: AppSource) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                NavigationLink {
                    SourceCatalogView(source: source)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.name).font(.headline).foregroundColor(LocSignTheme.textPrimary)
                            if let subtitle = source.subtitle, !subtitle.isEmpty {
                                Text(subtitle).font(.caption).foregroundColor(LocSignTheme.textSecondary)
                            }
                        }
                        Spacer()
                        StatusBadge(title: "\(source.apps.count) apps", color: LocSignTheme.accentSecondary)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                if let updated = source.lastUpdated {
                    Text("Updated \(updated.locSignShortDateTime)").font(.caption2).foregroundColor(LocSignTheme.textSecondary)
                }
                HStack(spacing: 10) {
                    Button("Refresh") { Task { await refresh(source) } }
                        .buttonStyle(.bordered).tint(LocSignTheme.accentSecondary).font(.caption)
                    Button("Remove", role: .destructive) { Task { await remove(source) } }
                        .buttonStyle(.bordered).font(.caption)
                }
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
        try? await environment.sourceRepository.removeSource(id: source.id)
        sources = await environment.sourceRepository.loadSources()
    }
}

/// Displays the catalog of apps inside an added AltStore-compatible JSON source.
public struct SourceCatalogView: View {
    public let source: AppSource
    @State private var searchText = ""

    public init(source: AppSource) {
        self.source = source
    }

    private var filteredApps: [SourceAppEntry] {
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return source.apps }
        let q = searchText.lowercased()
        return source.apps.filter {
            $0.name.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
        }
    }

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: 12) {
                    if filteredApps.isEmpty {
                        EmptyStateCard(
                            systemImage: "tray",
                            title: "No Apps Found",
                            message: "This source returned no matching applications.",
                            badgeTitle: "0 apps",
                            badgeColor: LocSignTheme.statusNeutral
                        )
                    } else {
                        ForEach(filteredApps) { app in
                            GlassCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(app.name)
                                            .font(.headline)
                                            .foregroundColor(LocSignTheme.textPrimary)
                                        Spacer()
                                        if let ver = app.version ?? app.versions?.first?.version {
                                            StatusBadge(title: "v\(ver)", color: LocSignTheme.accentSecondary)
                                        }
                                    }
                                    if let dev = app.developerName, !dev.isEmpty {
                                        Text(dev)
                                            .font(.caption.weight(.medium))
                                            .foregroundColor(LocSignTheme.accentSecondary)
                                    }
                                    Text(app.bundleIdentifier)
                                        .font(LocSignTypography.monospace)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                    if let desc = app.localizedDescription, !desc.isEmpty {
                                        Text(desc)
                                            .font(.caption)
                                            .foregroundColor(LocSignTheme.textSecondary)
                                            .lineLimit(3)
                                    }
                                    if let rawURL = app.downloadURL ?? app.versions?.first?.downloadURL,
                                       let url = URL(string: rawURL) {
                                        let isHTTPS = url.scheme?.lowercased() == "https"
                                        HStack(spacing: 6) {
                                            LocSignPulseDot(isActive: isHTTPS, size: 7)
                                            Text(isHTTPS ? "HTTPS URL Verified" : "Blocked (non-HTTPS URL)")
                                                .font(.caption2)
                                                .foregroundColor(isHTTPS ? LocSignTheme.statusSuccess : LocSignTheme.statusError)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "Search catalog")
    }
}
