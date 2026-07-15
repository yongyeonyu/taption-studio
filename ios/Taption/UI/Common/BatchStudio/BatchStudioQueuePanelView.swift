import SwiftUI

/// The `.batchQueue` editor widget: a checkbox/status/progress table over the
/// Batch Studio queue, with a header carrying the folder name, overall progress,
/// and Start All / Stop. Reads immutable snapshots from the controller, so it
/// stays cheap to re-render.
struct BatchStudioQueuePanelView: View {
    @ObservedObject var controller: BatchStudioQueueController

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var snapshot: BatchStudioQueueSnapshot { controller.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            overallProgressBar
            Divider().overlay(editorInterfaceSettings.palette.popupBorder)
            columnHeader
            rows
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(editorInterfaceSettings.palette.popupBackground)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.batch_queue")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.folderName ?? "Batch Studio")
                    .font(.system(size: 13, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                Text(subtitleSummary)
                    .font(.system(size: 11))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
            Spacer(minLength: 8)
            startStopButton
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var overallProgressBar: some View {
        if snapshot.isRunning || snapshot.completedCount > 0 {
            ProgressView(value: snapshot.overallProgress)
                .progressViewStyle(.linear)
                .tint(editorInterfaceSettings.palette.primaryText)
                .accessibilityLabel("Overall progress")
                .accessibilityValue("\(Int((snapshot.overallProgress * 100).rounded())) percent")
        }
    }

    private var subtitleSummary: String {
        let total = snapshot.items.count
        let done = snapshot.completedCount
        let runnable = snapshot.runnableCount
        if let reason = snapshot.lastStopReason, !snapshot.isRunning {
            return "\(stopReasonText(reason)) · \(done)/\(total) done"
        }
        return "\(done)/\(total) done · \(runnable) queued"
    }

    @ViewBuilder
    private var startStopButton: some View {
        if snapshot.isRunning {
            batchButton(title: "Stop", systemImage: "stop.circle", isEnabled: true) {
                controller.stop()
            }
        } else {
            batchButton(
                title: "Start All",
                systemImage: "play.circle",
                isEnabled: snapshot.runnableCount > 0
            ) {
                controller.startAll()
            }
        }
    }

    // MARK: Column header (select-all + labels)

    private var columnHeader: some View {
        HStack(spacing: 8) {
            Button {
                controller.setAllSelected(!allSelected)
            } label: {
                Image(systemName: allSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
            .buttonStyle(.plain)
            .disabled(snapshot.isRunning)
            .accessibilityLabel(allSelected ? "Deselect all" : "Select all")

            Text("File")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Status")
                .frame(width: 96, alignment: .leading)
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
    }

    private var allSelected: Bool {
        let selectable = snapshot.items.filter { $0.state != .completed }
        return !selectable.isEmpty && selectable.allSatisfy(\.isSelected)
    }

    // MARK: Rows

    private var rows: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(snapshot.items) { item in
                    row(for: item)
                    Divider().overlay(editorInterfaceSettings.palette.popupBorder.opacity(0.4))
                }
            }
        }
    }

    private func row(for item: BatchStudioItem) -> some View {
        HStack(spacing: 8) {
            Button {
                controller.setSelection(id: item.id, isSelected: !item.isSelected)
            } label: {
                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(
                        item.isSelected
                            ? editorInterfaceSettings.palette.primaryText
                            : editorInterfaceSettings.palette.mutedText
                    )
            }
            .buttonStyle(.plain)
            .disabled(snapshot.isRunning)
            .accessibilityLabel(item.isSelected ? "Deselect \(item.displayName)" : "Select \(item.displayName)")

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                if item.state == .inProgress {
                    ProgressView(value: item.progress)
                        .progressViewStyle(.linear)
                        .tint(editorInterfaceSettings.palette.primaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(statusText(for: item.state))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(statusColor(for: item.state))
                .frame(width: 96, alignment: .leading)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.displayName)
        .accessibilityValue("\(statusText(for: item.state)), \(item.isSelected ? "selected" : "not selected")")
    }

    // MARK: Status presentation

    private func statusText(for state: BatchStudioItemState) -> String {
        switch state {
        case .pending: return "Queued"
        case .inProgress: return "Processing"
        case .completed: return "Done"
        case .failed: return "Failed"
        case .skippedExistingSRT: return "Has SRT"
        }
    }

    private func statusColor(for state: BatchStudioItemState) -> Color {
        switch state {
        case .completed: return Color(red: 0.30, green: 0.78, blue: 0.45)
        case .failed: return Color(red: 1.0, green: 0.30, blue: 0.34)
        case .inProgress: return editorInterfaceSettings.palette.primaryText
        case .pending, .skippedExistingSRT: return editorInterfaceSettings.palette.mutedText
        }
    }

    private func stopReasonText(_ reason: BatchStudioStopReason) -> String {
        switch reason {
        case .completedAll: return "Finished"
        case .lowBattery: return "Paused (low battery)"
        case .enteredBackground: return "Paused (background)"
        case .cancelled: return "Stopped"
        }
    }

    // MARK: Button

    private func batchButton(
        title: String,
        systemImage: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
                .foregroundStyle(
                    isEnabled
                        ? editorInterfaceSettings.palette.primaryText
                        : editorInterfaceSettings.palette.mutedText.opacity(0.58)
                )
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Color.white.opacity(isEnabled ? 0.06 : 0.025))
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
    }
}
