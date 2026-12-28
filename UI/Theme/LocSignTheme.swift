import SwiftUI

/// Lightweight dark-mode design tokens inspired by Liquid Glass.
/// Carefully tuned for readability and smooth frame rates on iPhone 11 and newer.
public enum LocSignTheme {
    public static let backgroundPrimary = Color(red: 0.043, green: 0.055, blue: 0.090)
    public static let backgroundElevated = Color(red: 0.082, green: 0.102, blue: 0.157)
    public static let accent = Color(red: 0.310, green: 0.620, blue: 1.000)
    public static let accentSecondary = Color(red: 0.390, green: 0.820, blue: 0.960)
    public static let borderSubtle = Color.white.opacity(0.11)
    public static let textPrimary = Color.white.opacity(0.96)
    public static let textSecondary = Color.white.opacity(0.68)

    public static let statusSuccess = Color(red: 0.280, green: 0.820, blue: 0.560)
    public static let statusWarning = Color(red: 0.980, green: 0.720, blue: 0.240)
    public static let statusError = Color(red: 0.960, green: 0.360, blue: 0.360)
    public static let statusNeutral = Color.white.opacity(0.50)

    public static let cornerRadiusLarge: CGFloat = 20
    public static let cornerRadiusMedium: CGFloat = 14
    public static let standardSpacing: CGFloat = 16
}
