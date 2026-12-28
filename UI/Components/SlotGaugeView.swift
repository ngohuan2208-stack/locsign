import SwiftUI

/// Native SwiftUI circular gauge for App Slots (zero SVG).
public struct AppSlotGauge: View {
    public let used: Int
    public let limit: Int?
    public let size: CGFloat

    public init(used: Int, limit: Int?, size: CGFloat = 78) {
        self.used = used
        self.limit = limit
        self.size = size
    }

    private var progress: Double {
        guard let limit, limit > 0 else { return 0 }
        return min(1.0, Double(used) / Double(limit))
    }

    private var ringColor: Color {
        guard let limit else { return LocSignTheme.accentSecondary }
        if used >= limit { return LocSignTheme.statusError }
        if limit - used == 1 { return LocSignTheme.statusWarning }
        return LocSignTheme.accent
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(LocSignTheme.borderSubtle, lineWidth: 8)

            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(
                    AngularGradient(
                        colors: [ringColor, LocSignTheme.accentSecondary],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text(limit.map { "\(used)/\($0)" } ?? "\(used)")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundColor(LocSignTheme.textPrimary)
                Text("SLOTS")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(LocSignTheme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(limit.map { "\(used) of \($0) app slots used" } ?? "\(used) active apps")
    }
}

/// Native SwiftUI horizontal usage bar for App ID tracking (zero SVG).
public struct UsageProgressBar: View {
    public let used: Int
    public let limit: Int
    public let label: String

    public init(used: Int, limit: Int, label: String) {
        self.used = used
        self.limit = limit
        self.label = label
    }

    private var ratio: CGFloat {
        guard limit > 0 else { return 0 }
        return CGFloat(min(1.0, Double(used) / Double(limit)))
    }

    private var tint: Color {
        if used >= limit { return LocSignTheme.statusError }
        if limit - used <= 2 { return LocSignTheme.statusWarning }
        return LocSignTheme.accentSecondary
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundColor(LocSignTheme.textSecondary)
                Spacer()
                Text("\(used) / \(limit)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(LocSignTheme.textPrimary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LocSignTheme.borderSubtle)
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * ratio))
                }
            }
            .frame(height: 6)
        }
    }
}
