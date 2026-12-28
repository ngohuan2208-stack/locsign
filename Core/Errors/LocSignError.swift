import Foundation

/// Top-level typed error hierarchy for LocSign.
/// Every unimplemented or sandbox-restricted capability must surface an explicit error
/// rather than returning fabricated success values.
public enum LocSignError: LocalizedError, Equatable, Sendable {
    // Phase / capability status
    case notImplemented(feature: String, plannedPhase: String)
    case sandboxRestricted(capability: String, detail: String)

    // IPA validation
    case invalidArchive(reason: String)
    case pathTraversalDetected(entry: String)
    case fileTooLarge(bytes: Int64, limitBytes: Int64)
    case missingInfoPlist
    case malformedInfoPlist(reason: String)
    case unsupportedBundleStructure(reason: String)

    // URL & Source validation
    case invalidURL(String)
    case insecureScheme(String)
    case sourceDecodingFailed(reason: String)
    case checksumMismatch(expected: String, actual: String)
    case downloadFailed(statusCode: Int?, reason: String)

    // Authentication & Anisette
    case authenticationRequired
    case authenticationFailed(reason: String)
    case twoFactorRequired
    case sessionExpired
    case anisetteUnavailable(endpoint: String, reason: String)

    // Signing & Provisioning
    case missingCertificate
    case invalidProvisioningProfile(reason: String)
    case unsupportedEntitlement(String)
    case signatureVerificationFailed(reason: String)

    // Pairing & Installation
    case missingPairingRecord
    case invalidPairingRecord(reason: String)
    case installationServiceUnavailable(reason: String)
    case installationFailed(reason: String)

    // Storage
    case keychainError(status: Int32, operation: String)
    case storageError(reason: String)

    public var errorDescription: String? {
        switch self {
        case let .notImplemented(feature, plannedPhase):
            return "\(feature) is not yet implemented (planned for \(plannedPhase))."
        case let .sandboxRestricted(capability, detail):
            return "\(capability) is restricted in the iOS app sandbox: \(detail)"
        case let .invalidArchive(reason):
            return "Invalid IPA archive: \(reason)"
        case let .pathTraversalDetected(entry):
            return "Rejected unsafe archive entry containing path traversal: \(entry)"
        case let .fileTooLarge(bytes, limitBytes):
            return "File size (\(bytes) bytes) exceeds the allowed limit (\(limitBytes) bytes)."
        case .missingInfoPlist:
            return "The IPA bundle does not contain a readable Info.plist."
        case let .malformedInfoPlist(reason):
            return "Unable to parse Info.plist: \(reason)"
        case let .unsupportedBundleStructure(reason):
            return "Unsupported IPA bundle structure: \(reason)"
        case let .invalidURL(value):
            return "Invalid URL: \(value)"
        case let .insecureScheme(scheme):
            return "URL scheme '\(scheme)' is not permitted. Use HTTPS."
        case let .sourceDecodingFailed(reason):
            return "Failed to decode source JSON: \(reason)"
        case let .checksumMismatch(expected, actual):
            return "SHA-256 checksum mismatch (expected \(expected), got \(actual))."
        case let .downloadFailed(statusCode, reason):
            if let statusCode {
                return "Download failed (HTTP \(statusCode)): \(reason)"
            }
            return "Download failed: \(reason)"
        case .authenticationRequired:
            return "Apple ID authentication is required for this operation."
        case let .authenticationFailed(reason):
            return "Authentication failed: \(reason)"
        case .twoFactorRequired:
            return "Two-factor authentication verification is required."
        case .sessionExpired:
            return "The Apple ID session has expired. Please sign in again."
        case let .anisetteUnavailable(endpoint, reason):
            return "Anisette endpoint '\(endpoint)' is unavailable: \(reason)"
        case .missingCertificate:
            return "No valid signing certificate is available."
        case let .invalidProvisioningProfile(reason):
            return "Invalid provisioning profile: \(reason)"
        case let .unsupportedEntitlement(entitlement):
            return "Unsupported entitlement for free developer provisioning: \(entitlement)"
        case let .signatureVerificationFailed(reason):
            return "Code signature verification failed: \(reason)"
        case .missingPairingRecord:
            return "No pairing record has been imported."
        case let .invalidPairingRecord(reason):
            return "Invalid pairing record: \(reason)"
        case let .installationServiceUnavailable(reason):
            return "Device installation service is unavailable: \(reason)"
        case let .installationFailed(reason):
            return "Application installation failed: \(reason)"
        case let .keychainError(status, operation):
            return "Keychain error during \(operation) (OSStatus \(status))."
        case let .storageError(reason):
            return "Storage error: \(reason)"
        }
    }
}
