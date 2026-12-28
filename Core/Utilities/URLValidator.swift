import Foundation

/// Strict URL validator used for source feeds, IPA downloads, and Anisette endpoints.
public enum URLValidator {
    /// Validates that a URL string parses cleanly and uses HTTPS (or optionally HTTP when explicitly allowed).
    public static func validateRemoteURL(_ rawValue: String, allowHTTP: Bool = false) throws -> URL {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty else {
            throw LocSignError.invalidURL(rawValue)
        }
        if components.user != nil || components.password != nil {
            throw LocSignError.invalidURL("URLs must not embed credentials.")
        }

        if scheme == "https" {
            guard let url = components.url else {
                throw LocSignError.invalidURL(rawValue)
            }
            return url
        }

        if allowHTTP && scheme == "http" {
            guard let url = components.url else {
                throw LocSignError.invalidURL(rawValue)
            }
            return url
        }

        throw LocSignError.insecureScheme(scheme)
    }

    /// Validates an already-constructed URL.
    public static func validateRemoteURL(_ url: URL, allowHTTP: Bool = false) throws -> URL {
        try validateRemoteURL(url.absoluteString, allowHTTP: allowHTTP)
    }
}
