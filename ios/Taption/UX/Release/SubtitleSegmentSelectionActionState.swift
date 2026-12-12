import CoreGraphics
import Foundation

struct SubtitleSegmentSelectionActionState: Identifiable, Equatable, Sendable {
    nonisolated struct ResolutionContext: Sendable {
        let rows: [SubtitleSegment]
        let frameRanges: [UUID: SubtitleBoundaryFrameRange]
        let rowIndexByID: [UUID: Int]
        let orderedStartFrames: [Int]

        nonisolated init(
            rows: [SubtitleSegment],
            frameRanges: [UUID: SubtitleBoundaryFrameRange]
        ) {
            self.rows = rows
            self.frameRanges = frameRanges
            var indices: [UUID: Int] = [:]
            indices.reserveCapacity(rows.count)
            var starts: [Int] = []
            starts.reserveCapacity(rows.count)
            for (index, row) in rows.enumerated() {
                indices[row.id] = index
                starts.append(frameRanges[row.id]?.startFrame ?? 0)
            }
            rowIndexByID = indices
            orderedStartFrames = starts
        }

        nonisolated init(from subtitles: [SubtitleSegment], fps: Double) {
            let prepared = TimelineSubtitleSegmentTouchSelectionPolicy.prepareSelectionResolution(
                for: subtitles,
                fps: fps
            )
            self = prepared.context
        }

        nonisolated func lastIndex(startFrameLessThanOrEqualTo targetFrame: Int) -> Int? {
            guard !orderedStartFrames.isEmpty else { return nil }
            var low = 0
            var high = orderedStartFrames.count
            while low < high {
                let mid = (low + high) / 2
                if orderedStartFrames[mid] <= targetFrame {
                    low = mid + 1
                } else {
                    high = mid
                }
            }
            let resolved = low - 1
            return resolved >= 0 ? resolved : nil
        }
    }

    enum Direction: String, Sendable {
        case previous
        case next
    }

    /// Phase 3 (A4 #9 올가미): whether the moving (non-anchor) edge of the
    /// selection can still travel one row further left / right. Precomputed by
    /// the presenting surface so the popup can disable its range steppers
    /// without owning the row list.
    nonisolated struct RangeStepAvailability: Equatable, Sendable {
        var canStepBackward: Bool
        var canStepForward: Bool

        nonisolated init(canStepBackward: Bool = false, canStepForward: Bool = false) {
            self.canStepBackward = canStepBackward
            self.canStepForward = canStepForward
        }

        nonisolated static let none = RangeStepAvailability()
    }

    let id: UUID
    let anchorSegmentID: UUID
    let selectedSegmentIDs: [UUID]
    let targetSegmentID: UUID?
    let direction: Direction?
    let startFrame: Int
    let endFrame: Int

    init(
        anchorSegmentID: UUID,
        selectedSegmentIDs: [UUID],
        targetSegmentID: UUID?,
        direction: Direction?,
        startFrame: Int,
        endFrame: Int,
        id: UUID = UUID()
    ) {
        self.id = id
        self.anchorSegmentID = anchorSegmentID
        self.selectedSegmentIDs = selectedSegmentIDs
        self.targetSegmentID = targetSegmentID
        self.direction = direction
        self.startFrame = startFrame
        self.endFrame = endFrame
    }

    var selectionCount: Int {
        selectedSegmentIDs.count
    }

    var allowsMerge: Bool {
        selectionCount >= 2
    }

    var allowsOverwrite: Bool {
        selectionCount >= 2
    }

    var orderedDeleteSegmentIDs: [UUID] {
        selectedSegmentIDs
    }

    static func resolve(
        from subtitles: [SubtitleSegment],
        anchorSegmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        fps: Double
    ) -> SubtitleSegmentSelectionActionState? {
        resolve(
            using: ResolutionContext(from: subtitles, fps: fps),
            anchorSegmentID: anchorSegmentID,
            translationX: translationX,
            targetFrame: targetFrame
        )
    }

    /// Selection sweep on the subtitle track: the direction comes from where
    /// the finger is (`targetFrame` against the anchor's start), not from a
    /// translation distance. BUG-015: the sweep passed a translation of ±1,
    /// below the 24 pt direction threshold, so every sweep resolved to the
    /// anchor alone and never opened the selection popup.
    static func resolveSweep(
        using context: ResolutionContext,
        anchorSegmentID: UUID,
        targetFrame: Int
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchorRange = context.frameRanges[anchorSegmentID] else {
            return nil
        }
        let threshold = SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation
        let translationX: CGFloat
        if targetFrame == anchorRange.startFrame {
            translationX = 0
        } else {
            translationX = targetFrame < anchorRange.startFrame ? -threshold : threshold
        }
        return resolve(
            using: context,
            anchorSegmentID: anchorSegmentID,
            translationX: translationX,
            targetFrame: targetFrame
        )
    }

