import SwiftUI

/// Subtle ambient dark backdrop shared across LocSign tabs.
public struct LocSignBackdrop: View {
    public init() {}

    public var body: some View {
        ZStack {
            LocSignTheme.backgroundPrimary
                .ignoresSafeArea()

            RadialGradient(
                gradient: Gradient(colors: [
                    LocSignTheme.accent.opacity(0.14),
                    Color.clear
                ]),
                center: .topTrailing,
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()
        }
    }
}

/// Shared subtle motion helpers honoring Reduce Motion implicitly via SwiftUI defaults.
public enum LocSignMotion {
    public static let standard = Animation.easeInOut(duration: 0.22)
}
