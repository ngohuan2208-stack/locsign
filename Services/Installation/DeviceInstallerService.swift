import Foundation

/// Phase 1 device installer abstraction.
/// Direct access to lockdownd / installation_proxy is not available inside the
/// standard iOS app sandbox. Real transport integration is planned for Phase 5.
public final class DeviceInstallerService: DeviceInstalling, Sendable {
    public init() {}

    public func checkServiceAvailability() async -> Result<Void, LocSignError> {
        .failure(
            .sandboxRestricted(
                capability: "installation_proxy / lockdownd",
                detail: "Standard sandboxed iOS apps cannot directly access device installation daemons. Transport evaluation is planned for Phase 5."
            )
        )
    }

    public func installApplication(
        at signedIPAURL: URL,
        progress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        throw LocSignError.notImplemented(
            feature: "On-device IPA installation",
            plannedPhase: "Phase 5"
        )
    }

    public func removeApplication(bundleIdentifier: String) async throws {
        throw LocSignError.sandboxRestricted(
            capability: "Application removal",
            detail: "Removing other applications requires privileged installation_proxy access not available in the standard iOS sandbox."
        )
    }
}
