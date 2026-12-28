import Foundation

// MARK: - IPA Processing

public protocol IPAProcessing: Sendable {
    func validateArchive(at url: URL, maxSizeBytes: Int64) async throws
    func inspectIPA(at url: URL) async throws -> IPAMetadata
    func analyzeIPA(at url: URL) async throws -> IPAInspectionReport
}

// MARK: - Authentication & Anisette

public protocol AppleAccountProvider: Sendable {
    func currentAuthenticationState() async -> AuthenticationState
    func signIn(appleID: String, password: String) async throws -> AuthenticationState
    func signOut() async throws
}

public protocol TwoFactorAuthenticationProvider: Sendable {
    func submitVerificationCode(_ code: String) async throws -> AuthenticationState
    func requestResendCode() async throws
}

public protocol AnisetteProvider: Sendable {
    func fetchAnisetteData(from endpoint: AnisetteEndpoint) async throws -> AnisetteData
}

public protocol AnisetteServerProvider: Sendable {
    func configuredEndpoints() async -> [AnisetteEndpoint]
    func addEndpoint(_ endpoint: AnisetteEndpoint) async throws
    func removeEndpoint(id: UUID) async throws
    func checkHealth(of endpoint: AnisetteEndpoint) async -> AnisetteHealthStatus
}

// MARK: - Signing & Provisioning

public protocol SigningEngine: Sendable {
    func inspectSigningRequirements(for metadata: IPAMetadata) async throws -> SigningRequirementsReport
    func prepareSigningAssets() async throws
    func signApplication(at workingURL: URL, metadata: IPAMetadata, overrideBundleID: String?) async throws -> URL
    func verifySignature(at appURL: URL) async throws -> Bool
}

public protocol CertificateManaging: Sendable {
    func listCertificates() async -> [SigningCertificateInfo]
}

public protocol ProvisioningManaging: Sendable {
    func listProfiles() async -> [ProvisioningProfileInfo]
}

public protocol EntitlementManaging: Sendable {
    func analyzeEntitlements(_ entitlements: [String: String]) -> [String]
}

public protocol BundleIdentifierManaging: Sendable {
    func validateBundleIdentifier(_ identifier: String) -> Bool
}

public protocol CodeSignatureVerifying: Sendable {
    func verify(bundleURL: URL) async throws -> Bool
}

// MARK: - Installation & Pairing

public protocol PairingManaging: Sendable {
    func currentPairingStatus() async -> PairingStatus
    func importPairingFile(from url: URL) async throws -> PairingStatus
    func validateCurrentPairing() async throws -> PairingStatus
}

public protocol DeviceInstalling: Sendable {
    func checkServiceAvailability() async -> Result<Void, LocSignError>
    func installApplication(
        at signedIPAURL: URL,
        progress: @escaping @Sendable (Double, String) -> Void
    ) async throws
    func removeApplication(bundleIdentifier: String) async throws
}

// MARK: - Sources & Networking

public protocol SourceRepositoryManaging: Sendable {
    func loadSources() async -> [AppSource]
    func addSource(from url: URL) async throws -> AppSource
    func refreshSource(_ source: AppSource) async throws -> AppSource
    func removeSource(id: String) async throws
}

public protocol ManagedAppRepositoryManaging: Sendable {
    func loadApps() async -> [ManagedApp]
    func saveApp(_ app: ManagedApp) async
    func removeApp(id: String) async
}

// MARK: - Storage & Diagnostics

public protocol KeychainStoring: Sendable {
    func setData(_ data: Data, forKey key: String) throws
    func data(forKey key: String) throws -> Data?
    func deleteValue(forKey key: String) throws
}

public protocol DiagnosticLogging: Sendable {
    func log(level: DiagnosticLevel, category: String, message: String) async
    func recentEntries(limit: Int) async -> [DiagnosticEntry]
    func clear() async
}
