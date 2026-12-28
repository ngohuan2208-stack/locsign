import SwiftUI

/// Activity Center displaying redacted history for IPA, signing, install, refresh, and certificate events.
public struct ActivityCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var records: [ActivityRecord] = []
    @State private var statusFilter: ActivityTaskStatus?

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(title: "All", isSelected: statusFilter == nil) {
                            statusFilter = nil
                        }
                        ForEach(ActivityTaskStatus.allCases, id: \.self) { status in
                            filterChip(title: status.displayName, isSelected: statusFilter == status) {
                                statusFilter = status
                            }
                        }
                    }
                    .padding(.horizontal, LocSignTheme.standardSpacing)
                }

                List {
                    if filteredRecords.isEmpty {
                        Text("No activity recorded matching the selected filter.")
                            .foregroundColor(LocSignTheme.textSecondary)
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(filteredRecords) { record in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(record.taskType.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(LocSignTheme.textPrimary)
                                    Spacer()
                                    StatusBadge(title: record.status.displayName, color: color(for: record.status))
                                }
                                Text(record.summary)
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textSecondary)
                                HStack {
                                    Text(record.timestamp.locSignShortDateTime)
                                    if let duration = record.durationSeconds {
                                        Text(String(format: "• %.2fs", duration))
                                    }
                                    if let code = record.errorCode {
                                        Text("• Code: \(code)")
                                    }
                                }
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                                if let errorDesc = record.errorDescription {
                                    Text(errorDesc)
                                        .font(.caption2)
                                        .foregroundColor(LocSignTheme.statusError)
                                }
                            }
                            .listRowBackground(LocSignTheme.backgroundElevated.opacity(0.65))
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .padding(.top, 8)
        }
        .navigationTitle("Activity Center")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Clear") {
                    Task {
                        await environment.activityCenter.clear()
                        records = []
                    }
                }
            }
        }
        .task {
            records = await environment.activityCenter.allEvents()
        }
    }

    private var filteredRecords: [ActivityRecord] {
        guard let statusFilter else { return records }
        return records.filter { $0.status == statusFilter }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(isSelected ? .white : LocSignTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(isSelected ? LocSignTheme.accent : LocSignTheme.backgroundElevated.opacity(0.8))
                )
        }
    }

    private func color(for status: ActivityTaskStatus) -> Color {
        switch status {
        case .succeeded: return LocSignTheme.statusSuccess
        case .warning: return LocSignTheme.statusWarning
        case .failed: return LocSignTheme.statusError
        case .running, .info: return LocSignTheme.accentSecondary
        }
    }
}
