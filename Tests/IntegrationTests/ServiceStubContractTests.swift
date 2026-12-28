import XCTest
@testable import LocSign

final class ServiceStubContractTests: XCTestCase {
    func testUnimplementedServicesFailExplicitly() async {
        let logger = DiagnosticLogger()
        let keychain = KeychainStore(service: "com.wstudio.locsign.tests.keychain")
        let auth = AppleAccountService(keychain: keychain, logger: logger)
        let anisette = AnisetteService(logger: logger)
        let pairing = PairingService()
        let installer = DeviceInstallerService()

        let authState = await auth.currentAuthenticationState()
        XCTAssertEqual(authState, .signedOut)

        do {
            _ = try await auth.signIn(appleID: "user@example.com", password: "redacted")
            XCTFail("Auth signIn must require a configured Anisette endpoint")
        } catch let error as LocSignError {
            guard case .anisetteUnavailable = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }

        let endpoints = await anisette.configuredEndpoints()
        XCTAssertTrue(endpoints.isEmpty)

        let pairingStatus = await pairing.currentPairingStatus()
        XCTAssertFalse(pairingStatus.isImported)
        XCTAssertFalse(pairingStatus.isValid)

        let availability = await installer.checkServiceAvailability()
        switch availability {
        case .success:
            XCTFail("Installer must not claim sandboxed daemon access is available in Phase 1")
        case let .failure(error):
            guard case .sandboxRestricted = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testDiagnosticLoggerRedactsBeforeStoring() async {
        let logger = DiagnosticLogger()
        await logger.log(level: .info, category: "Auth", message: "password=12345")
        let entries = await logger.recentEntries(limit: 10)
        XCTAssertEqual(entries.count, 1)
        XCTAssertFalse(entries[0].message.contains("12345"))
        XCTAssertTrue(entries[0].message.contains("REDACTED"))
    }
}
