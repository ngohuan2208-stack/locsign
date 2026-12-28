import XCTest
@testable import LocSign

private final class InMemoryKeychain: KeychainStoring, @unchecked Sendable {
    private var store: [String: Data] = [:]
    func setData(_ data: Data, forKey key: String) throws { store[key] = data }
    func data(forKey key: String) throws -> Data? { store[key] }
    func deleteValue(forKey key: String) throws { store.removeValue(forKey: key) }
}

private final class AnisetteMockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.handler else {
            return client?.urlProtocol(self, didFailWithError: URLError(.badURL)) ?? ()
        }
        do {
            let (res, data) = try handler(request)
            client?.urlProtocol(self, didReceive: res, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

final class PairingAndAnisetteV3Tests: XCTestCase {
    func testPairingPlistParsingValidationAndClear() async throws {
        let suiteName = "com.wstudio.locsign.tests.pairing.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let keychain = InMemoryKeychain()
        let logger = DiagnosticLogger()
        let service = PairingService(keychain: keychain, logger: logger, defaults: defaults)

        let initial = await service.currentPairingStatus()
        XCTAssertFalse(initial.isImported)
        XCTAssertFalse(initial.isValid)

        let plistDict: [String: Any] = [
            "HostID": "12345678-ABCD-EF01-2345-6789ABCDEF01",
            "UDID": "00008130-0011223344556677",
            "SystemBUID": "SYSTEM-BUID-VALUE",
            "DeviceCertificate": Data([0x01, 0x02, 0x03]),
            "HostCertificate": Data([0x04, 0x05, 0x06]),
            "RootCertificate": Data([0x07, 0x08, 0x09])
        ]
        let plistData = try PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
        let imported = try await service.importPairingData(plistData)
        XCTAssertTrue(imported.isImported)
        XCTAssertTrue(imported.isValid)

        let summary = await service.currentSummary()
        XCTAssertEqual(summary?.isStructurallyValid, true)
        // Verify identifier is masked (never exposed raw)
        XCTAssertEqual(summary?.maskedHostID, "1234••••EF01")
        XCTAssertEqual(summary?.maskedUDID, "0000••••6677")

        try await service.clearPairing()
        let cleared = await service.currentPairingStatus()
        XCTAssertFalse(cleared.isImported)
    }

    func testPairingRejectsIncompletePlist() async throws {
        let keychain = InMemoryKeychain()
        let service = PairingService(keychain: keychain)
        let incomplete = try PropertyListSerialization.data(fromPropertyList: ["HostID": "ONLY_HOST"], format: .xml, options: 0)
        do {
            _ = try await service.importPairingData(incomplete)
            XCTFail("Incomplete pairing plist must be rejected")
        } catch let error as LocSignError {
            guard case .invalidPairingRecord = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testAnisetteV3JSONParsing() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AnisetteMockURLProtocol.self]
        let client = SecureHTTPClient(maxResponseBytes: 1024 * 1024, timeoutInterval: 5, session: URLSession(configuration: config))
        let service = AnisetteService(logger: DiagnosticLogger(), httpClient: client)
        let endpoint = AnisetteEndpoint(name: "Mock v3", baseURL: URL(string: "https://anisette.example.com")!)

        AnisetteMockURLProtocol.handler = { req in
            let body = """
            {
              "X-Apple-I-MD-M": "mock-machine-id",
              "X-Apple-I-MD": "mock-otp",
              "X-Apple-I-MD-RINFO": "17106176",
              "X-Mme-Device-Id": "mock-device-id",
              "X-Apple-I-MD-LU": "mock-local-user"
            }
            """
            let res = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (res, Data(body.utf8))
        }

        let data = try await service.fetchAnisetteData(from: endpoint)
        XCTAssertEqual(data.machineID, "mock-machine-id")
        XCTAssertEqual(data.oneTimePassword, "mock-otp")
        XCTAssertTrue(data.redactedSummary.contains("REDACTED"))
    }

    func testOSPairingModeDetection() {
        let ios26 = PairingService.currentOSPairingMode(majorVersion: 26)
        XCTAssertFalse(ios26.isAutoPairingEligible)
        XCTAssertEqual(ios26, .manualFileRequired(majorVersion: 26))

        let ios27 = PairingService.currentOSPairingMode(majorVersion: 27)
        XCTAssertTrue(ios27.isAutoPairingEligible)
        XCTAssertEqual(ios27, .autoPairingEligible(majorVersion: 27))
    }
}
