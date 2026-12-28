# LocSign

> **Sign locally. Install freely.**  
> WStudio / Huân Ngô (`wioos28`)

LocSign is a native **iOS 16.0+** SwiftUI sideloading application featuring real **Apple GSA SRP-6a** authentication (C `__uint128_t` / Montgomery core + `CommonCrypto`), **Anisette v3** HTTPS presets with auto-fallback, **Pairing Center** (`.mobiledevicepairing` + iOS 27+ detection), **AirLoc Installer**, **LocalVPN & Auto-Refresh** live monitoring, a deep **IPA Inspector**, and an animated dark glassmorphism UI with custom 3D PNG assets.

> **Important:** Default GitHub Actions releases publish an **unsigned** IPA (`LocSign-vX.Y.Z-unsigned.ipa`). It must be signed with a valid Apple developer certificate (e.g. SideStore, AltStore, or Xcode) before installing on an iOS device.

---

## Latest Release

- **Current Version:** [`v0.8.0`](https://github.com/ngohuan2208-stack/locsign/releases/tag/v0.8.0)
- **Download:** `LocSign-v0.8.0-unsigned.ipa` (plus `LocSign-v0.8.0-unsigned.zip`, `SHA256SUMS.txt`, `BUILD_INFO.txt`, `RELEASE_NOTES.md`)

---

## What Works Today (`v0.8.0`)

### Authentication & Anisette v3
- **Apple ID Login & 2FA** (`Features/Onboarding/LoginView.swift`, `Services/Authentication/AppleAccountService.swift`):
  - **C `__uint128_t` / Montgomery SRP-6a Core** (`Core/Crypto/srp_bigint.c` + `App/LocSign-Bridging-Header.h`) aligned with Apple's `AppleIDAuthSupport` (`RFC 5054 2048-bit`, `g = 2`, `s2k` / `s2k_fo` PBKDF2, `min_be(S/A/B)`, strict constant-time `M2` verification, `spd` AES-256-CBC decryption).
  - **On-demand 2FA verification UI**: hidden until Apple returns `.awaitingTwoFactor`, with 6-digit numeric filtering, `.oneTimeCode` autofill, **Resend**, and **Cancel** (`GET /grandslam/GsService2/validate`).
  - **Strict security**: passwords cleared from view state immediately, `derivedPassword` zeroed after proof computation, secrets stored only in Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), and expanded `Redactor` filtering.
  - Verified on a real iOS 27 device (`Signed In` via real Apple GSA).
- **Anisette v3 HTTPS Client & Auto-Fallback** (`Services/Anisette/AnisetteService.swift`):
  - Built-in preset list starting with `https://ani.sidestore.io` plus 6 fallback presets (`ani.sidestore.app`, `ani.sidestore.zip`, `new.ani.sidestore.io`, `mac-ani.jkcoxson.com`, `ani.npeg.us`, `anisette.wedotstud.io`), plus custom HTTPS URL support.
  - 9-second timeout, URL normalization, strict HTTPS validation (rejects `http://` and embedded `user:pass@` credentials), JSON payload validation, and synchronized headers (`X-MMe-Client-Info`, `X-Apple-I-MD`, `X-Apple-I-MD-M`, `X-Apple-I-MD-RINFO`, `X-Mme-Device-Id`, etc.) across `init` → `complete` → `2FA`.

### Pairing, LocalVPN & AirLoc Installer
- **Pairing Center** (`Features/Pairing/PairingCenterView.swift`, `Services/Pairing/PairingService.swift`):
  - Imports and validates real `.mobiledevicepairing` / `.plist` files stored exclusively in the iOS Keychain (identifiers masked, private keys never logged or displayed).
  - Automatic iOS version check: flags **iOS 27+** as eligible for on-device pairing workflows vs **below iOS 27** as requiring a computer-generated `.mobiledevicepairing` file.
- **AirLoc Installer Wizard** (`Features/Installer/AirLocInstallerView.swift`):
  - 4-step companion setup inside **Settings → AirLoc Installer**: Apple ID status → Pairing (with iOS 27+ 6-digit Developer Pairing Code entry UI) → Apple ID App Slots check → 6-step install pipeline checking real services without faking completion.
- **LocalVPN & Auto-Refresh Monitor** (`Services/Networking/LocalVPNMonitorService.swift`, `Services/Refresh/AutoRefreshService.swift`):
  - Real tunnel detection using public `getifaddrs()` and `CFNetworkCopySystemProxySettings()` APIs with live **Green / Red** status indicators in **My Apps** and **Refresh Center**.
  - Runs prerequisite checks on app launch and foreground (`scenePhase == .active`).

