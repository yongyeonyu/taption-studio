import Foundation

nonisolated struct SubtitleSegmentIndexSnapshot: Equatable, Sendable {
    let displayIndexByID: [UUID: Int]
    let displayOffsetByID: [UUID: Int]
    let exportCueIndexByID: [UUID: Int]

    nonisolated init(displayRows: [SubtitleSegment], exportRows: [SubtitleSegment]) {
        var indices: [UUID: Int] = [:]
        var offsets: [UUID: Int] = [:]
        indices.reserveCapacity(displayRows.count)
        offsets.reserveCapacity(displayRows.count)
        for (offset, segment) in displayRows.enumerated() {
            indices[segment.id] = offset + 1
            offsets[segment.id] = offset
        }
        displayIndexByID = indices
        displayOffsetByID = offsets
        exportCueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(for: exportRows)
    }
}

nonisolated enum SubtitleSegmentIndexing {
    nonisolated static func displayIndexByID(for rows: [SubtitleSegment]) -> [UUID: Int] {
        var result: [UUID: Int] = [:]
        result.reserveCapacity(rows.count)
        for (offset, segment) in rows.enumerated() {
            result[segment.id] = offset + 1
        }
        return result
    }

    nonisolated static func displayOffsetByID(for rows: [SubtitleSegment]) -> [UUID: Int] {
        var result: [UUID: Int] = [:]
        result.reserveCapacity(rows.count)
        for (offset, segment) in rows.enumerated() {
            result[segment.id] = offset
        }
        return result
    }

    nonisolated static func exportCueIndexByID(
        for segments: [SubtitleSegment],
        shouldInclude: (SubtitleSegment) -> Bool = { !$0.isGap }
    ) -> [UUID: Int] {
        var result: [UUID: Int] = [:]
        result.reserveCapacity(segments.count)
        var cueIndex = 1
        for segment in segments where shouldInclude(segment) {
            result[segment.id] = cueIndex
            cueIndex += 1
        }
        return result
    }

    nonisolated static func gapInclusiveMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        targetStartFrame: Int,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex),
              let movingRange = rangeForSegment(rows[movingIndex]) else {
            return movingIndex
        }
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetStartFrame < movingRange.startFrame
            ? .left
            : (targetStartFrame > movingRange.startFrame ? .right : .none)
        return moveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            frame: targetStartFrame,
            direction: direction,
            includesGapRows: true,
            countsRightMoveByEndFrame: false,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func gapInclusiveMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex),
              let movingRange = rangeForSegment(rows[movingIndex]) else {
            return movingIndex
        }
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            cursorFrame < movingRange.startFrame
            ? .left
            : (cursorFrame > movingRange.startFrame ? .right : .none)
        return gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: cursorFrame,
            direction: direction,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func gapInclusiveMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        countsRightMoveByEndFrame: Bool = true,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        return moveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            frame: cursorFrame,
            direction: direction,
            includesGapRows: true,
            countsRightMoveByEndFrame: countsRightMoveByEndFrame,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func subtitleOnlyMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        targetStartFrame: Int,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex),
              let movingRange = rangeForSegment(rows[movingIndex]) else {
            return movingIndex
        }
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            targetStartFrame < movingRange.startFrame
            ? .left
            : (targetStartFrame > movingRange.startFrame ? .right : .none)
        return moveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            frame: targetStartFrame,
            direction: direction,
            includesGapRows: false,
            countsRightMoveByEndFrame: false,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func subtitleOnlyMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex),
              let movingRange = rangeForSegment(rows[movingIndex]) else {
            return movingIndex
        }
        let direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection =
            cursorFrame < movingRange.startFrame
            ? .left
            : (cursorFrame > movingRange.startFrame ? .right : .none)
        return subtitleOnlyMoveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: cursorFrame,
            direction: direction,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func subtitleOnlyMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        return moveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            frame: cursorFrame,
            direction: direction,
            includesGapRows: false,
            countsRightMoveByEndFrame: true,
            rangeForSegment: rangeForSegment
        )
    }

    private nonisolated static func moveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        frame: Int,
        direction: SubtitleSegmentDragPreviewPolicy.MoveCursorDirection,
        includesGapRows: Bool,
        countsRightMoveByEndFrame: Bool,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        let clampedFrame = max(0, frame)
        var insertionIndex = 0
        for (offset, row) in rows.enumerated() where offset != movingIndex {
            guard includesGapRows || !row.isGap else {
                continue
            }
            guard let range = rangeForSegment(row) else {
                continue
            }
            let isAheadOfCursor = switch direction {
            case .right:
                if countsRightMoveByEndFrame {
                    range.endFrame <= clampedFrame
                } else if offset == movingIndex + 1 {
                    range.startFrame <= clampedFrame
                } else {
                    range.startFrame < clampedFrame
                }
            case .left:
                range.endFrame <= clampedFrame
            case .none:
                false
            }
            guard isAheadOfCursor else { continue }
            insertionIndex += 1
        }
        return min(max(insertionIndex, 0), max(0, rows.count - 1))
    }
}
