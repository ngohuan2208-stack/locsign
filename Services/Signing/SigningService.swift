import Foundation

/// Phase 1 signing service abstraction.
/// Real on-device code signing (e.g. evaluating AltSign compatibility) is planned for Phase 4.
public final class SigningService: SigningEngine, EntitlementManaging, BundleIdentifierManaging, CodeSignatureVerifying, Sendable {
    private let restrictedEntitlementPrefixes = [
        "com.apple.developer.icloud-",
        "com.apple.developer.associated-domains",
        "com.apple.developer.networking.vpn",
        "com.apple.developer.siri",
        "aps-environment",
        "com.apple.security.application-groups"
    ]

    public init() {}

    public func inspectSigningRequirements(for metadata: IPAMetadata) async throws -> SigningRequirementsReport {
        let warnings = analyzeEntitlements(metadata.entitlements)
        return SigningRequirementsReport(
            bundleIdentifier: metadata.bundleIdentifier,
            requiredEntitlements: Array(metadata.entitlements.keys).sorted(),
            warnings: warnings,
            canSignOnDeviceNow: false
        )
    }

    public func prepareSigningAssets() async throws {
        throw LocSignError.notImplemented(feature: "Signing asset preparation", plannedPhase: "Phase 4")
    }

    public func signApplication(at workingURL: URL, metadata: IPAMetadata, overrideBundleID: String?) async throws -> URL {
        throw LocSignError.notImplemented(feature: "Local on-device code signing", plannedPhase: "Phase 4")
    }

    public func verifySignature(at appURL: URL) async throws -> Bool {
        try await verify(bundleURL: appURL)
    }

    public func verify(bundleURL: URL) async throws -> Bool {
        throw LocSignError.notImplemented(feature: "Code signature verification", plannedPhase: "Phase 4")
    }

    public func analyzeEntitlements(_ entitlements: [String: String]) -> [String] {
        var warnings: [String] = []
        for key in entitlements.keys.sorted() {
            if restrictedEntitlementPrefixes.contains(where: { key.hasPrefix($0) }) {
                warnings.append("Entitlement '\(key)' may be unavailable or restricted on free developer accounts.")
            }
        }
        return warnings
    }

    public func validateBundleIdentifier(_ identifier: String) -> Bool {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.contains(".") else { return false }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        return parts.allSatisfy { part in
            !part.isEmpty && part.unicodeScalars.allSatisfy { allowed.contains($0) }
        }
    }
}
