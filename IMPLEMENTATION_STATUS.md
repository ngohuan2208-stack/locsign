# Implementation Status — LocSign v0.2.0

Every capability is classified honestly below. Having a UI screen does **not** count as completed functionality.

## Implemented and Verified (CI Unsigned Build + Static Checks)
- Single unified GitHub Actions workflow (`.github/workflows/locsign.yml`) on `macos-26-intel` with prebuilt `xcodegen.zip` (~2s setup, ~2m total build & release).
- Automated versioned GitHub Release publishing (`LocSign-vX.Y.Z-unsigned.ipa`, `.zip`, `SHA256SUMS.txt`, `BUILD_INFO.txt`, `RELEASE_NOTES.md`).
- Cohesive **3D PNG Asset System** (no new SVGs): 1024×1024 `AppIcon.png` + 7 custom 3D frosted-glass PNG hero illustrations (`HeroBrandCube`, `HeroAccountAuth`, `HeroAppSlots`, `HeroIPAPackage`, `HeroSecurityShield`, `HeroSourceCatalog`, `HeroActivityRefresh`) + adaptive Light/Dark `Colors/`.
- Security primitives: `URLValidator` (HTTPS enforcement), `PathValidator` (ZIP Slip & traversal), `Redactor` (password/OTP/token/Anisette header scrubbing), `KeychainStore`.

## Implemented but Not Verified (On Physical iPhone)
- Pure-Swift `ZIPArchiveReader` & `IPAProcessor` (`Info.plist`, frameworks/dylibs/extensions, `embedded.mobileprovision` plist extraction, SHA-256 checksum, `IPAInspectorView`).
- `AppSlotCalculator` (configurable limits, **LocSign Self-Slot Accounting**, multi-account Team ID isolation, 7d/3d/1d/expired warnings).
- Native SwiftUI `AppSlotGauge` & `UsageProgressBar` (Canvas/Shape, zero SVG).
- `SourceRepositoryService` (HTTPS JSON AltStore-compatible source fetching, persistence, search, refresh, remove).
- `ActivityCenterService`, `TaskManagerService`, `StorageManagerService` (safe cache/temp clearing preserving Documents).
- Redesigned 4-tab SwiftUI shell (`My Apps`, `Install`, `Sources`, `Settings`) plus `AppleAccountCenterView`, `AnisetteCenterView`, `ApplicationDetailView`, `CertificateManagerView`, `RefreshCenterView`, `SigningDiagnosticsView`, `DeviceInfoView`, `ReleaseInfoView`.

## Partially Implemented
- Apple Account Center UI, 2FA entry form, multi-account model isolation, and redacted authentication history (awaiting real SRP/GSA authentication provider integration).
- Anisette Center endpoint configuration & HTTPS validation (awaiting protocol client implementation).
- Pre-Signing Review and 8-step Signing Progress display (reflects real active vs unintegrated state).

## Not Implemented
- Live Apple SRP/GSA authentication and provisioning profile generation.
- Local on-device code signing engine integration (AltSign / ARM64 library audit required).
- Automated background refresh scheduling and local push expiration notifications.
- `.usdz` 3D interactive model viewers (using high-quality 3D PNG renders for iPhone 11 RAM/performance safety).

## Blocked by iOS Restrictions
- Direct access to `lockdownd` and `installation_proxy` from a standard sandboxed iOS app without a verified pairing/loopback transport.
- Deleting other installed apps programmatically inside the stock iOS sandbox.
- Self-refreshing LocSign on-device (unverified on physical hardware).
- Reading external loopback VPN active state without an explicit verified tunnel check.
