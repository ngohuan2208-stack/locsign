import SwiftUI

/// Anisette Center — manages user-confirmed HTTPS Anisette endpoints and health checks.
public struct AnisetteCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var endpoints: [AnisetteEndpoint] = []
    @State private var nameInput = ""
    @State private var urlInput = ""
    @State private var errorMessage: String?
    @State private var healthStatuses: [UUID: AnisetteHealthStatus] = [:]

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    LocSignAnimatedHero(
                        image: LocSignAssets.Heroes.anisetteNode,
                        size: 92,
                        cornerRadius: 22,
                        glowColor: LocSignTheme.accentSecondary
                    )

                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Add Anisette Endpoint")
                                .font(LocSignTypography.sectionHeader)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text("LocSign includes default HTTPS presets with automatic fallback. You can also add any trusted custom HTTPS Anisette v3 server below.")
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)

                            TextField("Display Name", text: $nameInput)
                                .padding(10)
                                .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                                .cornerRadius(LocSignTheme.cornerRadiusSmall)

                            TextField("https://anisette.example.com", text: $urlInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .padding(10)
                                .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                                .cornerRadius(LocSignTheme.cornerRadiusSmall)

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.statusError)
                            }

                            Button("Add Endpoint") {
                                Task { await addEndpoint() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocSignTheme.accent)
                            .disabled(nameInput.isEmpty || urlInput.isEmpty)
                        }
                    }

                    if endpoints.isEmpty {
                        EmptyStateCard(
                            systemImage: "server.rack",
                            title: "No Endpoints Configured",
                            message: "Add a trusted HTTPS Anisette endpoint above to track configuration and diagnostics.",
                            badgeTitle: "Zero Defaults",
                            badgeColor: LocSignTheme.statusNeutral
                        )
                    } else {
                        ForEach(endpoints) { ep in
                            GlassCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(ep.name)
                                            .font(.headline)
                                            .foregroundColor(LocSignTheme.textPrimary)
                                        Spacer()
                                        StatusBadge(
                                            title: healthStatuses[ep.id]?.isReachable == true ? "Reachable" : "Not Verified",
                                            color: healthStatuses[ep.id]?.isReachable == true ? LocSignTheme.statusSuccess : LocSignTheme.statusWarning
                                        )
                                    }
                                    Text(ep.baseURL.absoluteString)
                                        .font(LocSignTypography.monospace)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                    if let msg = healthStatuses[ep.id]?.message {
                                        Text(msg)
                                            .font(.caption2)
                                            .foregroundColor(LocSignTheme.textSecondary)
                                    }
                                    HStack {
                                        Button("Test Status") {
                                            Task {
                                                healthStatuses[ep.id] = await environment.anisetteService.checkHealth(of: ep)
                                            }
                                        }
                                        .buttonStyle(.bordered)
                                        .font(.caption)
                                        Button("Remove", role: .destructive) {
                                            Task {
                                                try? await environment.anisetteService.removeEndpoint(id: ep.id)
                                                endpoints = await environment.anisetteService.configuredEndpoints()
                                            }
                                        }
                                        .buttonStyle(.bordered)
                                        .font(.caption)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Anisette Center")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            endpoints = await environment.anisetteService.configuredEndpoints()
        }
    }

    private func addEndpoint() async {
        errorMessage = nil
        do {
            let url = try URLValidator.validateRemoteURL(urlInput, allowHTTP: false)
            let ep = AnisetteEndpoint(name: nameInput.trimmingCharacters(in: .whitespaces), baseURL: url)
            try await environment.anisetteService.addEndpoint(ep)
            endpoints = await environment.anisetteService.configuredEndpoints()
            nameInput = ""
            urlInput = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
