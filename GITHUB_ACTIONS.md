# GitHub Actions Workflow

LocSign uses **a single unified workflow**: `.github/workflows/locsign.yml` (`LocSign CI/CD`).

## Triggers & Behavior

| Trigger | What runs |
| --- | --- |
| Push / PR to `main` | Validates config/assets/secrets → generates Xcode project → builds `LocSign-unsigned.ipa`, `LocSign-unsigned.zip`, `SHA256SUMS.txt`, `BUILD_INFO.txt` → uploads artifact. |
| Push tag `v*` (e.g. `v0.1.0`) | Validates tag matches `MARKETING_VERSION` & release doesn't already exist → builds → packages versioned assets → uploads artifact **and publishes GitHub Release** automatically. |
| Manual (`workflow_dispatch`) | Optional `run_tests` toggle (default `false` for fast builds) and optional `release_tag` input. |

> **Note:** All default CI builds are **unsigned**. Sign with SideStore, AltStore, or Xcode before installing on iOS.
