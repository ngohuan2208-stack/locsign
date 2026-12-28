import Foundation

/// Phase 1 placeholder for Apple ID authentication.
/// Credentials are never hardcoded, logged, or mocked.
public actor AppleAccountService: AppleAccountProvider, TwoFactorAuthenticationProvider {
    private let keychain: KeychainStoring
    private let logger: DiagnosticLogging

    public init(keychain: KeychainStoring, logger: DiagnosticLogging) {
        self.keychain = keychain
        self.logger = logger
    }

    public func currentAuthenticationState() async -> AuthenticationState {
        .signedOut
    }

    public func signIn(appleID: String, password: String) async throws -> AuthenticationState {
        await logger.log(level: .warning, category: "Auth", message: "Apple ID sign-in requested before Phase 3 integration.")
        throw LocSignError.notImplemented(
            feature: "Apple ID authentication",
            plannedPhase: "Phase 3"
        )
    }

    public func signOut() async throws {
        try keychain.deleteValue(forKey: "apple_account_session")
        await logger.log(level: .info, category: "Auth", message: "Cleared stored authentication session.")
    }

    public func submitVerificationCode(_ code: String) async throws -> AuthenticationState {
        throw LocSignError.notImplemented(
            feature: "Two-factor verification",
            plannedPhase: "Phase 3"
        )
    }

    public func requestResendCode() async throws {
        throw LocSignError.notImplemented(
            feature: "Two-factor code resend",
            plannedPhase: "Phase 3"
        )
    }
}
