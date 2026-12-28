# Implementation Status

Last updated: Phase 1 Foundation (`v0.1.0`)

## Phase Overview

| Phase | Area | Status | Notes |
| --- | --- | --- | --- |
| Phase 1 | Repository, XcodeGen, CI/CD, SwiftUI shell, 4 tabs, protocols, security utilities | **Implemented** | Awaiting GitHub Actions macOS build & test verification. |
| Phase 2 | Full IPA extraction, `Info.plist`, frameworks, dylibs, extensions, entitlements | **Not started** | Currently only file extension, size limit, and ZIP magic header check are active. |
| Phase 3 | Apple ID authentication, 2FA, Anisette protocol client & health checks | **Not started** | Explicit `LocSignError.notImplemented` stubs in place; `KeychainStore` ready. |
| Phase 4 | On-device code signing, certificate & provisioning generation | **Not started** | Bundle ID & restricted entitlement warning checks implemented; signing returns explicit Phase 4 error. |
| Phase 5 | Pairing record validation & device installation (`lockdownd` / `installation_proxy`) | **Not started** | Blocked on iOS sandbox transport evaluation; returns explicit `sandboxRestricted` / `notImplemented`. |
| Phase 6 | Lifecycle tracking, certificate monitoring, Refresh / Refresh All / self-refresh | **Not started** | No expiration dates are fabricated; UI shows empty state until verified data exists. |
| Phase 7 | Security audit, performance profiling, physical-device verification, release | **Not started** | — |

## Known iOS Sandbox Limitations

- Standard sandboxed iOS apps cannot directly access `lockdownd` or `installation_proxy` on the same device without a verified loopback/pairing transport.
- LocSign never reports an external loopback VPN as active based only on stored preferences.
- Unsigned CI artifacts (`LocSign-unsigned.ipa`) cannot be installed on stock iOS until signed with a valid certificate.
- Self-refresh is unverified and must not be claimed as working until tested on physical hardware.
