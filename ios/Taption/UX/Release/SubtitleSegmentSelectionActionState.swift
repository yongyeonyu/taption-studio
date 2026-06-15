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

        let lowerIndex = min(anchorIndex, resolvedTargetIndex)
        let upperIndex = max(anchorIndex, resolvedTargetIndex)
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

        let targetSegmentID = resolvedTargetIndex == anchorIndex ? nil : rows[resolvedTargetIndex].id
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: anchorSegmentID,
            selectedSegmentIDs: selectedIDs,
            targetSegmentID: targetSegmentID,
            direction: targetSegmentID == nil ? nil : direction,
            startFrame: resolvedStartFrame,
            endFrame: resolvedEndFrame
        )
    }
}
