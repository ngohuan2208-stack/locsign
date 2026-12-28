import Foundation

/// Secure HTTPS-only networking helper enforcing TLS verification and response size limits.
public final class SecureHTTPClient: Sendable {
    public let maxResponseBytes: Int64
    private let session: URLSession

    public init(
        maxResponseBytes: Int64 = 10 * 1024 * 1024,
        timeoutInterval: TimeInterval = 20
    ) {
        self.maxResponseBytes = maxResponseBytes
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeoutInterval
        config.timeoutIntervalForResource = timeoutInterval * 2
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        self.session = URLSession(configuration: config)
    }

    public func fetchData(from url: URL) async throws -> Data {
        let validatedURL = try URLValidator.validateRemoteURL(url, allowHTTP: false)
        var request = URLRequest(url: validatedURL)
        request.httpMethod = "GET"

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LocSignError.downloadFailed(statusCode: nil, reason: "Invalid HTTP response.")
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw LocSignError.downloadFailed(
                statusCode: httpResponse.statusCode,
                reason: HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            )
        }
        if Int64(data.count) > maxResponseBytes {
            throw LocSignError.fileTooLarge(bytes: Int64(data.count), limitBytes: maxResponseBytes)
        }
        return data
    }
}
