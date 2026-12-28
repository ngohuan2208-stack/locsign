import Foundation

/// Real Apple ID authentication service backed by:
/// - User-configured HTTPS Anisette v3 server (`AnisetteProvider & AnisetteServerProvider`)
/// - Pure-Swift GrandSlam (GSA) SRP-6a client (`GSASRPClient`)
/// - Encrypted iOS Keychain session storage (`KeychainStoring`)
///
/// Never hardcodes credentials, never logs passwords/OTP/tokens/headers, and never fakes success.
public actor AppleAccountService: AppleAccountProvider, TwoFactorAuthenticationProvider {
    private static let sessionKeychainKey = "apple_account_session"

    private let keychain: KeychainStoring
    private let logger: DiagnosticLogging
    private let anisetteService: (AnisetteProvider & AnisetteServerProvider)?
    private let gsaClient: GSASRPClient

    private var pendingTwoFactorSession: GSAAuthSession?
    private var pendingAnisette: AnisetteData?

    public init(
        keychain: KeychainStoring,
        logger: DiagnosticLogging,
        anisetteService: (AnisetteProvider & AnisetteServerProvider)? = nil,
        gsaClient: GSASRPClient = GSASRPClient()
    ) {
        self.keychain = keychain
        self.logger = logger
        self.anisetteService = anisetteService
        self.gsaClient = gsaClient
    }

    public func currentAuthenticationState() async -> AuthenticationState {
        if pendingTwoFactorSession != nil {
            return .awaitingTwoFactor
        }
        guard let data = try? keychain.data(forKey: Self.sessionKeychainKey),
              let session = try? JSONDecoder().decode(GSAAuthSession.self, from: data),
              !session.appleID.isEmpty,
              !session.idmsToken.isEmpty else {
            return .signedOut
        }
        return .signedIn(accountIdentifier: session.appleID)
    }

    public func currentSession() async -> GSAAuthSession? {
        guard let data = try? keychain.data(forKey: Self.sessionKeychainKey),
              let session = try? JSONDecoder().decode(GSAAuthSession.self, from: data) else {
            return nil
        }
        return session
    }

    public func signIn(appleID: String, password: String) async throws -> AuthenticationState {
        let trimmedEmail = appleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, trimmedEmail.contains("@"), !password.isEmpty else {
            throw LocSignError.authenticationFailed(reason: "Enter a valid Apple ID email and password.")
        }

        guard let anisetteService else {
            throw LocSignError.anisetteUnavailable(
                endpoint: "Not configured",
                reason: "Configure a trusted HTTPS Anisette v3 server before signing in."
            )
        }

        let anisetteData: AnisetteData
        if let concreteAnisette = anisetteService as? AnisetteService {
            let resolution = try await concreteAnisette.fetchAnisetteDataWithFallback()
            anisetteData = resolution.data
            let fallbackNote = resolution.usedFallback ? " (via fallback)" : ""
            await logger.log(
                level: .info,
                category: "Auth",
                message: "Starting GSA SRP-6a authentication via Anisette '\(resolution.endpoint.name)'\(fallbackNote)."
            )
        } else {
            let endpoints = await anisetteService.configuredEndpoints().filter(\.isEnabled)
            guard let endpoint = endpoints.first else {
                throw LocSignError.anisetteUnavailable(
                    endpoint: "None",
                    reason: "No Anisette v3 HTTPS server is configured. Open 'Anisette Server' above to add one."
                )
            }
            await logger.log(level: .info, category: "Auth", message: "Starting GSA SRP-6a authentication via Anisette '\(endpoint.name)'.")
            anisetteData = try await anisetteService.fetchAnisetteData(from: endpoint)
        }

        let result = try await gsaClient.authenticate(
            appleID: trimmedEmail,
            password: password,
            anisette: anisetteData
        )

        switch result {
        case let .authenticated(session):
            try saveSession(session)
            pendingTwoFactorSession = nil
            pendingAnisette = nil
            await logger.log(level: .info, category: "Auth", message: "GSA SRP-6a sign-in succeeded. Session saved to Keychain.")
            return .signedIn(accountIdentifier: session.appleID)

        case let .twoFactorRequired(pending, anisette):
            pendingTwoFactorSession = pending
            pendingAnisette = anisette
            await logger.log(level: .info, category: "Auth", message: "Apple requested two-factor verification.")
            return .awaitingTwoFactor
        }
    }

    public func submitVerificationCode(_ code: String) async throws -> AuthenticationState {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 6, trimmed.allSatisfy(\.isNumber) else {
            throw LocSignError.authenticationFailed(reason: "Enter the 6-digit numeric verification code.")
        }
        guard let pending = pendingTwoFactorSession, let anisette = pendingAnisette else {
            throw LocSignError.authenticationRequired
        }

        let verified = try await gsaClient.submitTwoFactorCode(
            trimmed,
            pendingSession: pending,
            anisette: anisette
        )
        try saveSession(verified)
        pendingTwoFactorSession = nil
        pendingAnisette = nil
        await logger.log(level: .info, category: "Auth", message: "Two-factor verification completed. Session saved to Keychain.")
        return .signedIn(accountIdentifier: verified.appleID)
    }

    public func requestResendCode() async throws {
        guard let pending = pendingTwoFactorSession, let anisette = pendingAnisette else {
            throw LocSignError.authenticationRequired
        }
        try await gsaClient.resendTwoFactorCode(pendingSession: pending, anisette: anisette)
        await logger.log(level: .info, category: "Auth", message: "Requested new two-factor verification code.")
    }

    public func signOut() async throws {
        pendingTwoFactorSession = nil
        pendingAnisette = nil
        try keychain.deleteValue(forKey: Self.sessionKeychainKey)
        await logger.log(level: .info, category: "Auth", message: "Cleared stored authentication session from Keychain.")
    }

    private func saveSession(_ session: GSAAuthSession) throws {
        let data = try JSONEncoder().encode(session)
        try keychain.setData(data, forKey: Self.sessionKeychainKey)
    }
}
