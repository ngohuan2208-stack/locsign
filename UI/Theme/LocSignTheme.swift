import SwiftUI

/// Adaptive Light/Dark design tokens backed by Assets.xcassets ColorSets.
public enum LocSignTheme {
    public static let backgroundPrimary = Color("SurfacePrimary")
    public static let backgroundElevated = Color("SurfaceElevated")
    public static let accent = Color("BrandPrimary")
    public static let accentSecondary = Color("BrandSecondary")
    public static let borderSubtle = Color("BorderSubtle")
    public static let textPrimary = Color("TextPrimary")
    public static let textSecondary = Color("TextSecondary")

    public static let statusSuccess = Color("StatusSuccess")
    public static let statusWarning = Color("StatusWarning")
    public static let statusError = Color("StatusError")
    public static let statusNeutral = Color("StatusNeutral")

    public static let cornerRadiusLarge: CGFloat = 20
    public static let cornerRadiusMedium: CGFloat = 14
    public static let cornerRadiusSmall: CGFloat = 10
    public static let standardSpacing: CGFloat = 16
    public static let compactSpacing: CGFloat = 10
}

/// Dynamic Type-friendly typography tokens.
public enum LocSignTypography {
    public static let largeTitle: Font = .largeTitle.weight(.bold)
    public static let title: Font = .title2.weight(.semibold)
    public static let sectionHeader: Font = .headline.weight(.semibold)
    public static let body: Font = .body
    public static let subheadline: Font = .subheadline
    public static let caption: Font = .caption
    public static let monospace: Font = .system(.caption, design: .monospaced)
}
