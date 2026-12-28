import XCTest
@testable import LocSign

private final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class LoginAndAnisetteTests: XCTestCase {
    @MainActor
    func testAppCoordinatorOnboardingGate() {
        let suiteName = "com.wstudio.locsign.tests.coordinator.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let coordinator = AppCoordinator(defaults: defaults)
        XCTAssertFalse(coordinator.hasCompletedOnboarding)
        XCTAssertFalse(coordinator.isOfflineMode)

        coordinator.continueInOfflineMode()
        XCTAssertTrue(coordinator.hasCompletedOnboarding)
        XCTAssertTrue(coordinator.isOfflineMode)

        let reloaded = AppCoordinator(defaults: defaults)
        XCTAssertTrue(reloaded.hasCompletedOnboarding)
        XCTAssertTrue(reloaded.isOfflineMode)

        reloaded.returnToLogin()
        XCTAssertFalse(reloaded.hasCompletedOnboarding)
        XCTAssertFalse(reloaded.isOfflineMode)
    }

    func testAnisettePersistenceAndHealthCheck() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storageURL = tempDir.appendingPathComponent("anisette.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = SecureHTTPClient(maxResponseBytes: 1024 * 1024, timeoutInterval: 5, session: session)
        let logger = DiagnosticLogger()

        let service = AnisetteService(logger: logger, httpClient: client, storageURL: storageURL)
        let endpoint = AnisetteEndpoint(name: "Test Server", baseURL: URL(string: "https://anisette.example.com")!)
        try await service.addEndpoint(endpoint)

        // Verify persistence across new instance
        let reloaded = AnisetteService(logger: logger, httpClient: client, storageURL: storageURL)
        let loadedEndpoints = await reloaded.configuredEndpoints()
        XCTAssertEqual(loadedEndpoints.count, 1)
        XCTAssertEqual(loadedEndpoints.first?.name, "Test Server")

        // Verify healthy 200 response
        MockURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data("{\"ok\":true}".utf8))
        }
        let okStatus = await reloaded.checkHealth(of: endpoint)
        XCTAssertTrue(okStatus.isReachable)
        XCTAssertNotNil(okStatus.latencyMilliseconds)

        // Verify non-2xx response
        MockURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (res, Data())
        }
        let failStatus = await reloaded.checkHealth(of: endpoint)
        XCTAssertFalse(failStatus.isReachable)
        XCTAssertTrue(failStatus.message.contains("503"))

        try await reloaded.removeEndpoint(id: endpoint.id)
        let afterRemove = await reloaded.configuredEndpoints()
        XCTAssertTrue(afterRemove.isEmpty)
    }

    func testManagedAppRepositoryPersistence() async {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storageURL = tempDir.appendingPathComponent("managed_apps.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let repo = ManagedAppRepository(storageURL: storageURL)
        let app = ManagedApp(
            id: "com.example.demo",
            name: "Demo App",
            bundleIdentifier: "com.example.demo",
            version: "1.0.0",
            signingStatus: .notInstalled,
            installationStatus: .notInstalled
        )
        await repo.saveApp(app)

        let reloaded = ManagedAppRepository(storageURL: storageURL)
        let loaded = await reloaded.loadApps()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.bundleIdentifier, "com.example.demo")

        await reloaded.removeApp(id: "com.example.demo")
        let afterDelete = await reloaded.loadApps()
        XCTAssertTrue(afterDelete.isEmpty)
    }
}
