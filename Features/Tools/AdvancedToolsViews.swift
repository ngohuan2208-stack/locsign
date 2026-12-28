import SwiftUI

/// Advanced Tools: Refresh Center, Signing Diagnostics, Task Manager, and Storage Manager.
public struct RefreshCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var autoRefreshEnabled = true
    @State private var notice: String?
    @State private var readiness: AutoRefreshReadiness?
    @State private var isRunning = false

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()
            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    LocSignAnimatedHero(
                        image: LocSignAssets.Heroes.activityRefresh,
                        size: 92,
                        cornerRadius: 22,
                        glowColor: LocSignTheme.accentSecondary
                    )

                    LocalVPNStatusCard()

                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Toggle("Auto-Refresh on App Open", isOn: $autoRefreshEnabled)
                                .tint(LocSignTheme.accent)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(LocSignTheme.textPrimary)
                                .onChange(of: autoRefreshEnabled) { newValue in
                                    Task { await environment.autoRefreshService.setEnabled(newValue) }
                                }

                            Text("When enabled, LocSign checks LocalVPN, Apple Account, and Pairing status each time you open the app. Refresh only runs when all indicators are green.")
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)

                            if let r = readiness, !r.blockingReasons.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    ForEach(r.blockingReasons, id: \.self) { reason in
                                        HStack(spacing: 6) {
                                            LocSignPulseDot(isActive: false, size: 6)
                                            Text(reason)
                                                .font(.caption2)
                                                .foregroundColor(LocSignTheme.statusError)
                                        }
                                    }
                                }
                            }

                            Button {
                                Task { await runCheck() }
                            } label: {
                                HStack(spacing: 8) {
                                    if isRunning { LocSignSpinnerRing(size: 16, lineWidth: 2, color: .white) }
                                    else { Image(systemName: "arrow.clockwise") }
                                    Text(isRunning ? "Checking Prerequisites..." : "Check & Refresh Now")
                                        .fontWeight(.semibold)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocSignTheme.accent)
                            .disabled(isRunning)
                        }
                    }

                    if let notice {
                        GlassCard(padding: 12) {
                            Text(notice)
                                .font(.caption)
                                .foregroundColor(LocSignTheme.statusWarning)
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Refresh Center")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            autoRefreshEnabled = await environment.autoRefreshService.isEnabled()
            readiness = await environment.autoRefreshService.evaluateReadiness()
        }
    }

    private func runCheck() async {
        isRunning = true
        defer { isRunning = false }
        readiness = await environment.autoRefreshService.evaluateReadiness()
        let outcome = await environment.autoRefreshService.runIfEligible(trigger: "Manual")
        switch outcome {
        case .disabled:
            notice = "Auto-refresh is disabled."
        case let .skipped(reasons):
            notice = "Skipped — prerequisites not met: \(reasons.joined(separator: "; "))."
        case .noAppsDue:
            notice = "All prerequisites green. No apps are currently due for refresh."
        case let .failed(reason):
            notice = reason
        }
    }
}

public struct SigningDiagnosticsView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var entries: [DiagnosticEntry] = []
    @State private var copiedBanner = false

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()
            List {
                Section {
                    Button {
                        let report = entries.map { "[\($0.level.rawValue.uppercased())] \($0.category): \(Redactor.sanitize($0.message))" }.joined(separator: "\n")
                        UIPasteboard.general.string = report.isEmpty ? "LocSign diagnostic report: no entries." : report
                        copiedBanner = true
                    } label: {
                        Label(copiedBanner ? "Copied Redacted Report" : "Copy Redacted Report", systemImage: "doc.on.doc")
                    }
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                Section("Recent Events (\(entries.count))") {
                    if entries.isEmpty {
                        Text("No diagnostic events recorded yet.")
                            .foregroundColor(LocSignTheme.textSecondary)
                    } else {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(entry.level.rawValue.uppercased()) • \(entry.category)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(LocSignTheme.accentSecondary)
                                Text(entry.message)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textPrimary)
                            }
                        }
                    }
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            entries = await environment.logger.recentEntries(limit: 100)
        }
    }
}

public struct TaskManagerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var tasks: [ManagedTaskItem] = []

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()
            List {
                if tasks.isEmpty {
                    Text("No active or recent tasks.")
                        .foregroundColor(LocSignTheme.textSecondary)
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(tasks) { task in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(task.title).font(.subheadline.weight(.semibold)).foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                StatusBadge(title: task.state.displayName, color: LocSignTheme.accentSecondary)
                            }
                            Text(task.category).font(.caption2).foregroundColor(LocSignTheme.textSecondary)
                        }
                        .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Task Manager")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    Task {
                        await environment.taskManager.clearFinished()
                        tasks = await environment.taskManager.allTasks()
                    }
                }
            }
        }
        .task {
            tasks = await environment.taskManager.allTasks()
        }
    }
}

public struct StorageManagerView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var snapshot = StorageUsageSnapshot(importedIPAsBytes: 0, temporaryFilesBytes: 0, cachedMetadataBytes: 0)
    @State private var freedMessage: String?

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()
            List {
                Section("Usage") {
                    LabeledContent("Imported IPAs (Documents)", value: format(snapshot.importedIPAsBytes))
                    LabeledContent("Temporary Files", value: format(snapshot.temporaryFilesBytes))
                    LabeledContent("Cached Metadata", value: format(snapshot.cachedMetadataBytes))
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))

                Section {
                    Button("Clear Cache & Temporary Files") {
                        let freed = environment.storageManager.clearCache()
                        snapshot = environment.storageManager.inspectUsage()
                        freedMessage = "Cleared \(format(freed)) of cache/temp files. Imported library data was preserved."
                    }
                    if let freedMessage {
                        Text(freedMessage)
                            .font(.caption)
                            .foregroundColor(LocSignTheme.statusSuccess)
                    }
                }
                .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Storage Manager")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            snapshot = environment.storageManager.inspectUsage()
        }
    }

    private func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
