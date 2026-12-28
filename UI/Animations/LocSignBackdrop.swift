import SwiftUI

/// Layered animated dark-navy aurora backdrop shared across LocSign screens.
/// Combines a deep obsidian-navy base gradient, 3 GPU-composited drifting aurora orbs,
/// and a delicate static/ambient stardust grid for depth without draining battery.
/// Automatically pauses when off-screen and respects Accessibility Reduce Motion.
public struct LocSignBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    public init() {}

    public var body: some View {
        ZStack {
            // Deep obsidian-navy vertical foundation
            LinearGradient(
                colors: [
                    Color(red: 0.024, green: 0.043, blue: 0.098),
                    LocSignTheme.backgroundPrimary,
                    Color(red: 0.020, green: 0.035, blue: 0.082)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Primary sapphire aurora orb drifting top-trailing
            RadialGradient(
                gradient: Gradient(colors: [
                    LocSignTheme.accent.opacity(animate ? 0.30 : 0.16),
                    LocSignTheme.accent.opacity(0.06),
                    Color.clear
                ]),
                center: animate ? UnitPoint(x: 0.80, y: 0.14) : UnitPoint(x: 0.96, y: 0.04),
                startRadius: 10,
                endRadius: 360
            )
            .ignoresSafeArea()

            // Secondary electric cyan aurora orb drifting bottom-leading
            RadialGradient(
                gradient: Gradient(colors: [
                    LocSignTheme.accentSecondary.opacity(animate ? 0.20 : 0.10),
                    LocSignTheme.accentSecondary.opacity(0.03),
                    Color.clear
                ]),
                center: animate ? UnitPoint(x: 0.16, y: 0.82) : UnitPoint(x: 0.04, y: 0.96),
                startRadius: 14,
                endRadius: 340
            )
            .ignoresSafeArea()

            // Tertiary deep indigo ambient bloom for mid-screen depth
            RadialGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.22, green: 0.25, blue: 0.72).opacity(animate ? 0.16 : 0.08),
                    Color.clear
                ]),
                center: animate ? UnitPoint(x: 0.28, y: 0.32) : UnitPoint(x: 0.72, y: 0.56),
                startRadius: 20,
                endRadius: 290
            )
            .ignoresSafeArea()

            // Ultra-subtle ambient starfield & geometric micro-grid (zero continuous redraw)
            Canvas { context, size in
                let step: CGFloat = 44
                var dotPath = Path()
                var y: CGFloat = 22
                while y < size.height {
                    var x: CGFloat = 22
                    while x < size.width {
                        dotPath.addEllipse(in: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5))
                        x += step
                    }
                    y += step
                }
                context.fill(dotPath, with: .color(Color.white.opacity(0.045)))

                // Top horizon hairline sheen
                let horizon = CGRect(x: 0, y: 0, width: size.width, height: 1.2)
                context.fill(Path(horizon), with: .linearGradient(
                    Gradient(colors: [.clear, LocSignTheme.accentSecondary.opacity(0.28), .clear]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: 0)
                ))
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9.5).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
        .onDisappear {
            animate = false
        }
    }
}

/// Shared subtle motion helpers honoring Reduce Motion implicitly via SwiftUI defaults.
public enum LocSignMotion {
    public static let standard = Animation.easeInOut(duration: 0.22)
}
