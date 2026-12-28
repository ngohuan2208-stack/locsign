import SwiftUI

/// Displays LocSign release metadata, build channel notice, and licensing info.
public struct ReleaseInfoView: View {
    private let info = DeviceInfoProvider.current()

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    GlassCard {
                        VStack(spacing: 12) {
                            LocSignAssets.logo
                                .resizable()
                                .scaledToFit()
                                .frame(width: 72, height: 72)

                            Text("LocSign")
                                .font(LocSignTypography.title)
                                .foregroundColor(LocSignTheme.textPrimary)

                            Text("Version \(info.appVersion) (Build \(info.appBuild))")
                                .font(.subheadline)
                                .foregroundColor(LocSignTheme.textSecondary)

                            StatusBadge(title: "CI Unsigned Distribution", color: LocSignTheme.accentSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Distribution & Verification")
                                .font(LocSignTypography.sectionHeader)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text("Default GitHub Actions releases publish unsigned IPA archives (`LocSign-vX.Y.Z-unsigned.ipa`) alongside `SHA256SUMS.txt`, `BUILD_INFO.txt`, and `RELEASE_NOTES.md`. Sign with a valid Apple developer certificate (e.g., via SideStore or Xcode) before installing on iOS.")
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Credits")
                                .font(LocSignTypography.sectionHeader)
                                .foregroundColor(LocSignTheme.textPrimary)
                            LabeledContent("Author", value: "Huân Ngô (wioos28)")
                            LabeledContent("Studio", value: "WStudio")
                            LabeledContent("License", value: "MIT")
                        }
                        .font(.subheadline)
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Release Information")
    }
}
