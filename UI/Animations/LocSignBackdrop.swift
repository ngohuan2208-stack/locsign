import SwiftUI

/// Ambient animated dark navy aurora backdrop shared across LocSign screens.
/// Uses GPU-composited radial gradients with gentle sinusoidal drift,
/// automatically pauses when off-screen, and respects Accessibility Reduce Motion.
public struct LocSignBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    public init() {}

    public var body: some View {
        ZStack {
            LocSignTheme.backgroundPrimary
                .ignoresSafeArea()

            // Primary sapphire glow drifting slowly from top-trailing
            RadialGradient(
                gradient: Gradient(colors: [
                    LocSignTheme.accent.opacity(animate ? 0.24 : 0.14),
                    Color.clear
                ]),
                center: animate ? UnitPoint(x: 0.82, y: 0.16) : UnitPoint(x: 0.94, y: 0.04),
                startRadius: 20,
                endRadius: 380
            )
            .ignoresSafeArea()

            // Secondary cyan glow drifting gently from bottom-leading
            RadialGradient(
                gradient: Gradient(colors: [
                    LocSignTheme.accentSecondary.opacity(animate ? 0.16 : 0.08),
                    Color.clear
                ]),
                center: animate ? UnitPoint(x: 0.18, y: 0.86) : UnitPoint(x: 0.05, y: 0.96),
                startRadius: 16,
                endRadius: 340
            )
            .ignoresSafeArea()
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9.0).repeatForever(autoreverses: true)) {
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
