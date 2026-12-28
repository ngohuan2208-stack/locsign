import Foundation

/// Persists and fetches AltStore-compatible JSON source repositories safely.
public actor SourceRepositoryService: SourceRepositoryManaging {
    private let httpClient: SecureHTTPClient
    private let storageURL: URL
    private let logger: DiagnosticLogging
    private var cachedSources: [AppSource] = []
    private var hasLoaded = false

    public init(
        httpClient: SecureHTTPClient = SecureHTTPClient(maxResponseBytes: 5 * 1024 * 1024),
        logger: DiagnosticLogging
    ) {
        self.httpClient = httpClient
        self.logger = logger
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.storageURL = appSupport.appendingPathComponent("LocSign/sources.json")
    }

    public func loadSources() async -> [AppSource] {
        if hasLoaded {
            return cachedSources
        }
        hasLoaded = true
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder.locSignISO8601.decode([AppSource].self, from: data) else {
            cachedSources = []
            return []
        }
        cachedSources = decoded
        return cachedSources
    }

    public func addSource(from url: URL) async throws -> AppSource {
        let validatedURL = try URLValidator.validateRemoteURL(url, allowHTTP: false)
        let data = try await httpClient.fetchData(from: validatedURL)
        let source = try decodeSourceJSON(data, sourceURL: validatedURL)

        var sources = await loadSources()
        sources.removeAll { $0.id == source.id }
        sources.append(source)
        cachedSources = sources
        try persist(sources)
        await logger.log(level: .info, category: "Sources", message: "Added source '\(source.name)' (\(source.apps.count) apps).")
        return source
    }

    public func refreshSource(_ source: AppSource) async throws -> AppSource {
        guard let url = source.sourceURL else {
            throw LocSignError.invalidURL("Source has no remote URL.")
        }
        return try await addSource(from: url)
    }

    public func removeSource(id: String) async throws {
        var sources = await loadSources()
        sources.removeAll { $0.id == id }
        cachedSources = sources
        try persist(sources)
        await logger.log(level: .info, category: "Sources", message: "Removed source '\(id)'.")
    }

    private func decodeSourceJSON(_ data: Data, sourceURL: URL) throws -> AppSource {
        struct RawSource: Decodable {
            let name: String
            let identifier: String?
            let subtitle: String?
            let description: String?
            let iconURL: String?
            let headerURL: String?
            let website: String?
            let tintColor: String?
            let apps: [SourceAppEntry]?
        }

        do {
            let raw = try JSONDecoder().decode(RawSource.self, from: data)
            let trimmedName = raw.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else {
                throw LocSignError.sourceDecodingFailed(reason: "Source name is empty.")
            }
            return AppSource(
                name: trimmedName,
                identifier: raw.identifier,
                subtitle: raw.subtitle,
                description: raw.description,
                iconURL: raw.iconURL,
                headerURL: raw.headerURL,
                website: raw.website,
                tintColor: raw.tintColor,
                sourceURL: sourceURL,
                apps: raw.apps ?? [],
                lastUpdated: Date()
            )
        } catch let error as LocSignError {
            throw error
        } catch {
            throw LocSignError.sourceDecodingFailed(reason: error.localizedDescription)
        }
    }

    private func persist(_ sources: [AppSource]) throws {
        let directory = storageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder.locSignISO8601.encode(sources)
        try data.write(to: storageURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

private extension JSONDecoder {
    static var locSignISO8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension JSONEncoder {
    static var locSignISO8601: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}