### App Management, IPA Inspector & Sources
- **Four-Tab SwiftUI Interface**: **My Apps**, **Install**, **Sources**, and **Settings** (with `NavigationStack` hubs for Account Center, Anisette Center, Pairing Center, AirLoc Installer, Certificates, Refresh Center, Diagnostics, Activity Center, Task Manager, Storage Manager, Device Info, and Release Info).
- **Persisted App Library** (`Services/Storage/ManagedAppRepository.swift`): saves inspected IPA records honestly (no fabricated signing/expiration dates), supports List/Grid view, search, detail tabs, and working **Remove from Library**.
- **Deep IPA Inspector** (`Services/Storage/IPAProcessor.swift`, `ZIPArchiveReader.swift`): pure-Swift ZIP Central Directory reader with ZIP Slip, path traversal, and archive bomb protection, `Info.plist` parsing, framework/dylib/extension discovery, `embedded.mobileprovision` extraction, and SHA-256 checksum.
- **AltStore-Compatible Sources** (`Features/Sources/SourcesView.swift`): HTTPS-only JSON source management with `SourceCatalogView` browsing, search, and HTTPS URL verification badges.
- **Adaptive UI & 3D PNG Asset System**: full-screen edge-to-edge layout (`UILaunchScreen` verified in CI), drifting aurora animated backdrop (`LocSignBackdrop.swift` respecting Reduce Motion), and custom 3D PNG hero assets (`AppIcon`, `HeroBrandCube`, `HeroAccountAuth`, `HeroAppSlots`, `HeroIPAPackage`, `HeroSecurityShield`, `HeroSourceCatalog`, `HeroActivityRefresh`, `HeroLocalVPN`, `HeroReinstallBootstrap`, `HeroAnisetteNode`, `HeroCertManager`).

---

## Still In Progress / iOS Sandbox Limitations

- **On-device code signing & certificate sync** (`SigningService`, `ProvisioningService`): not yet integrated; no certificates or expiration dates are fabricated.
- **Native device installation & pairing daemon access** (`lockdownd` / `installation_proxy`): restricted inside the standard iOS app sandbox. Importing a pairing file or entering an iOS 27 pairing code does not bypass OS sandbox permissions without a verified privileged transport.
- **Live Apple Developer Portal App ID / slot queries**: slot counts (`used / 3`, `App IDs / 10`) are currently local estimates including the LocSign self-slot.

See [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) for the full breakdown.

---

## Downloading & Installing with SideStore

1. Open the [**Releases**](https://github.com/ngohuan2208-stack/locsign/releases) page on GitHub and download `LocSign-v0.8.0-unsigned.ipa` (and optionally `SHA256SUMS.txt`).
2. *(Optional)* Verify the checksum:
   ```bash
   shasum -a 256 -c SHA256SUMS.txt
   ```
3. Open **SideStore** on your iPhone, go to **My Apps → +**, and select `LocSign-v0.8.0-unsigned.ipa` to sign and install it with your Apple ID.
4. On first launch in LocSign, open **Anisette Server (Required for Sign In)** (presets are preloaded with auto-fallback enabled), enter your Apple ID credentials, and complete 2FA when prompted — or tap **Continue Offline** to use the IPA Inspector, Sources, Pairing Center, and LocalVPN tools right away.

---

## CI/CD & Documentation

Builds run on GitHub Actions (`macos-26-intel`) via a single consolidated workflow [`.github/workflows/locsign.yml`](.github/workflows/locsign.yml) with prebuilt XcodeGen, strict `Info.plist` checks (`CFBundleShortVersionString` & `UILaunchScreen`), forbidden signing-file scanning, optional Simulator XCTest, SHA-256 generation, and automated tag-based releases.

- [`ARCHITECTURE.md`](ARCHITECTURE.md) — Modular architecture & DI container.
- [`SECURITY.md`](SECURITY.md) — Keychain, HTTPS, ZIP Slip, SRP-6a & redaction controls.
- [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) — Honest implementation status & sandbox limitations.
- [`ASSET_GUIDE.md`](ASSET_GUIDE.md) | [`RELEASE_GUIDE.md`](RELEASE_GUIDE.md) | [`GITHUB_ACTIONS.md`](GITHUB_ACTIONS.md) | [`BUILDING.md`](BUILDING.md) | [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) | [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)

## License

MIT License — Copyright (c) 2026 WStudio / Huân Ngô (`wioos28`).