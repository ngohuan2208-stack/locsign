# Third-Party Licenses

## Phase 1 Dependency Inventory

LocSign **Phase 1** has **zero external Swift Package Manager or CocoaPods dependencies**. It relies exclusively on Apple platform frameworks:

- SwiftUI
- Foundation
- UIKit
- Security
- UniformTypeIdentifiers
- XCTest (unit and integration tests)

## Planned Evaluations (Future Phases)

Before integrating any external library (such as AltSign-compatible signing code, ZIP archive handling, or `minimuxer`/`libimobiledevice`-compatible components), its license, maintenance status, security posture, iOS sandbox compatibility, and ARM64 support must be audited and recorded here.
