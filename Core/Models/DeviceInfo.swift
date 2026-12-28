import Foundation

/// Verified local device and app runtime information.
public struct DeviceInfo: Equatable, Sendable {
    public let modelIdentifier: String
    public let systemName: String
    public let systemVersion: String
    public let architecture: String
    public let availableStorageBytes: Int64?
    public let appVersion: String
    public let appBuild: String
    public let bundleIdentifier: String

    public init(
        modelIdentifier: String,
        systemName: String,
        systemVersion: String,
        architecture: String,
        availableStorageBytes: Int64?,
        appVersion: String,
        appBuild: String,
        bundleIdentifier: String
    ) {
        self.modelIdentifier = modelIdentifier
        self.systemName = systemName
        self.systemVersion = systemVersion
        self.architecture = architecture
        self.availableStorageBytes = availableStorageBytes
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.bundleIdentifier = bundleIdentifier
    }

    public var formattedAvailableStorage: String {
        guard let bytes = availableStorageBytes else { return "Unavailable" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