    static func resolve(
        using context: ResolutionContext,
        anchorSegmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?
    ) -> SubtitleSegmentSelectionActionState? {
        let rows = context.rows
        let frameRanges = context.frameRanges

        guard let anchorIndex = context.rowIndexByID[anchorSegmentID],
              let anchorRange = frameRanges[anchorSegmentID] else {
            return nil
        }

        guard let direction = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX) else {
            return SubtitleSegmentSelectionActionState(
                anchorSegmentID: anchorSegmentID,
                selectedSegmentIDs: [anchorSegmentID],
                targetSegmentID: nil,
                direction: nil,
                startFrame: anchorRange.startFrame,
                endFrame: anchorRange.endFrame
            )
        }

        let resolvedTargetIndex: Int
        if let targetFrame {
            let lastIndexBeforeFrame = context.lastIndex(startFrameLessThanOrEqualTo: targetFrame)
            switch direction {
            case .next:
                resolvedTargetIndex = max(anchorIndex, lastIndexBeforeFrame ?? anchorIndex)
            case .previous:
                resolvedTargetIndex = min(anchorIndex, lastIndexBeforeFrame ?? 0)
            }
        } else {
            switch direction {
            case .next:
                resolvedTargetIndex = min(rows.count - 1, anchorIndex + 1)
            case .previous:
                resolvedTargetIndex = max(0, anchorIndex - 1)
            }
        }

        return make(
            using: context,
            anchorIndex: anchorIndex,
            targetIndex: resolvedTargetIndex
        )
    }

    /// Builds the inclusive anchor↔target range selection. The direction is
    /// derived from the index comparison, which matches the drag-derived
    /// direction because `resolve` always clamps the target on the dragged side
    /// of the anchor.
    private static func make(
        using context: ResolutionContext,
        anchorIndex: Int,
        targetIndex: Int,
        id: UUID = UUID()
    ) -> SubtitleSegmentSelectionActionState? {
        let rows = context.rows
        let frameRanges = context.frameRanges
        guard rows.indices.contains(anchorIndex), rows.indices.contains(targetIndex) else {
            return nil
        }

        let lowerIndex = min(anchorIndex, targetIndex)
        let upperIndex = max(anchorIndex, targetIndex)
        var selectedIDs: [UUID] = []
        selectedIDs.reserveCapacity(max(0, upperIndex - lowerIndex + 1))
        var resolvedStartFrame = Int.max
        var resolvedEndFrame = Int.min
        for index in lowerIndex...upperIndex {
            let row = rows[index]
            selectedIDs.append(row.id)
            guard let range = frameRanges[row.id] else { continue }
            resolvedStartFrame = min(resolvedStartFrame, range.startFrame)
            resolvedEndFrame = max(resolvedEndFrame, range.endFrame)
        }
        guard resolvedStartFrame != Int.max, resolvedEndFrame != Int.min else {
            return nil
        }

        let targetSegmentID = targetIndex == anchorIndex ? nil : rows[targetIndex].id
        let resolvedDirection: Direction?
        if targetIndex == anchorIndex {
            resolvedDirection = nil
        } else {
            resolvedDirection = targetIndex > anchorIndex ? .next : .previous
        }
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: rows[anchorIndex].id,
            selectedSegmentIDs: selectedIDs,
            targetSegmentID: targetSegmentID,
            direction: resolvedDirection,
            startFrame: resolvedStartFrame,
            endFrame: resolvedEndFrame,
            id: id
        )
    }

    /// Phase 3 (A4 #9 올가미): index of the moving (non-anchor) edge. Equal to
    /// the anchor index while only the anchor row is selected.
    private func movingEdgeIndex(using context: ResolutionContext) -> (anchor: Int, target: Int)? {
        guard let anchorIndex = context.rowIndexByID[anchorSegmentID] else { return nil }
        let targetIndex = targetSegmentID.flatMap { context.rowIndexByID[$0] } ?? anchorIndex
        return (anchorIndex, targetIndex)
    }

    /// Moves the moving (non-anchor) edge one row toward `step`
    /// (`-1` = previous / left, `+1` = next / right) while the anchor stays put.
    /// This mirrors shift+arrow text selection: from a single-row selection the
    /// first step picks the direction, stepping back toward the anchor shrinks
    /// the range, and stepping past the anchor flips to the other side.
    /// Returns `nil` when the edge is already clamped at the first / last row.
    /// The selection `id` is preserved so the presented popup is updated in
    /// place instead of being torn down and re-presented.
    func steppingTarget(
        using context: ResolutionContext,
        step: Int
    ) -> SubtitleSegmentSelectionActionState? {
        guard step != 0, let indices = movingEdgeIndex(using: context) else { return nil }
        let proposed = indices.target + step
        guard context.rows.indices.contains(proposed) else { return nil }
        return Self.make(
            using: context,
            anchorIndex: indices.anchor,
            targetIndex: proposed,
            id: id
        )
    }

    func canStepTarget(using context: ResolutionContext, step: Int) -> Bool {
        guard step != 0, let indices = movingEdgeIndex(using: context) else { return false }
        return context.rows.indices.contains(indices.target + step)
    }

    func rangeStepAvailability(using context: ResolutionContext) -> RangeStepAvailability {
        RangeStepAvailability(
            canStepBackward: canStepTarget(using: context, step: -1),
            canStepForward: canStepTarget(using: context, step: 1)
        )
    }
}
