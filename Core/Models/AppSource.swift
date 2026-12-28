import Foundation

/// AltStore-compatible JSON source repository definition.
public struct AppSource: Identifiable, Codable, Equatable, Sendable {
    public var id: String { identifier ?? sourceURL?.absoluteString ?? name }
    public let name: String
    public let identifier: String?
    public let subtitle: String?
    public let description: String?
    public let iconURL: String?
    public let headerURL: String?
    public let website: String?
    public let tintColor: String?
    public let sourceURL: URL?
    public let apps: [SourceAppEntry]
    public let lastUpdated: Date?

    public init(
        name: String,
        identifier: String? = nil,
        subtitle: String? = nil,
        description: String? = nil,
        iconURL: String? = nil,
        headerURL: String? = nil,
        website: String? = nil,
        tintColor: String? = nil,
        sourceURL: URL? = nil,
        apps: [SourceAppEntry] = [],
        lastUpdated: Date? = nil
    ) {
        self.name = name
        self.identifier = identifier
        self.subtitle = subtitle
        self.description = description
        self.iconURL = iconURL
        self.headerURL = headerURL
        self.website = website
        self.tintColor = tintColor
        self.sourceURL = sourceURL
        self.apps = apps
        self.lastUpdated = lastUpdated
    }
}

/// Application entry inside an AltStore-compatible source JSON feed.
public struct SourceAppEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: String { bundleIdentifier }
    public let name: String
    public let bundleIdentifier: String
    public let developerName: String?
    public let subtitle: String?
    public let localizedDescription: String?
    public let iconURL: String?
    public let version: String?
    public let versionDate: String?
    public let versionDescription: String?
    public let downloadURL: String?
    public let size: Int64?
    public let sha256: String?
    public let versions: [SourceAppVersion]?

    public init(
        name: String,
        bundleIdentifier: String,
        developerName: String? = nil,
        subtitle: String? = nil,
        localizedDescription: String? = nil,
        iconURL: String? = nil,
        version: String? = nil,
        versionDate: String? = nil,
        versionDescription: String? = nil,
        downloadURL: String? = nil,
        size: Int64? = nil,
        sha256: String? = nil,
        versions: [SourceAppVersion]? = nil
    ) {
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.developerName = developerName
        self.subtitle = subtitle
        self.localizedDescription = localizedDescription
        self.iconURL = iconURL
        self.version = version
        self.versionDate = versionDate
        self.versionDescription = versionDescription
        self.downloadURL = downloadURL
        self.size = size
        self.sha256 = sha256
        self.versions = versions
    }
}

/// Individual release entry inside a source app's `versions` array.
public struct SourceAppVersion: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(version)-\(date ?? "")" }
    public let version: String
    public let date: String?
    public let localizedDescription: String?
    public let downloadURL: String?
    public let size: Int64?
    public let minOSVersion: String?
    public let sha256: String?

    public init(
        version: String,
        date: String? = nil,
        localizedDescription: String? = nil,
        downloadURL: String? = nil,
        size: Int64? = nil,
        minOSVersion: String? = nil,
        sha256: String? = nil
    ) {
        self.version = version
        self.date = date
        self.localizedDescription = localizedDescription
        self.downloadURL = downloadURL
        self.size = size
        self.minOSVersion = minOSVersion
        self.sha256 = sha256
    }
}
