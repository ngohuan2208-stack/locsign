import Foundation

/// GitHub Release asset metadata for VYNEX (`ngohuan2208-stack/VYNEX`).
public struct VynexReleaseAsset: Identifiable, Codable, Equatable, Sendable {
    public let name: String
    public let size: Int64
    public let downloadURL: URL

    public var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name
        case size
        case downloadURL = "browser_download_url"
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

/// Latest GitHub Release metadata for VYNEX.
public struct VynexReleaseInfo: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String
    public let body: String?
    public let publishedAt: String?
    public let htmlURL: URL
    public let assets: [VynexReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case publishedAt = "published_at"
        case htmlURL = "html_url"
        case assets
    }

    public var ipaAssets: [VynexReleaseAsset] {
        assets.filter { $0.name.lowercased().hasSuffix(".ipa") }
    }
}

/// Fetches the latest real release of `ngohuan2208-stack/VYNEX` from GitHub API
/// and downloads the selected HTTPS `.ipa` asset safely with size guards.
public actor VynexIntegrationService {
    public static let repositoryOwner = "ngohuan2208-stack"
    public static let repositoryName = "VYNEX"
    public static let latestReleaseEndpoint = "https://api.github.com/repos/ngohuan2208-stack/VYNEX/releases/latest"
    public static let maxIPASizeBytes: Int64 = 250 * 1024 * 1024 // 250 MB safety cap

    private let session: URLSession

    public init(timeout: TimeInterval = 20) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = 120
        config.httpAdditionalHeaders = [
            "Accept": "application/vnd.github+json",
            "User-Agent": "LocSign-iOS"
        ]
        self.session = URLSession(configuration: config)
    }

    public func fetchLatestRelease() async throws -> VynexReleaseInfo {
        let url = try URLValidator.validateRemoteURL(Self.latestReleaseEndpoint, allowHTTP: false)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw LocSignError.downloadFailed(statusCode: nil, reason: "Non-HTTP response from GitHub Releases API.")
        }
        guard (200...299).contains(http.statusCode) else {
            throw LocSignError.downloadFailed(statusCode: http.statusCode, reason: "GitHub API returned HTTP \(http.statusCode) for VYNEX.")
        }
        let decoder = JSONDecoder()
        return try decoder.decode(VynexReleaseInfo.self, from: data)
    }

    /// Downloads the HTTPS `.ipa` asset from GitHub Releases into the app's Caches directory.
    /// Never executes the binary and strictly enforces HTTPS + size limit.
    public func downloadIPA(asset: VynexReleaseAsset) async throws -> URL {
        let validatedURL = try URLValidator.validateRemoteURL(asset.downloadURL.absoluteString, allowHTTP: false)
        guard asset.name.lowercased().hasSuffix(".ipa") else {
            throw LocSignError.invalidArchive(reason: "Selected VYNEX asset is not an .ipa file.")
        }
        guard asset.size <= Self.maxIPASizeBytes else {
            throw LocSignError.fileTooLarge(bytes: asset.size, limitBytes: Self.maxIPASizeBytes)
        }

        let (tempURL, response) = try await session.download(from: validatedURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode
            throw LocSignError.downloadFailed(statusCode: status, reason: "Failed to download VYNEX IPA.")
        }

        let cachesDir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let safeName = asset.name.replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "..", with: "_")
        let destDir = cachesDir.appendingPathComponent("VYNEXDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
        let destinationURL = destDir.appendingPathComponent(safeName)

        let attrs = try FileManager.default.attributesOfItem(atPath: tempURL.path)
        let actualSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        guard actualSize > 0, actualSize <= Self.maxIPASizeBytes else {
            try? FileManager.default.removeItem(at: tempURL)
            throw LocSignError.fileTooLarge(bytes: actualSize, limitBytes: Self.maxIPASizeBytes)
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.moveItem(at: tempURL, to: destinationURL)
        return destinationURL
    }
}
