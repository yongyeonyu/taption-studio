import Foundation

nonisolated struct SubtitleSegmentIndexSnapshot: Equatable, Sendable {
    /// Zero-based display-row offset per ID. The 1-based display index is
    /// `offset + 1`. Two previously bundled dictionaries were unconsumed
    /// duplicates rebuilt on every cold timeline pass and were removed: the
    /// separate `displayIndexByID` (an `offset + 1` mirror), and
    /// `exportCueIndexByID` — `SRTFormatter` recomputes its own cue map from the
    /// live segments at export time, so the cached copy had no reader.
    let displayOffsetByID: [UUID: Int]

    nonisolated init(displayRows: [SubtitleSegment]) {
        var offsets: [UUID: Int] = [:]
        offsets.reserveCapacity(displayRows.count)
        for (offset, segment) in displayRows.enumerated() {
            offsets[segment.id] = offset
        }
        displayOffsetByID = offsets
    }

}

nonisolated enum SubtitleSegmentIndexing {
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
        let adapterDirection: SubtitleSegmentInteractionEngineAdapter.MoveDirection? =
            switch direction {
            case .left: .previous
            case .right: .next
            case .none: nil
            }
        return SubtitleSegmentInteractionEngineAdapter.insertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: frame,
            direction: adapterDirection,
            includesSilenceRows: includesGapRows,
            countsRightMoveByEndFrame: countsRightMoveByEndFrame,
            rangeForSegment: rangeForSegment
        )
    }
}
