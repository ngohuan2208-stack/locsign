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

/// Subtle diagonal light shimmer overlay for premium hero cards and active status banners.
public struct LocSignShimmerModifier: ViewModifier {
    public let active: Bool
    public let intensity: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = -1.2

    public init(active: Bool = true, intensity: Double = 0.22) {
        self.active = active
        self.intensity = intensity
    }

    public func body(content: Content) -> some View {
        content
            .overlay {
                if active && !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(
                            colors: [
                                .clear,
                                Color.white.opacity(intensity),
                                LocSignTheme.accentSecondary.opacity(intensity * 0.8),
                                .clear
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .frame(width: proxy.size.width * 0.55)
                        .offset(x: proxy.size.width * phase)
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                    }
                    .clipped()
                    .onAppear {
                        withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: false)) {
                            phase = 1.6
                        }
                    }
                    .onDisappear {
                        phase = -1.2
                    }
                }
            }
    }
}

/// Animated sequential 3-slot 3D image view that cross-fades cleanly between 0, 1, 2, and 3 lit slots.
public struct LocSignSlotHeroView: View {
    public let usedSlots: Int
    public let isUnlimited: Bool
    public let size: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glowPulse = false

    public init(usedSlots: Int, isUnlimited: Bool = false, size: CGFloat = 96) {
        self.usedSlots = usedSlots
        self.isUnlimited = isUnlimited
        self.size = size
    }

    private var clampedCount: Int {
        isUnlimited ? 3 : max(0, min(3, usedSlots))
    }

    private var glowColor: Color {
        if isUnlimited { return LocSignTheme.statusSuccess }
        switch clampedCount {
        case 0: return LocSignTheme.textSecondary
        case 1: return LocSignTheme.accentSecondary
        case 2: return LocSignTheme.statusWarning
        default: return LocSignTheme.statusError
        }
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(glowColor.opacity(glowPulse ? 0.24 : 0.10))
                .frame(width: size + 8, height: size + 8)
                .blur(radius: 10)

            LocSignAssets.Heroes.appSlots(usedCount: clampedCount)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(glowColor.opacity(0.45), lineWidth: 1.2)
                )
                .id(clampedCount)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: clampedCount)
        }
        .onAppear {
            guard !reduceMotion, clampedCount > 0 else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                glowPulse = true
            }
        }
        .onDisappear {
            glowPulse = false
        }
        .accessibilityLabel(isUnlimited ? "Unlimited certificate slots" : "\(clampedCount) of 3 app slots used")
    }
}

public extension View {
    func locSignEntrance(delay: Double = 0) -> some View {
        modifier(LocSignEntranceModifier(delay: delay))
    }

    func locSignShimmer(active: Bool = true, intensity: Double = 0.22) -> some View {
        modifier(LocSignShimmerModifier(active: active, intensity: intensity))
    }
}

