import Foundation

/// Redacts sensitive credential, token, and header values before logging.
public enum Redactor {
    private static let sensitiveKeywords = [
        "password",
        "passwd",
        "token",
        "secret",
        "cookie",
        "authorization",
        "x-apple-i-md",
        "x-apple-i-md-m",
        "x-apple-i-md-rinfo",
        "x-apple-i-md-lu",
        "x-mme-device-id",
        "private key",
        "hostprivatekey",
        "rootprivatekey",
        "x-apple-identity-token",
        "gsidmstoken",
        "idmstoken",
        "adsid",
        "sessionkey",
        "otp",
        "2fa",
        "verification code"
    ]

    /// Redacts lines or key-value assignments containing sensitive identifiers.
    public static func sanitize(_ message: String) -> String {
        let lowered = message.lowercased()
        for keyword in sensitiveKeywords where lowered.contains(keyword) {
            return "[REDACTED — message matched sensitive field '\(keyword)']"
        }
        return message
    }
}
