import SwiftUI

/// Detailed inspection report screen produced by the pure-Swift IPA Inspector.
public struct IPAInspectorView: View {
    public let report: IPAInspectionReport

    public init(report: IPAInspectionReport) {
        self.report = report
    }

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    summaryCard
                    if let metadata = report.metadata {
                        metadataCard(metadata)
                        componentsCard(metadata)
                        entitlementsCard(metadata)
                    }
                    findingsCard
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("IPA Report")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(report.fileName)
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    StatusBadge(
                        title: report.hasBlockingIssues ? "Issues Found" : "Archive Valid",
                        color: report.hasBlockingIssues ? LocSignTheme.statusError : LocSignTheme.statusSuccess
                    )
                }
                Text("Entries: \(report.entryCount) • Uncompressed: \(ByteCountFormatter.string(fromByteCount: report.totalUncompressedBytes, countStyle: .file))")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)
                Text("SHA-256: \(report.sha256)")
                    .font(LocSignTypography.monospace)
                    .foregroundColor(LocSignTheme.textSecondary)
                    .textSelection(.enabled)
            }
        }
    }

    private func metadataCard(_ metadata: IPAMetadata) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Bundle Metadata")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                row("App Name", metadata.appName)
                row("Bundle ID", metadata.bundleIdentifier)
                row("Version", metadata.buildNumber.map { "\(metadata.version) (\($0))" } ?? metadata.version)
                row("Min iOS", metadata.minimumOSVersion ?? "Unknown")
                row("Archive Size", ByteCountFormatter.string(fromByteCount: metadata.fileSizeBytes, countStyle: .file))
                row("Provisioning Profile", metadata.hasEmbeddedProvisioningProfile ? "Embedded" : "None")
                if let exp = metadata.provisioningExpirationDate {
                    row("Profile Expires", exp.locSignShortDateTime)
                }
            }
        }
    }

    private func componentsCard(_ metadata: IPAMetadata) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Components")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                row("Capabilities", metadata.architectures.isEmpty ? "None listed" : metadata.architectures.joined(separator: ", "))
                row("Frameworks", "\(metadata.embeddedFrameworks.count)")
                row("Dynamic Libraries", "\(metadata.dynamicLibraries.count)")
                row("App Extensions", "\(metadata.appExtensions.count)")
            }
        }
    }

    private func entitlementsCard(_ metadata: IPAMetadata) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Entitlements (\(metadata.entitlements.count))")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                if metadata.entitlements.isEmpty {
                    Text("No entitlements extracted from an embedded provisioning profile.")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                } else {
                    ForEach(metadata.entitlements.keys.sorted(), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key)
                                .font(LocSignTypography.monospace)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text(metadata.entitlements[key] ?? "")
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                                .lineLimit(2)
                        }
                    }
                }
            }
        }
    }

    private var findingsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Security & Compatibility Findings (\(report.findings.count))")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                if report.findings.isEmpty {
                    Text("No warnings or errors detected during static archive inspection.")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.statusSuccess)
                } else {
                    ForEach(report.findings) { finding in
                        HStack(alignment: .top, spacing: 10) {
                            StatusBadge(title: finding.severity.displayName, color: color(for: finding.severity))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(finding.category)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Text(finding.message)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(LocSignTheme.textSecondary)
            Spacer()
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundColor(LocSignTheme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func color(for severity: InspectionSeverity) -> Color {
        switch severity {
        case .info: return LocSignTheme.accentSecondary
        case .warning: return LocSignTheme.statusWarning
        case .error, .critical: return LocSignTheme.statusError
        }
    }
}
