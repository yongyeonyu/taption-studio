import Foundation

struct SubtitleSegmentIndexSnapshot: Equatable, Sendable {
    let displayIndexByID: [UUID: Int]
    let displayOffsetByID: [UUID: Int]
    let exportCueIndexByID: [UUID: Int]

    nonisolated init(displayRows: [SubtitleSegment], exportRows: [SubtitleSegment]) {
        displayIndexByID = SubtitleSegmentIndexing.displayIndexByID(for: displayRows)
        displayOffsetByID = SubtitleSegmentIndexing.displayOffsetByID(for: displayRows)
        exportCueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(for: exportRows)
    }
}

enum SubtitleSegmentIndexing {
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

        let durationFrames = max(1, movingRange.endFrame - movingRange.startFrame)
        let cursorFrame = targetStartFrame > movingRange.startFrame
            ? targetStartFrame + durationFrames
            : targetStartFrame
        if cursorFrame == movingRange.startFrame {
            return movingIndex
        }

        return gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: movingIndex,
            cursorFrame: cursorFrame,
            rangeForSegment: rangeForSegment
        )
    }

    nonisolated static func gapInclusiveMoveInsertionIndex(
        rows: [SubtitleSegment],
        movingIndex: Int,
        cursorFrame: Int,
        rangeForSegment: (SubtitleSegment) -> (startFrame: Int, endFrame: Int)?
    ) -> Int {
        guard rows.indices.contains(movingIndex) else {
            return movingIndex
        }

        let clampedCursorFrame = max(0, cursorFrame)
        var insertionIndex = 0
        for (offset, row) in rows.enumerated() where offset != movingIndex {
            guard let range = rangeForSegment(row),
                  range.endFrame <= clampedCursorFrame else {
                continue
            }
            insertionIndex += 1
        }
        return min(max(insertionIndex, 0), max(0, rows.count - 1))
    }
}
