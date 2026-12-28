import SwiftUI

/// Lightweight, native SwiftUI motion primitives for LocSign.
/// Automatically respects Accessibility Reduce Motion and stops animating when off-screen.
public struct LocSignPulseDot: View {
    public let isActive: Bool
    public let activeColor: Color
    public let inactiveColor: Color
    public let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    public init(
        isActive: Bool,
        activeColor: Color = LocSignTheme.statusSuccess,
        inactiveColor: Color = LocSignTheme.statusError,
        size: CGFloat = 10
    ) {
        self.isActive = isActive
        self.activeColor = activeColor
        self.inactiveColor = inactiveColor
        self.size = size
    }

    public var body: some View {
        let dotColor = isActive ? activeColor : inactiveColor
        ZStack {
            if !reduceMotion {
                Circle()
                    .fill(dotColor.opacity(isPulsing ? 0.0 : 0.45))
                    .frame(width: size * 2.2, height: size * 2.2)
                    .scaleEffect(isPulsing ? 1.25 : 0.75)
            }
            Circle()
                .fill(dotColor)
                .frame(width: size, height: size)
                .shadow(color: dotColor.opacity(0.65), radius: isActive ? 4 : 2)
        }
        .frame(width: size * 2.2, height: size * 2.2)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: isActive ? 1.5 : 2.2).repeatForever(autoreverses: false)) {
                isPulsing = true
            }
        }
        .onDisappear {
            isPulsing = false
        }
        .accessibilityHidden(true)
    }
}

/// Animated hero artwork container with gentle floating lift and subtle glowing halo.
public struct LocSignAnimatedHero: View {
    public let image: Image
    public let size: CGFloat
    public let cornerRadius: CGFloat
    public let glowColor: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floatOffset: CGFloat = 0
    @State private var haloScale: CGFloat = 0.94

    public init(
        image: Image,
        size: CGFloat = 104,
        cornerRadius: CGFloat = 24,
        glowColor: Color = LocSignTheme.accentSecondary
    ) {
        self.image = image
        self.size = size
        self.cornerRadius = cornerRadius
        self.glowColor = glowColor
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [glowColor.opacity(0.32), glowColor.opacity(0.0)],
                        center: .center,
                        startRadius: size * 0.15,
                        endRadius: size * 0.78
                    )
                )
                .frame(width: size * 1.45, height: size * 1.45)
                .scaleEffect(haloScale)

            image
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(glowColor.opacity(0.28), lineWidth: 1)
                )
                .shadow(color: glowColor.opacity(0.28), radius: 14, y: 6)
                .offset(y: floatOffset)
        }
        .frame(width: size * 1.25, height: size * 1.25)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                floatOffset = -6
                haloScale = 1.06
            }
        }
        .onDisappear {
            floatOffset = 0
            haloScale = 0.94
        }
        .accessibilityHidden(true)
    }
}

/// Smoothly rotating ring used during active verification, refresh, or reinstall checks.
public struct LocSignSpinnerRing: View {
    public let size: CGFloat
    public let lineWidth: CGFloat
    public let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double = 0

    public init(
        size: CGFloat = 28,
        lineWidth: CGFloat = 3,
        color: Color = LocSignTheme.accentSecondary
    ) {
        self.size = size
        self.lineWidth = lineWidth
        self.color = color
    }

    public var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.78)
            .stroke(
                AngularGradient(colors: [color.opacity(0.15), color], center: .center),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.0).repeatForever(autoreverses: false)) {
                    angle = 360
                }
            }
            .onDisappear {
                angle = 0
            }
            .accessibilityHidden(true)
    }
}

/// Smooth entrance animation modifier for dashboard cards.
public struct LocSignEntranceModifier: ViewModifier {
    public let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    public func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || appeared ? 1 : 0)
            .offset(y: reduceMotion || appeared ? 0 : 12)
            .onAppear {
                if reduceMotion {
                    appeared = true
                } else {
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.82).delay(delay)) {
                        appeared = true
                    }
                }
            }
    }
}

public extension View {
    func locSignEntrance(delay: Double = 0) -> some View {
        modifier(LocSignEntranceModifier(delay: delay))
    }
}
