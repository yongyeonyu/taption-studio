import Testing
@testable import Taption

struct SubtitleSegmentIndexingTests {
    @Test func exactSelfSnapKeepsCurrentIndexAcrossGapInclusiveRows() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let gap = SubtitleTimelineRows.silenceSegment(
            startFrame: 30,
            endFrame: 60,
            fps: 30,
            index: 2
        )
        let moving = SubtitleSegment(index: 3, start: 2, end: 3, text: "Moving")
        let last = SubtitleSegment(index: 4, start: 3, end: 4, text: "Last")
        let rows = [first, gap, moving, last]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 30)

        let targetIndex = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 2,
            targetStartFrame: 60
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }
        let cursorIndex = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 2,
            cursorFrame: 60
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }

        #expect(targetIndex == 2)
        #expect(cursorIndex == 2)
    }

    @Test func exactSelfSnapKeepsFirstMiddleAndLastSubtitleOnlyIndices() {
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "First"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Middle"),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "Last")
        ]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 30)

        for movingIndex in rows.indices {
            let startFrame = ranges[rows[movingIndex].id]!.startFrame
            let resolved = SubtitleSegmentIndexing.subtitleOnlyMoveInsertionIndex(
                rows: rows,
                movingIndex: movingIndex,
                targetStartFrame: startFrame
            ) { row in
                ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
            }
            #expect(resolved == movingIndex)
        }
    }

    @Test func finishedSelfSnapPreservesPersistentIndicesByteForByte() {
        let rows = [
            SubtitleSegment(index: 101, start: 0, end: 1, text: "First"),
            SubtitleSegment(index: 407, start: 1, end: 2, text: "Moving"),
            SubtitleSegment(index: 990, start: 2, end: 3, text: "Last")
        ]
        let context = SubtitleBoundaryAdjustment.dragContext(
            from: rows,
            fps: 30,
            totalFrames: 90
        )

        let result = SubtitleBoundaryAdjustment.finishedWholeSegmentMoveRows(
            from: rows,
            segmentID: rows[1].id,
            targetStartFrame: 30,
            fps: 30,
            totalFrames: 90,
            context: context
        )

        #expect(result == rows)
        #expect(result.map(\.index) == [101, 407, 990])
    }

    @Test func indexSnapshotSeparatesMoveDisplayRowsFromExportCues() {
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let second = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "B")
        let snapshot = SubtitleSegmentIndexSnapshot(displayRows: [first, gap, second])

        // Display index is offset + 1; the duplicate index dictionaries were
        // removed. Export cue numbering lives on the static function that
        // `SRTFormatter` recomputes at export time, not on the cached snapshot.
        #expect(snapshot.displayOffsetByID[first.id] == 0)
        #expect(snapshot.displayOffsetByID[gap.id] == 1)
        #expect(snapshot.displayOffsetByID[second.id] == 2)

        let exportCueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(
            for: [first, gap, second]
        )
        #expect(exportCueIndexByID[first.id] == 1)
        #expect(exportCueIndexByID[gap.id] == nil)
        #expect(exportCueIndexByID[second.id] == 2)
    }

    @Test func moveInsertionIndexCountsGapRowsAsOrdinaryRows() {
        let moving = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Moving")
        let gap = SubtitleTimelineRows.silenceSegment(startFrame: 30, endFrame: 60, fps: 30, index: 2)
        let trailing = SubtitleSegment(index: 3, start: 2.0, end: 3.0, text: "Trailing")
        let rows = [moving, gap, trailing]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 30)

        let insertionIndex = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 0,
            targetStartFrame: 30
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }

        #expect(insertionIndex == 1)
    }

    @Test func targetStartFrameInsertionIndexResolvesBasedOnStartFrame() {
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let intendedPrevious = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let shouldStayAfterMoving = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")
        let rows = [previous, moving, intendedPrevious, shouldStayAfterMoving]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 100)

        let index1 = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 1,
            targetStartFrame: 266
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }
        #expect(index1 == 1)

        let index2 = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 1,
            targetStartFrame: 430
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }
        #expect(index2 == 2)
    }

    @Test func cursorFrameInsertionIndexDoesNotAddMovingDurationAgain() {
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let intendedPrevious = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let shouldStayAfterMoving = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")
        let rows = [previous, moving, intendedPrevious, shouldStayAfterMoving]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 100)

        let insertionIndex = SubtitleSegmentIndexing.gapInclusiveMoveInsertionIndex(
            rows: rows,
            movingIndex: 1,
            cursorFrame: 430
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }

        #expect(insertionIndex == 2)
    }

    @Test func subtitleOnlyCursorInsertionIndexKeepsExactRightBoundaryBeforeFollowingSubtitle() {
        let previous = SubtitleSegment(index: 1, start: 0.43, end: 2.00, text: "Here 78")
        let moving = SubtitleSegment(index: 2, start: 2.00, end: 3.64, text: "Moving")
        let intendedPrevious = SubtitleSegment(index: 3, start: 3.64, end: 4.30, text: "Okay")
        let shouldStayAfterMoving = SubtitleSegment(index: 4, start: 4.30, end: 5.91, text: "78")
        let rows = [previous, moving, intendedPrevious, shouldStayAfterMoving]
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(from: rows, fps: 100)

        let insertionIndex = SubtitleSegmentIndexing.subtitleOnlyMoveInsertionIndex(
            rows: rows,
            movingIndex: 1,
            cursorFrame: 430
        ) { row in
            ranges[row.id].map { (startFrame: $0.startFrame, endFrame: $0.endFrame) }
        }

        #expect(insertionIndex == 2)
    }
}
