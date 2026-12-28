import Foundation

/// Manages user-confirmed HTTPS Anisette endpoints with persistence and real HTTP health checks.
/// No default private endpoints are hardcoded.
public actor AnisetteService: AnisetteProvider, AnisetteServerProvider {
    private var endpoints: [AnisetteEndpoint]
    private let storageURL: URL?
    private let httpClient: SecureHTTPClient
    private let logger: DiagnosticLogging

    public init(
        logger: DiagnosticLogging,
        httpClient: SecureHTTPClient = SecureHTTPClient(maxResponseBytes: 1 * 1024 * 1024, timeoutInterval: 10),
        storageURL: URL? = nil
    ) {
        self.logger = logger
        self.httpClient = httpClient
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

    public func configuredEndpoints() async -> [AnisetteEndpoint] {
        endpoints
    }

    public func addEndpoint(_ endpoint: AnisetteEndpoint) async throws {
        _ = try URLValidator.validateRemoteURL(endpoint.baseURL, allowHTTP: false)
        endpoints.removeAll { $0.id == endpoint.id || $0.baseURL == endpoint.baseURL }
        endpoints.append(endpoint)
        persist()
        await logger.log(level: .info, category: "Anisette", message: "Saved HTTPS Anisette endpoint '\(endpoint.name)'.")
    }

    public func removeEndpoint(id: UUID) async throws {
        endpoints.removeAll { $0.id == id }
        persist()
        await logger.log(level: .info, category: "Anisette", message: "Removed Anisette endpoint.")
    }

    public func checkHealth(of endpoint: AnisetteEndpoint) async -> AnisetteHealthStatus {
        do {
            let result = try await httpClient.fetchStatus(from: endpoint.baseURL)
            let isHealthy = (200...299).contains(result.statusCode)
            let message = isHealthy
                ? "HTTP \(result.statusCode) • \(result.latencyMilliseconds) ms (reachable)"
                : "HTTP \(result.statusCode) • server responded with non-2xx status"
            await logger.log(
                level: isHealthy ? .info : .warning,
                category: "Anisette",
                message: "Health check for '\(endpoint.name)': \(message)"
            )
            return AnisetteHealthStatus(
                endpoint: endpoint,
                isReachable: isHealthy,
                latencyMilliseconds: result.latencyMilliseconds,
                checkedAt: Date(),
                message: message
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
                message: "Unreachable: \(safeError)"
            )
        }
    }

    public func fetchAnisetteData(from endpoint: AnisetteEndpoint) async throws -> AnisetteData {
        let data = try await httpClient.fetchData(from: endpoint.baseURL)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LocSignError.anisetteUnavailable(endpoint: endpoint.name, reason: "Endpoint did not return a JSON object.")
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
            throw LocSignError.anisetteUnavailable(endpoint: endpoint.name, reason: "Response is missing required Anisette v3 header fields.")
        }

        await logger.log(
            level: .info,
            category: "Anisette",
            message: "Fetched Anisette v3 payload from '\(endpoint.name)' [values redacted]."
        )

        return AnisetteData(
            machineID: machineID,
            oneTimePassword: otp,
            routingInfo: routingInfo,
            deviceUniqueIdentifier: deviceID,
            localUserID: localUserID,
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
