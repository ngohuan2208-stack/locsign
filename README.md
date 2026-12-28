# LocSign

> **Sign locally. Install freely.**  
> WStudio / Huân Ngô (`wioos28`)

LocSign is a native iOS 16.0+ SwiftUI sideloading application designed with a modular, protocol-driven architecture inspired by SideStore and AltStore.

## Current Milestone: Phase 1 — Foundation (`v0.1.0`)

LocSign currently provides:
- Modular SwiftUI application targeting iOS 16.0+ (`com.wstudio.locsign`).
- Dark mode Liquid Glass-inspired theme and lightweight reusable components.
- Four-tab navigation: **My Apps**, **Install**, **Sources**, and **Settings**.
- Protocol-based service architecture with strict `Sendable` models and typed `LocSignError` errors.
- Real Phase 1 security & validation primitives (`URLValidator`, `PathValidator`, `Redactor`, `KeychainStore`, `DiagnosticLogger`, `IPAProcessor` header/size validator, and `SourceRepositoryService` HTTPS AltStore JSON client).
- XcodeGen specification (`project.yml`) and complete GitHub Actions CI/CD workflows producing `LocSign-unsigned.ipa`.

See [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) for the exact breakdown of what is implemented, what is explicitly stubbed, and what requires future phases or physical-device verification.

## Build Artifact Notice

GitHub Actions produces an **unsigned** IPA archive (`LocSign-unsigned.ipa`). An unsigned archive is **not** directly installable on stock iOS until signed with a valid Apple developer certificate using a supported signing tool.

## Quick Documentation Map

- [`ARCHITECTURE.md`](ARCHITECTURE.md) — Module layout and dependency injection design.
- [`BUILDING.md`](BUILDING.md) — Local and CI build instructions.
- [`GITHUB_ACTIONS.md`](GITHUB_ACTIONS.md) — Workflow reference (`build`, `test`, `validate`, `release`, `cleanup`).
- [`SECURITY.md`](SECURITY.md) — Security invariants, redaction, and Keychain usage.
- [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) — Accurate phase tracker and iOS sandbox limitations.
- [`TROUBLESHOOTING.md`](TROUBLESHOOTING.md) — Common build and validation issues.
- [`CONTRIBUTING.md`](CONTRIBUTING.md) — Commit conventions and PR checklist.
- [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md) — Dependency and license inventory.

## License

MIT License — Copyright (c) 2026 WStudio / Huân Ngô (`wioos28`). See [`LICENSE`](LICENSE).