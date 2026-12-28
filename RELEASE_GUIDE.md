# Release Guide

LocSign uses automated tag-based GitHub Releases via `.github/workflows/release.yml`.

## Creating a Release

1. Update `MARKETING_VERSION` (and increment `CURRENT_PROJECT_VERSION`) in `project.yml`.
2. Merge changes into `main`.
3. Create and push a matching semantic version tag:

```bash
git tag -a v0.1.0 -m "Release v0.1.0"
git push origin v0.1.0
```

## Automated Release Pipeline

When a `v*` tag is pushed, GitHub Actions:
1. Validates the tag format (`vX.Y.Z`) and checks it matches `MARKETING_VERSION` in `project.yml`.
2. Verifies no existing GitHub Release uses the same tag (refuses to overwrite).
3. Runs `test.yml` (`XCTest` on iOS Simulator).
4. Runs `build.yml` (`Unsigned` configuration on `macos-15`).
5. Publishes the GitHub Release with:
   - `LocSign-vX.Y.Z-unsigned.ipa`
   - `LocSign-vX.Y.Z-unsigned.zip`
   - `SHA256SUMS.txt`
   - `BUILD_INFO.txt`
   - `RELEASE_NOTES.md`
6. Verifies all uploaded assets via `gh release view`.

## Verifying Downloaded Checksums

```bash
shasum -a 256 -c SHA256SUMS.txt
# or on Linux:
sha256sum -c SHA256SUMS.txt
```
