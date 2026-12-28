import Foundation

/// Reports which native C/Rust subsystems are actually compiled & linked into this LocSign build.
public struct NativeCapabilitiesReport: Equatable, Sendable {
    public let hasIDeviceXCFramework: Bool
    public let hasCSRPCore: Bool
    public let ideviceVersion: String
    public let licenseSummary: String

    public static func current() -> NativeCapabilitiesReport {
        NativeCapabilitiesReport(
            hasIDeviceXCFramework: IDevicePairingHostBridge.isLinked,
            hasCSRPCore: true,
            ideviceVersion: IDevicePairingHostBridge.isLinked ? "v0.1.68" : "Not linked",
            licenseSummary: "jkcoxson/idevice (MIT) • C SRP-6a Core • CommonCrypto"
        )
    }
}
