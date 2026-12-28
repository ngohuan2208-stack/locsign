import Foundation

/// Phase 1 placeholder for Anisette server management and data retrieval.
/// No default private endpoints are hardcoded.
public actor AnisetteService: AnisetteProvider, AnisetteServerProvider {
    private var endpoints: [AnisetteEndpoint] = []
    private let logger: DiagnosticLogging

    public init(logger: DiagnosticLogging) {
        self.logger = logger
    }

    public func configuredEndpoints() async -> [AnisetteEndpoint] {
        endpoints
    }

    public func addEndpoint(_ endpoint: AnisetteEndpoint) async throws {
        _ = try URLValidator.validateRemoteURL(endpoint.baseURL, allowHTTP: false)
        endpoints.removeAll { $0.id == endpoint.id }
        endpoints.append(endpoint)
        await logger.log(level: .info, category: "Anisette", message: "Configured Anisette endpoint '\(endpoint.name)'.")
    }

    public func removeEndpoint(id: UUID) async throws {
        endpoints.removeAll { $0.id == id }
    }

    public func checkHealth(of endpoint: AnisetteEndpoint) async -> AnisetteHealthStatus {
        AnisetteHealthStatus(
            endpoint: endpoint,
            isReachable: false,
            latencyMilliseconds: nil,
            checkedAt: Date(),
            message: "Protocol health checks are planned for Phase 3."
        )
    }

    public func fetchAnisetteData(from endpoint: AnisetteEndpoint) async throws -> AnisetteData {
        throw LocSignError.notImplemented(
            feature: "Anisette protocol client",
            plannedPhase: "Phase 3"
        )
    }
}
