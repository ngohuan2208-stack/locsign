import SwiftUI

/// Subtle glassmorphic surface container using native SwiftUI materials.
public struct GlassCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    public init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusLarge, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusLarge, style: .continuous)
                            .fill(LocSignTheme.backgroundElevated.opacity(0.55))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusLarge, style: .continuous)
                    .strokeBorder(LocSignTheme.borderSubtle, lineWidth: 1)
            )
    }
}

/// Compact pill badge used for verified capability, signing, or phase status indicators.
public struct StatusBadge: View {
    public let title: String
    public let color: Color

    public init(title: String, color: Color) {
        self.title = title
        self.color = color
    }

    public var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(0.16))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(color.opacity(0.32), lineWidth: 0.75)
            )
            .accessibilityLabel("Status: \(title)")
    }
}

/// Reusable empty-state banner that states real status honestly.
public struct EmptyStateCard: View {
    public let systemImage: String
    public let title: String
    public let message: String
    public let badgeTitle: String?
    public let badgeColor: Color

    public init(
        systemImage: String,
        title: String,
        message: String,
        badgeTitle: String? = nil,
        badgeColor: Color = LocSignTheme.statusWarning
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.badgeTitle = badgeTitle
        self.badgeColor = badgeColor
    }

    public var body: some View {
        GlassCard(padding: 22) {
            VStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 36, weight: .light))
                    .foregroundColor(LocSignTheme.accentSecondary)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.headline)
                    .foregroundColor(LocSignTheme.textPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(.subheadline)
                    .foregroundColor(LocSignTheme.textSecondary)
                    .multilineTextAlignment(.center)

                if let badgeTitle {
                    StatusBadge(title: badgeTitle, color: badgeColor)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
