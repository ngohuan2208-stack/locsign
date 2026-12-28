# Architecture

LocSign separates UI, business logic, and system-level services through protocol abstractions and dependency injection (`AppEnvironment`).

## Directory Structure

```text
App/          Entry point, AppCoordinator, and AppEnvironment DI container
Core/         Models, Protocols, Errors, Extensions, and security Utilities
Services/     Authentication, Anisette, Signing, Provisioning, Installation,
              Pairing, Networking, Storage, and Diagnostics
Features/     MyApps, Install, Sources, and Settings SwiftUI screens
UI/           Theme tokens, GlassCard/StatusBadge components, Navigation, Backdrop
Resources/    Info.plist, Assets.xcassets, Localizations
Tests/        UnitTests and IntegrationTests (XCTest)
```

## Key Design Decisions

1. **Zero external dependencies in Phase 1**: Ensures reliable, reproducible XcodeGen builds on GitHub Actions macOS runners before evaluating third-party signing/muxing libraries.
2. **Protocol-first services**: Every external interaction (Apple ID auth, Anisette, signing, pairing, device installation, Keychain, source repositories) is defined in `Core/Protocols/ServiceProtocols.swift`.
3. **No fabricated state**: Unimplemented or sandbox-restricted operations explicitly return `LocSignError.notImplemented` or `LocSignError.sandboxRestricted`. Expiration dates and VPN statuses are never mocked.
4. **Swift 5.10 + iOS 16.0+**: Uses `ObservableObject`, `NavigationStack`, `TabView`, and `Sendable` value types for compatibility with older devices such as iPhone 11.
