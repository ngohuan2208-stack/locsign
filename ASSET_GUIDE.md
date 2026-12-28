# Asset Guide

All visual assets for LocSign are stored natively in `Resources/Assets.xcassets/` as resolution-independent SVG vectors or adaptive Light/Dark ColorSets — no emoji system icons, no raster bloat, and no third-party copyrighted artwork.

## Asset Catalog Structure

| Folder | Contents |
| --- | --- |
| `AppIcon.appiconset/` | 1024×1024 PNG app icon |
| `Branding/` | `LocSignLogo` (Light & Dark SVGs), `LocSignLogoMonochrome` (template SVG) |
| `Colors/` | 11 adaptive Light/Dark ColorSets (`BrandPrimary`, `BrandSecondary`, `SurfacePrimary`, `SurfaceElevated`, `TextPrimary`, `TextSecondary`, `BorderSubtle`, `StatusSuccess`, `StatusWarning`, `StatusError`, `StatusNeutral`) |
| `Icons/` | 15 monochrome template vector icons accessed via `LocSignAssets.Icons` |
| `States/` | 13 minimalist vector state illustrations accessed via `LocSignAssets.States` |

## Usage in SwiftUI

- Colors: `LocSignTheme.accent`, `LocSignTheme.backgroundPrimary`, `LocSignTheme.statusSuccess`, etc.
- Typography: `LocSignTypography.*` (Dynamic Type compatible).
- Images: `LocSignAssets.logo`, `LocSignAssets.Icons.certificates`, `LocSignAssets.States.noApps`, etc.
