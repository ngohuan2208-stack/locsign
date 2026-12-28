import SwiftUI

/// Compact Green/Red status dashboard card showing real LocalVPN tunnel status
/// and Auto-Refresh eligibility. Used in My Apps, Refresh Center, and Settings.
public struct LocalVPNStatusCard: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var readiness: AutoRefreshReadiness?
    @State private var isChecking = false

    public init() {}

    public var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    LocSignAssets.Heroes.localVPN
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("LocalVPN & Auto-Refresh")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(LocSignTheme.textPrimary)
                            if isChecking {
                                LocSignSpinnerRing(size: 14, lineWidth: 2)
                            }
                        }
                        if let r = readiness {
                            Text(r.isFullyReady ? "All prerequisites green — ready to auto-refresh" : "Waiting on prerequisite(s)")
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        } else {
                            Text("Checking live network & session status...")
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }

                    Spacer()

                    if let r = readiness {
                        StatusBadge(
                            title: r.vpnStatus.isConnected ? "VPN ON" : "VPN OFF",
                            color: r.vpnStatus.isConnected ? LocSignTheme.statusSuccess : LocSignTheme.statusError
                        )
                    }
                }

                if let r = readiness {
                    HStack(spacing: 12) {
                        statusPill("LocalVPN", ok: r.vpnStatus.isConnected)
                        statusPill("Apple ID", ok: r.isAuthenticated)
                        statusPill("Pairing", ok: r.isPairingValid && r.isInstallerAvailable)
                        Spacer()
                        Button {
                            Task { await refresh() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(LocSignTheme.accentSecondary)
                        }
                        .accessibilityLabel("Recheck LocalVPN and Auto-Refresh status")
                    }
                }
            }
        }
        .task {
            await refresh()
        }
    }

    private func statusPill(_ label: String, ok: Bool) -> some View {
        HStack(spacing: 4) {
            LocSignPulseDot(isActive: ok, size: 7)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundColor(ok ? LocSignTheme.statusSuccess : LocSignTheme.statusError)
        }
    }

    private func refresh() async {
        isChecking = true
        defer { isChecking = false }
        readiness = await environment.autoRefreshService.evaluateReadiness()
    }
}
