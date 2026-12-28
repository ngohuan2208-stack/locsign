import SwiftUI

/// Advanced Tools: Refresh Center, Signing Diagnostics, Task Manager, and Storage Manager.
public struct RefreshCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var notice: String?

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()
            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    GlassCard {
                        VStack(spacing: 12) {
                            LocSignAssets.Heroes.activityRefresh
                                .resizable()
                                .scaledToFill()
                                .frame(width: 96, height: 96)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            Text("No Apps Requiring Refresh")
                                .font(.headline)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text("Refresh tracks verified provisioning expirations only. Never claims refresh succeeded without verification.")
                                .font(.caption)
                                .foregroundColor(LocSignTheme.textSecondary)
                                .multilineTextAlignment(.center)
                            Button("Refresh All") {
                                notice = LocSignError.notImplemented(feature: "Application refresh", plannedPhase: "Phase 5").localizedDescription
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LocSignTheme.accent)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    if let notice {
                        GlassCard {
                            Text(notice).font(.caption).foregroundColor(LocSignTheme.statusWarning)
                        }
                    }
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Refresh Center")
        .navigationBarTitleDisplayMode(.inline)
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
