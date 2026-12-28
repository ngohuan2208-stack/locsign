# GitHub Actions Workflows

LocSign ships five workflows under `.github/workflows/`:

| Workflow | Purpose | Runner |
| --- | --- | --- |
| `build.yml` | Generates Xcode project via XcodeGen, builds unsigned generic iOS app, packages & validates `LocSign-unsigned.ipa`, uploads artifact. | `macos-15` |
| `test.yml` | Runs `LocSignTests` (`XCTest`) on an available iOS Simulator. | `macos-15` |
| `validate.yml` | Validates `project.yml`, `Info.plist`, required assets/docs, JSON syntax, and scans for accidentally committed secrets or signing files. | `ubuntu-latest` |
| `release.yml` | Runs `test.yml` and `build.yml`, verifies SHA-256 checksum, and publishes a prerelease GitHub Release with `LocSign-unsigned.ipa`. | `ubuntu-latest` + reusable macOS workflows |
| `cleanup.yml` | Weekly scheduled deletion of expired workflow artifacts older than 14 days. Never touches source files or release assets. | `ubuntu-latest` |

> **Note:** Simulator tests verify unit logic and service contracts only. Physical-device capabilities (signing, provisioning, installation, self-refresh) must be verified on real hardware.
