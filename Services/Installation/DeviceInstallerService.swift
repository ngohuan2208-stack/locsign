import Foundation

/// Phase 1 device installer abstraction.
/// Direct access to lockdownd / installation_proxy is not available inside the
/// standard iOS app sandbox. Real transport integration is planned for Phase 5.
public final class DeviceInstallerService: DeviceInstalling, Sendable {
    public init() {}

    public func checkServiceAvailability() async -> Result<Void, LocSignError> {
        guard IDevicePairingHostBridge.isLinked else {
            return .failure(
                .installationServiceUnavailable(
                    reason: "IDevice.xcframework is not linked in this build."
                )
            )
        }
        let keychain = KeychainStore()
        if let rp = try? keychain.data(forKey: RemotePairingHostService.rpPairingKeychainKey), !rp.isEmpty {
            return .success(())
        }
        return .failure(
            .installationServiceUnavailable(
                reason: "Pair this device first in Pairing Center so LocSign can open the RemotePairing tunnel (idevice v0.1.68)."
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
