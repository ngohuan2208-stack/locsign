import Foundation

/// Parsed metadata extracted from an IPA archive without modifying the source file.
public struct IPAMetadata: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let sourceURL: URL
    public let fileSizeBytes: Int64
    public let appName: String
    public let bundleIdentifier: String
    public let version: String
    public let buildNumber: String?
    public let minimumOSVersion: String?
    public let architectures: [String]
    public let embeddedFrameworks: [String]
    public let dynamicLibraries: [String]
    public let appExtensions: [String]
    public let entitlements: [String: String]
    public let hasEmbeddedProvisioningProfile: Bool
    public let provisioningExpirationDate: Date?

    public init(
        id: UUID = UUID(),
        sourceURL: URL,
        fileSizeBytes: Int64,
        appName: String,
        bundleIdentifier: String,
        version: String,
        buildNumber: String? = nil,
        minimumOSVersion: String? = nil,
        architectures: [String] = [],
        embeddedFrameworks: [String] = [],
        dynamicLibraries: [String] = [],
        appExtensions: [String] = [],
        entitlements: [String: String] = [:],
        hasEmbeddedProvisioningProfile: Bool = false,
        provisioningExpirationDate: Date? = nil
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.fileSizeBytes = fileSizeBytes
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.buildNumber = buildNumber
        self.minimumOSVersion = minimumOSVersion
        self.architectures = architectures
        self.embeddedFrameworks = embeddedFrameworks
        self.dynamicLibraries = dynamicLibraries
        self.appExtensions = appExtensions
        self.entitlements = entitlements
        self.hasEmbeddedProvisioningProfile = hasEmbeddedProvisioningProfile
        self.provisioningExpirationDate = provisioningExpirationDate
    }
}
