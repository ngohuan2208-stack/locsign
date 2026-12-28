# Implementation Status

Last updated: `v0.1.0` (Asset System, IPA Inspector, Activity Center & Automated Release)

## Phase Status

| Phase | Area | Status | Notes |
| --- | --- | --- | --- |
| Phase 1 | Repository audit, architecture, XcodeGen | **Completed** | Zero external dependencies; strict `Sendable` models & protocols. |
| Phase 2 | Asset System & branding | **Completed** | 11 adaptive Light/Dark colors, Light/Dark & monochrome logos, 15 template icons, 13 state vectors in `Assets.xcassets`. |
| Phase 3 | Advanced App Management | **Completed (Data & UI)** | 8 statuses, separate certificate & provisioning expiration dates, Activity Center. |
| Phase 4 | Certificate Manager & IPA Inspector | **Completed (Inspector & UI)** | Pure-Swift ZIP Central Directory reader, ZIP Slip/bomb checks, `Info.plist`, `mobileprovision` plist extraction, SHA-256, `ExpirationEvaluator`. |
| Phase 5 | Signing, Anisette & Device Installer | **Pending (Stubs Only)** | Explicit `LocSignError.notImplemented` / `sandboxRestricted`. Needs library evaluation and physical-device verification. |
| Phase 6 | GitHub Actions build pipeline | **Completed** | `build.yml` produces IPA, ZIP, `SHA256SUMS.txt`, and `BUILD_INFO.txt`. |
| Phase 7 | Automated tag-based GitHub Release | **Completed** | `release.yml` validates tag vs `project.yml`, runs tests & build, publishes release with 5 verified assets. `sign-optional.yml` added. |
| Phase 8 | Testing & documentation | **Completed (Simulator XCTest)** | Real ZIP/Info.plist, ZIP Slip, expiration, Bundle ID matching, release tag validation, and redaction tests. |
| Phase 9 | Physical-device validation | **Pending** | Requires testing signed build on physical iPhone hardware. |

## Known iOS Sandbox Limitations

- Stock sandboxed iOS apps cannot directly access `lockdownd` or `installation_proxy`.
- External loopback VPN status is never assumed active from a preference flag.
- GitHub Actions default builds are **unsigned** (`LocSign-vX.Y.Z-unsigned.ipa`).
- On-device signing and self-refresh remain unverified until tested on real hardware.
