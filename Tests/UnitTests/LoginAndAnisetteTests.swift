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

    func testDefaultAnisettePresetsAndNormalization() throws {
        XCTAssertEqual(AnisetteService.defaultPresets.count, 7)
        XCTAssertEqual(AnisetteService.defaultPresets.first?.baseURL.absoluteString, "https://ani.sidestore.io")

        let normalized = try AnisetteService.normalizeEndpointURL("  https://ani.sidestore.io///  ")
        XCTAssertEqual(normalized.absoluteString, "https://ani.sidestore.io")

        XCTAssertThrowsError(try AnisetteService.normalizeEndpointURL("http://ani.sidestore.io"))
    }

    func testAnisettePersistenceAndHealthCheck() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let storageURL = tempDir.appendingPathComponent("anisette.json")
        let suiteName = "com.wstudio.locsign.tests.anisette.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let client = SecureHTTPClient(maxResponseBytes: 1024 * 1024, timeoutInterval: 5, session: session)
        let logger = DiagnosticLogger()

        let service = AnisetteService(logger: logger, httpClient: client, storageURL: storageURL, defaults: defaults)
        let endpoint = AnisetteEndpoint(name: "Test Server", baseURL: URL(string: "https://anisette.example.com")!)
        try await service.addEndpoint(endpoint)

        // Verify persistence across new instance
        let reloaded = AnisetteService(logger: logger, httpClient: client, storageURL: storageURL, defaults: defaults)
        let loadedEndpoints = await reloaded.configuredEndpoints()
        XCTAssertEqual(loadedEndpoints.count, 1)
        XCTAssertEqual(loadedEndpoints.first?.name, "Test Server")

        // Verify healthy 200 response with valid Anisette v3 JSON
        let validJSON = """
        {
          "X-Apple-I-MD-M": "mid",
          "X-Apple-I-MD": "otp",
          "X-Apple-I-MD-RINFO": "17106176",
          "X-Mme-Device-Id": "dev-id",
          "X-Apple-I-MD-LU": "lu-id",
          "X-MMe-Client-Info": "<CustomClient/1>"
        }
        """
        MockURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(validJSON.utf8))
        }
        let okStatus = await reloaded.checkHealth(of: endpoint)
        XCTAssertTrue(okStatus.isReachable)
        XCTAssertNotNil(okStatus.latencyMilliseconds)

        // Verify HTTP 200 missing required v3 fields is treated as invalid
        MockURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data("{\"ok\":true}".utf8))
        }
        let missingFieldsStatus = await reloaded.checkHealth(of: endpoint)
        XCTAssertFalse(missingFieldsStatus.isReachable)

        // Verify non-2xx response
        MockURLProtocol.handler = { req in
            let res = HTTPURLResponse(url: req.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (res, Data())
        }
        let failStatus = await reloaded.checkHealth(of: endpoint)
        XCTAssertFalse(failStatus.isReachable)
        XCTAssertTrue(failStatus.message.contains("503"))

        // Verify auto-fallback succeeds on second server when primary fails
        MockURLProtocol.handler = { req in
            if req.url?.host == "anisette.example.com" {
                let res = HTTPURLResponse(url: req.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
                return (res, Data())
            }
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(validJSON.utf8))
        }
        let resolution = try await reloaded.fetchAnisetteDataWithFallback(preferred: endpoint)
        XCTAssertTrue(resolution.usedFallback)
        XCTAssertEqual(resolution.data.clientInfo, "<CustomClient/1>")
        XCTAssertEqual(resolution.endpoint.baseURL.absoluteString, "https://ani.sidestore.io")

        // Verify opting out of presets throws anisetteUnavailable when none configured
        try await reloaded.removeEndpoint(id: endpoint.id)
        await reloaded.setUsesPresetsWhenUnconfigured(false)
        do {
            _ = try await reloaded.fetchAnisetteDataWithFallback()
            XCTFail("Expected anisetteUnavailable when presets disabled and no endpoint configured")
        } catch let error as LocSignError {
            guard case .anisetteUnavailable = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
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
