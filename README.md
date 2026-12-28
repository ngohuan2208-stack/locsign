# LocSign

> **Sign locally. Install freely.**  
> WStudio / Huân Ngô (`wioos28`)

LocSign is a native iOS 16.0+ SwiftUI sideloading application with a complete adaptive Light/Dark vector Asset System, deep IPA Inspector, Certificate & Provisioning Manager, Activity Center, and automated tag-based GitHub Releases.

> **Important:** Default GitHub Actions releases publish an **unsigned** IPA (`LocSign-vX.Y.Z-unsigned.ipa`). It must be signed with a valid Apple developer certificate before installing on an iOS device.

## Implemented Features (`v0.1.0`)

- **Complete Asset System (`Resources/Assets.xcassets`)**: Adaptive Light/Dark colors, Light/Dark & monochrome brand logos, 15 template feature icons, and 13 empty/task state vector illustrations.
- **Four-Tab SwiftUI Interface**: **My Apps**, **Install**, **Sources**, and **Settings** — with secondary screens pushed via `NavigationStack`.
- **Deep IPA Inspector**: Pure-Swift ZIP Central Directory reader (no external dependencies) with ZIP Slip, path traversal, and archive bomb protection, `Info.plist` parsing, framework/dylib/extension discovery, `embedded.mobileprovision` extraction, SHA-256 checksum, and severity-classified report.
- **Advanced App Management**: All 8 statuses (`Signed`, `Installed`, `Not Installed`, `Expiring Soon`, `Expired`, `Invalid Signature`, `Signing Failed`, `Refresh Required`) with **separate** certificate and provisioning profile expiration tracking.
- **Certificate & Provisioning Manager**: Filterable by `All`, `Expiring ≤7d`, and `Expired` with `7d / 3d / 1d / Expired` warning tiers.
- **Activity Center**: Redacted task history with status filtering, timestamps, durations, and error codes.
- **AltStore-Compatible Sources**: HTTPS-only JSON source fetching, validation, refresh, and removal.
- **Device & Release Information**: Verified runtime specs and honest iOS sandbox capability reporting.
- **Automated CI/CD & Tag-Based Releases**: `build.yml`, `test.yml`, `validate.yml`, `release.yml`, `sign-optional.yml`, and `cleanup.yml`.

## Features Pending Future Phases

- Apple ID authentication, 2FA, and Anisette protocol client (requires Phase 5 integration).
- Local on-device code signing engine integration (AltSign / compatible ARM64 library evaluation).
- Native device installation transport (`lockdownd` / `installation_proxy` access is restricted in the stock iOS sandbox and must be verified on real hardware).

See [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) for full details.

## Downloading & Installing with SideStore

1. Open the [**Releases**](https://github.com/ngohuan2208-stack/locsign/releases) page on GitHub.
2. Download `LocSign-vX.Y.Z-unsigned.ipa` and `SHA256SUMS.txt`.
3. (Optional) Verify the checksum:
   ```bash
   shasum -a 256 -c SHA256SUMS.txt
   ```
4. Open **SideStore** on your iPhone, tap **+** in the **My Apps** tab, and select the downloaded `LocSign-vX.Y.Z-unsigned.ipa` to sign and install it with your Apple ID.

## Documentation

- [`ASSET_GUIDE.md`](ASSET_GUIDE.md) — Adaptive colors, logos, icons, and state vectors.
- [`RELEASE_GUIDE.md`](RELEASE_GUIDE.md) — Automated tag-based release process & checksum verification.
- [`ARCHITECTURE.md`](ARCHITECTURE.md) — Modular architecture and DI design.
- [`GITHUB_ACTIONS.md`](GITHUB_ACTIONS.md) — CI/CD workflows reference.
- [`SECURITY.md`](SECURITY.md) — Keychain, HTTPS, ZIP Slip, and redaction controls.
- [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) — Accurate progress and sandbox limitations.
- [`BUILDING.md`](BUILDING.md) | [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)

## License

MIT License — Copyright (c) 2026 WStudio / Huân Ngô (`wioos28`).