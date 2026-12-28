import Foundation

/// Result of resolving Anisette v3 data with optional fallback across preset servers.
public struct AnisetteResolutionResult: Sendable {
    public let data: AnisetteData
    public let endpoint: AnisetteEndpoint
    public let usedFallback: Bool
}

/// Manages HTTPS Anisette v3 endpoints with built-in SideStore community presets,
/// user-entered custom URLs, persistence, strict HTTPS validation, and automatic fallback.
/// Never logs raw Anisette headers or sensitive tokens.
public actor AnisetteService: AnisetteProvider, AnisetteServerProvider {
    private static let autoFallbackKey = "locsign.anisette.autoFallback"
    private static let usePresetsKey = "locsign.anisette.usePresetsWhenUnconfigured"

    /// Default primary + ordered fallback HTTPS Anisette v3 presets.
    public static let defaultPresets: [AnisetteEndpoint] = [
        AnisetteEndpoint(name: "SideStore (Primary)", baseURL: URL(string: "https://ani.sidestore.io")!),
        AnisetteEndpoint(name: "SideStore App", baseURL: URL(string: "https://ani.sidestore.app")!),
        AnisetteEndpoint(name: "SideStore Zip", baseURL: URL(string: "https://ani.sidestore.zip")!),
        AnisetteEndpoint(name: "SideStore New", baseURL: URL(string: "https://new.ani.sidestore.io")!),
        AnisetteEndpoint(name: "jkcoxson Mac", baseURL: URL(string: "https://mac-ani.jkcoxson.com")!),
        AnisetteEndpoint(name: "npeg.us", baseURL: URL(string: "https://ani.npeg.us")!),
        AnisetteEndpoint(name: "wedotstud.io", baseURL: URL(string: "https://anisette.wedotstud.io")!)
    ]

    private var endpoints: [AnisetteEndpoint]
    private let storageURL: URL?
    private let httpClient: SecureHTTPClient
    private let logger: DiagnosticLogging
    private let defaults: UserDefaults

    public init(
        logger: DiagnosticLogging,
        httpClient: SecureHTTPClient = SecureHTTPClient(maxResponseBytes: 1 * 1024 * 1024, timeoutInterval: 9),
        storageURL: URL? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.logger = logger
        self.httpClient = httpClient
        self.defaults = defaults
        if let storageURL {
            self.storageURL = storageURL
        } else if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("LocSign", isDirectory: true)
            self.storageURL = dir.appendingPathComponent("anisette_endpoints.json")
        } else {
            self.storageURL = nil
        }

        if let url = self.storageURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([AnisetteEndpoint].self, from: data) {
            self.endpoints = decoded
        } else {
            self.endpoints = []
        }
    }

    // MARK: - Preferences

    public func isAutoFallbackEnabled() -> Bool {
        if defaults.object(forKey: Self.autoFallbackKey) == nil {
            return true
        }
        return defaults.bool(forKey: Self.autoFallbackKey)
    }

    public func setAutoFallbackEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.autoFallbackKey)
    }

    public func usesPresetsWhenUnconfigured() -> Bool {
        if defaults.object(forKey: Self.usePresetsKey) == nil {
            return true
        }
        return defaults.bool(forKey: Self.usePresetsKey)
    }

    public func setUsesPresetsWhenUnconfigured(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.usePresetsKey)
    }

    // MARK: - URL Normalization

    public static func normalizeEndpointURL(_ raw: String) throws -> URL {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return try URLValidator.validateRemoteURL(trimmed, allowHTTP: false)
    }

    // MARK: - Endpoint Management

    public func configuredEndpoints() async -> [AnisetteEndpoint] {
        endpoints
    }

    public func effectiveEndpoints() -> [AnisetteEndpoint] {
        let userEnabled = endpoints.filter(\.isEnabled)
        if !userEnabled.isEmpty {
            if isAutoFallbackEnabled() {
                var combined = userEnabled
                for preset in Self.defaultPresets where !combined.contains(where: { $0.baseURL == preset.baseURL }) {
                    combined.append(preset)
                }
                return combined
            }
            return userEnabled
        }
        return usesPresetsWhenUnconfigured() ? Self.defaultPresets : []
    }

    public func addEndpoint(_ endpoint: AnisetteEndpoint) async throws {
        let normalizedURL = try Self.normalizeEndpointURL(endpoint.baseURL.absoluteString)
        let cleanEndpoint = AnisetteEndpoint(
            id: endpoint.id,
            name: endpoint.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (normalizedURL.host ?? "Anisette Server")
                : endpoint.name.trimmingCharacters(in: .whitespacesAndNewlines),
            baseURL: normalizedURL,
            isEnabled: endpoint.isEnabled
        )
        endpoints.removeAll { $0.id == cleanEndpoint.id || $0.baseURL == cleanEndpoint.baseURL }
        // Place the newly added / verified endpoint at the front as primary.
        endpoints.insert(cleanEndpoint, at: 0)
        persist()
        await logger.log(level: .info, category: "Anisette", message: "Saved HTTPS Anisette endpoint '\(cleanEndpoint.name)'.")
    }

    public func removeEndpoint(id: UUID) async throws {
        endpoints.removeAll { $0.id == id }
        persist()
        await logger.log(level: .info, category: "Anisette", message: "Removed Anisette endpoint.")
    }

    // MARK: - Health Checks & Fetch (with Fallback)

    public func checkHealth(of endpoint: AnisetteEndpoint) async -> AnisetteHealthStatus {
        do {
            let result = try await httpClient.fetchStatus(from: endpoint.baseURL)
            let isHTTPValid = (200...299).contains(result.statusCode)
            guard isHTTPValid else {
                let msg = "HTTP \(result.statusCode) • server responded with non-2xx status"
                await logger.log(level: .warning, category: "Anisette", message: "Health check for '\(endpoint.name)': \(msg)")
                return AnisetteHealthStatus(
                    endpoint: endpoint,
                    isReachable: false,
                    latencyMilliseconds: result.latencyMilliseconds,
                    checkedAt: Date(),
                    message: msg
                )
            }

            // Also verify the response actually parses as valid Anisette v3 JSON (do not log values).
            _ = try Self.parseAnisettePayload(result.data, endpointName: endpoint.name)
            let msg = "HTTP \(result.statusCode) • \(result.latencyMilliseconds) ms (valid Anisette v3)"
            await logger.log(level: .info, category: "Anisette", message: "Health check for '\(endpoint.name)': \(msg)")
            return AnisetteHealthStatus(
                endpoint: endpoint,
                isReachable: true,
                latencyMilliseconds: result.latencyMilliseconds,
                checkedAt: Date(),
                message: msg
            )
        } catch {
            let safeError = Redactor.sanitize(error.localizedDescription)
            await logger.log(
                level: .warning,
                category: "Anisette",
                message: "Health check failed for '\(endpoint.name)': \(safeError)"
            )
            return AnisetteHealthStatus(
                endpoint: endpoint,
                isReachable: false,
                latencyMilliseconds: nil,
                checkedAt: Date(),
                message: "Unavailable: \(safeError)"
            )
        }
    }

    public func fetchAnisetteData(from endpoint: AnisetteEndpoint) async throws -> AnisetteData {
        let data = try await httpClient.fetchData(from: endpoint.baseURL)
        let parsed = try Self.parseAnisettePayload(data, endpointName: endpoint.name)
        await logger.log(
            level: .info,
            category: "Anisette",
            message: "Fetched Anisette v3 payload from '\(endpoint.name)' [values redacted]."
        )
        return parsed
    }

    /// Resolves a valid `AnisetteData` payload using the primary configured endpoint first,
    /// then automatically falling back through the preset list if `isAutoFallbackEnabled()` is true.
    public func fetchAnisetteDataWithFallback(preferred: AnisetteEndpoint? = nil) async throws -> AnisetteResolutionResult {
        var candidates: [AnisetteEndpoint] = []
        if let preferred {
            candidates.append(preferred)
            if isAutoFallbackEnabled() {
                for ep in effectiveEndpoints() where ep.baseURL != preferred.baseURL {
                    candidates.append(ep)
                }
            }
        } else {
            candidates = effectiveEndpoints()
        }

        guard !candidates.isEmpty else {
            throw LocSignError.anisetteUnavailable(
                endpoint: "None",
                reason: "No Anisette v3 server is configured and default presets are disabled."
            )
        }

        var failures: [String] = []
        for (index, candidate) in candidates.enumerated() {
            do {
                let data = try await fetchAnisetteData(from: candidate)
                return AnisetteResolutionResult(
                    data: data,
                    endpoint: candidate,
                    usedFallback: index > 0
                )
            } catch {
                let host = candidate.baseURL.host ?? candidate.name
                let safeReason = Redactor.sanitize(error.localizedDescription)
                failures.append("\(host): \(safeReason)")
                await logger.log(
                    level: .warning,
                    category: "Anisette",
                    message: "Fallback skipping '\(host)' (\(safeReason))."
                )
            }
        }

        throw LocSignError.anisetteUnavailable(
            endpoint: "All (\(candidates.count)) servers",
            reason: failures.prefix(3).joined(separator: " | ")
        )
    }

    // MARK: - JSON Parsing

    public static func parseAnisettePayload(_ data: Data, endpointName: String) throws -> AnisetteData {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LocSignError.anisetteUnavailable(endpoint: endpointName, reason: "Endpoint did not return a JSON object.")
        }

        func stringValue(_ keys: [String]) -> String? {
            for key in keys {
                if let val = json[key] as? String, !val.isEmpty {
                    return val
                }
            }
            return nil
        }

        guard
            let machineID = stringValue(["X-Apple-I-MD-M", "machineID", "machine_id"]),
            let otp = stringValue(["X-Apple-I-MD", "oneTimePassword", "otp"]),
            let routingInfo = stringValue(["X-Apple-I-MD-RINFO", "routingInfo", "routing_info"]),
            let deviceID = stringValue(["X-Mme-Device-Id", "deviceUniqueIdentifier", "device_id"]),
            let localUserID = stringValue(["X-Apple-I-MD-LU", "localUserID", "local_user_id"])
        else {
            throw LocSignError.anisetteUnavailable(
                endpoint: endpointName,
                reason: "Response is missing required Anisette v3 header fields."
            )
        }

        let clientInfo = stringValue(["X-MMe-Client-Info", "X-Mme-Client-Info", "clientInfo", "client_info"])

        return AnisetteData(
            machineID: machineID,
            oneTimePassword: otp,
            routingInfo: routingInfo,
            deviceUniqueIdentifier: deviceID,
            localUserID: localUserID,
            clientInfo: clientInfo,
            generatedAt: Date()
        )
    }

    private func persist() {
        guard let storageURL else { return }
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(endpoints) {
            try? data.write(to: storageURL, options: [.atomic, .completeFileProtection])
        }
    }
}
