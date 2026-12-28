import Foundation

/// Secure HTTPS-only networking helper enforcing TLS verification and response size limits.
public final class SecureHTTPClient: Sendable {
    public let maxResponseBytes: Int64
    private let session: URLSession

    public init(
        maxResponseBytes: Int64 = 10 * 1024 * 1024,
        timeoutInterval: TimeInterval = 20,
        session: URLSession? = nil
    ) {
        self.maxResponseBytes = maxResponseBytes
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = timeoutInterval
            config.timeoutIntervalForResource = timeoutInterval * 2
            config.httpCookieAcceptPolicy = .never
            config.urlCache = nil
            self.session = URLSession(configuration: config)
        }
    }

    public func fetchStatus(from url: URL) async throws -> (statusCode: Int, data: Data, latencyMilliseconds: Int) {
        let validatedURL = try URLValidator.validateRemoteURL(url, allowHTTP: false)
        var request = URLRequest(url: validatedURL)
        request.httpMethod = "GET"

        let start = Date()
        let (data, response) = try await session.data(for: request)
        let latencyMs = max(0, Int((Date().timeIntervalSince(start) * 1000).rounded()))

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LocSignError.downloadFailed(statusCode: nil, reason: "Invalid HTTP response.")
        }
        if Int64(data.count) > maxResponseBytes {
            throw LocSignError.fileTooLarge(bytes: Int64(data.count), limitBytes: maxResponseBytes)
        }
        return (httpResponse.statusCode, data, latencyMs)
    }

    public func fetchData(from url: URL) async throws -> Data {
        let result = try await fetchStatus(from: url)
        guard (200...299).contains(result.statusCode) else {
            throw LocSignError.downloadFailed(
                statusCode: result.statusCode,
                reason: HTTPURLResponse.localizedString(forStatusCode: result.statusCode)
            )
        }
        return result.data
    }
}
