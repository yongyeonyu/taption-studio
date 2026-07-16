import Foundation

/// Batch Studio — the queue-driven "process a whole folder of videos" mode.
///
/// This file holds the pure, device-independent value types the queue engine
/// (`BatchStudioQueue`) and its UI (`.batchQueue` editor widget) share. Keeping
/// them Sendable value types lets the engine run off the main actor while the
/// SwiftUI table observes immutable snapshots.

/// Lifecycle of a single queued source file.
///
/// - `pending`: 대기 — selected and waiting to run.
/// - `inProgress`: 진행 — the currently-processing item.
/// - `completed`: 완료 — pipeline finished, SRT (and optional exports) written.
/// - `failed`: 실패 — pipeline threw; carries a short reason for the table.
/// - `skippedExistingSRT`: 스킵 — an SRT already sits next to the source, so the
///   item is skipped by default (the owner can still re-select it to reprocess).
enum BatchStudioItemState: Equatable, Sendable {
    case pending
    case inProgress
    case completed
    case failed(reason: String)
    case skippedExistingSRT

    /// Whether the item has reached a terminal state and will not be re-run
    /// unless the owner re-selects it.
    var isTerminal: Bool {
        switch self {
        case .completed, .failed, .skippedExistingSRT:
            return true
        case .pending, .inProgress:
            return false
        }
    }

    /// Localized-independent status token for the table's status column and for
    /// accessibility. Human strings are localized at the SwiftUI layer.
    var statusToken: String {
        switch self {
        case .pending: return "pending"
        case .inProgress: return "in_progress"
        case .completed: return "completed"
        case .failed: return "failed"
        case .skippedExistingSRT: return "skipped_existing_srt"
        }
    }
}

/// A single file in the queue. Identity is a stable UUID so SwiftUI diffing and
/// checkbox toggles survive re-scans and reordering.
struct BatchStudioItem: Identifiable, Equatable, Sendable {
    let id: UUID
    /// The source media file (inside the security-scoped folder).
    let sourceURL: URL
    /// Display name for the table (defaults to the file's last path component).
    var displayName: String
    /// Checkbox state. Default-all is applied at scan time, except items that
    /// already have an SRT sibling, which start unselected (skip-by-default).
    var isSelected: Bool
    var state: BatchStudioItemState
    /// 0...1 progress for the in-progress item; 0 otherwise.
    var progress: Double

    init(
        id: UUID = UUID(),
        sourceURL: URL,
        displayName: String? = nil,
        isSelected: Bool,
        state: BatchStudioItemState,
        progress: Double = 0
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.displayName = displayName ?? sourceURL.lastPathComponent
        self.isSelected = isSelected
        self.state = state
        self.progress = progress
    }

    /// An item participates in a run when it is checked and not already done.
    /// A `skippedExistingSRT` item that the owner re-checks is eligible again.
    var isRunnable: Bool {
        guard isSelected else { return false }
        switch state {
        case .pending, .skippedExistingSRT, .failed:
            return true
        case .inProgress, .completed:
            return false
        }
    }
}

/// Immutable, Sendable view of the whole queue for the SwiftUI table. Produced
/// by the actor; consumed on the main actor.
struct BatchStudioQueueSnapshot: Equatable, Sendable {
    var items: [BatchStudioItem]
    var isRunning: Bool
    /// Identity of the item currently being processed, if any.
    var currentItemID: UUID?
    /// Reason the last run stopped (nil while running or before the first run).
    var lastStopReason: BatchStudioStopReason?
    /// Folder display name for the panel header.
    var folderName: String?

    static let empty = BatchStudioQueueSnapshot(
        items: [],
        isRunning: false,
        currentItemID: nil,
        lastStopReason: nil,
        folderName: nil
    )

    /// Count of items that will run given current selection/state.
    var runnableCount: Int { items.filter(\.isRunnable).count }

    /// Count of items already finished successfully.
    var completedCount: Int {
        items.filter { $0.state == .completed }.count
    }

    /// Overall queue progress in 0...1: finished items plus the current item's
    /// fractional progress, over the number of items that were ever runnable.
    var overallProgress: Double {
        let denominator = items.filter {
            switch $0.state {
            case .completed, .inProgress: return true
            case .failed, .pending, .skippedExistingSRT: return $0.isSelected
            }
        }.count
        guard denominator > 0 else { return 0 }
        let finished = Double(completedCount)
        let current = items.first { $0.id == currentItemID }?.progress ?? 0
        return min(1, (finished + current) / Double(denominator))
    }
}
