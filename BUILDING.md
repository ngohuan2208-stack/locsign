# Building LocSign

GitHub Actions macOS runners are the primary build system. A local Mac is not required for ordinary development in GitHub Codespaces.

## Building via GitHub Actions

1. Push changes to `main`, `feat/**`, or `fix/**`, or open a pull request.
2. Open the **Actions** tab and select **Build Unsigned IPA**.
3. Once completed, download the `LocSign-unsigned-ipa` artifact containing:
   - `LocSign-unsigned.ipa`
   - `LocSign-unsigned.ipa.sha256`

## Installing the Initial Unsigned Build

`LocSign-unsigned.ipa` has no code signature. Sign and install it with a supported signing application (such as AltStore, SideStore, or Xcode on macOS) using your own Apple developer account.

## Building Locally (macOS only)

```bash
brew install xcodegen
xcodegen generate --spec project.yml
xcodebuild -project LocSign.xcodeproj -scheme LocSign -configuration Unsigned -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```
