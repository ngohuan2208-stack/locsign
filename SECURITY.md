# Security Policy

## Implemented Controls (Phase 1)

- **Keychain storage**: `KeychainStore` stores sensitive data using `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`. Private keys and tokens are never stored in `UserDefaults`.
- **TLS & HTTPS enforcement**: `NSAllowsArbitraryLoads` is `false` in `Info.plist`. `URLValidator` and `SecureHTTPClient` reject non-HTTPS URLs and disable cookies/caching.
- **ZIP Slip / Path traversal protection**: `PathValidator` rejects `..`, absolute paths, Windows drive prefixes, null bytes, and paths escaping the target base directory.
- **Redacted logging**: `DiagnosticLogger` passes all messages through `Redactor.sanitize` before storing them in memory.
- **No committed secrets**: `.gitignore` and `validate.yml` block signing certificates, provisioning profiles, pairing records, private keys, and tokens.

## Never Log or Commit

- Apple ID passwords or 2FA verification codes
- Session tokens or authentication cookies
- Anisette header values
- Private keys, `.p12`, `.mobileprovision`, or `.mobiledevicepairing` files
