# Troubleshooting

## Unsigned IPA cannot be installed directly
This is expected. `LocSign-unsigned.ipa` is intentionally unsigned because GitHub Actions builds without a personal Apple certificate. Sign it with a supported signing tool before installing.

## `xcodebuild` fails on GitHub Actions
- Confirm XcodeGen generated `LocSign.xcodeproj` cleanly.
- Check the `build.yml` logs for Swift compiler or asset catalog errors.
- Ensure no iOS 17-only APIs are used while `IPHONEOS_DEPLOYMENT_TARGET` is `16.0`.

## Simulator not found in `test.yml`
The workflow dynamically queries `xcrun simctl list devices available iOS -j`. If a runner image updates its simulator runtimes, inspect the `Select available iOS Simulator` step output.

## Sources fail to load
LocSign enforces HTTPS for all source feeds via `URLValidator` and `SecureHTTPClient`. HTTP URLs, malformed URLs, invalid JSON, or payloads larger than 5 MiB are rejected.
