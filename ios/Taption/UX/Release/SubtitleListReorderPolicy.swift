import CoreGraphics
import Foundation

/// Pure drop-slot → target-start-frame math for the Phase 5 I6 subtitle editor
/// LIST row drag-and-drop reorder. The list has no timeline X, so a drop slot is
/// translated into the start frame of the caption currently occupying that slot
/// (or just past the last caption when dropped at the end). Feeding that frame
/// through the existing whole-move commit (`finishSubtitleSegmentMove`) reuses
/// the same move-insertion-index retime+reorder rule as the timeline move (I5),
/// so both surfaces share one timing semantics.
nonisolated enum SubtitleListReorderPolicy {
    nonisolated struct Row: Equatable, Sendable {
        let id: UUID
        let startFrame: Int
        let endFrame: Int

        init(id: UUID, startFrame: Int, endFrame: Int) {
            self.id = id
            self.startFrame = startFrame
            self.endFrame = endFrame
        }
    }

    /// Target start frame for `draggedID` dropped at `dropIndex` among the other
    /// captions (dragged row excluded). Returns nil when the dragged row is not
    /// a listed caption or there is nothing to reorder against.
    static func targetStartFrame(
        orderedRows: [Row],
        draggedID: UUID,
        dropIndex: Int
    ) -> Int? {
        guard orderedRows.contains(where: { $0.id == draggedID }) else { return nil }
        let others = orderedRows
            .filter { $0.id != draggedID }
            .sorted { $0.startFrame < $1.startFrame }
        guard !others.isEmpty else { return nil }
        let clamped = min(max(0, dropIndex), others.count)
        if clamped >= others.count {
            return max(0, others[others.count - 1].endFrame)
        }
        return max(0, others[clamped].startFrame)
    }

    /// The dragged caption's current slot among the other captions, used to skip
    /// a no-op drop that never crosses a neighbour.
    static func currentIndex(orderedRows: [Row], draggedID: UUID) -> Int? {
        let sorted = orderedRows.sorted { $0.startFrame < $1.startFrame }
        return sorted.firstIndex { $0.id == draggedID }
    }

    /// Heuristic drop slot for a variable-height list from the dragged row's
    /// current index and the vertical drag translation. The device feel (row
    /// height) is tuned by the caller; the math is isolated here for testing.
    static func dropIndex(
        currentIndex: Int,
        translationHeight: CGFloat,
        estimatedRowHeight: CGFloat,
        rowCount: Int
    ) -> Int {
        guard estimatedRowHeight > 0 else { return currentIndex }
        let rowDelta = Int((translationHeight / estimatedRowHeight).rounded())
        return min(max(0, currentIndex + rowDelta), max(0, rowCount - 1))
    }
}
