import Testing
@testable import Taption

@MainActor
struct ContentViewModelDragTransactionTests {
    @Test func boundaryDragKeepsDocumentStableUntilReleaseAndCommitsOneUndoStep() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary-drag-transaction.mp4"
        )
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge)

        #expect(model.subtitles == [left, right])
        #expect(model.selectedSubtitleID == left.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleBoundaryDrag(segmentID: left.id, edge: .end, behavior: .singleEdge, targetFrame: 45)

        let adjustedLeft = try! #require(model.subtitles.first { $0.id == left.id })
        let adjustedRight = try! #require(model.subtitles.first { $0.id == right.id })
        #expect(FrameClockSync.segmentFrameRange(for: adjustedLeft, fps: 30).upperBound == 45)
        #expect(FrameClockSync.segmentFrameRange(for: adjustedRight, fps: 30).lowerBound == 45)
        #expect(model.statusMessage == AppUIStrings.segmentBoundaryAdjustedMessage)
        #expect(model.canUndoSubtitleEdit == true)

        model.undoSubtitleEdit()
        #expect(model.subtitles == [left, right])
    }

    @Test func segmentMoveKeepsDocumentStableUntilReleaseAndCommitsOneUndoStep() {
        let model = ContentViewModel(previewMode: false)
        let previous = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Previous")
        let current = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Current")
        let next = SubtitleSegment(index: 3, start: 4.0, end: 5.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "segment-move-transaction.mp4"
        )
        model.subtitles = [previous, current, next]

        model.beginSubtitleSegmentMove(segmentID: current.id)

        #expect(model.subtitles == [previous, current, next])
        #expect(model.selectedSubtitleID == current.id)
        #expect(model.canUndoSubtitleEdit == false)

        model.finishSubtitleSegmentMove(segmentID: current.id, targetStartFrame: 31)

        let moved = try! #require(model.subtitles.first { $0.id == current.id })
        #expect(FrameClockSync.segmentFrameRange(for: moved, fps: 30).lowerBound == 30)
        #expect(model.statusMessage == AppUIStrings.subtitleSegmentMovedMessage)
        #expect(model.canUndoSubtitleEdit == true)
        #expect(model.selectedSubtitleID == nil)

        model.undoSubtitleEdit()
        #expect(model.subtitles == [previous, current, next])
    }

    @Test func segmentMoveReleasePreservesTheSyntheticSilenceRowShownInPreview() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let crossed = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Crossed")
        let moving = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Moving")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "segment-move-silence-row.mp4"
        )
        model.subtitles = [first, crossed, moving]

        let previewGap = try #require(model.timelineSubtitles.first { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
            return range.lowerBound == 30 && range.upperBound == 60
        })
        model.beginSubtitleSegmentMove(segmentID: moving.id)

        #expect(model.timelineDragSession?.segmentMove?.moveContext.rows.contains {
            $0.id == previewGap.id
        } == true)

        model.finishSubtitleSegmentMove(segmentID: moving.id, targetStartFrame: 60)

        #expect(model.subtitles.map(\.id) == [first.id, moving.id, crossed.id])
        let committedFirst = try #require(model.subtitles.first { $0.id == first.id })
        let committedMoving = try #require(model.subtitles.first { $0.id == moving.id })
        let committedCrossed = try #require(model.subtitles.first { $0.id == crossed.id })
        #expect(FrameClockSync.segmentFrameRange(for: committedFirst, fps: 30) == 0...30)
        #expect(FrameClockSync.segmentFrameRange(for: committedMoving, fps: 30) == 60...90)
        #expect(FrameClockSync.segmentFrameRange(for: committedCrossed, fps: 30) == 90...120)
        #expect(model.timelineSubtitles.contains { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
            return range.lowerBound == 30 && range.upperBound == 60
        })
        #expect(model.canUndoSubtitleEdit == true)
    }

    @Test func segmentMoveCancellationRestoresNormalStateWithoutMutation() {
        let model = ContentViewModel(previewMode: false)
        let segment = SubtitleSegment(
            index: 1,
            start: 1,
            end: 2,
            text: "Movable"
        )
        model.subtitles = [segment]

        model.beginSubtitleSegmentMove(segmentID: segment.id)
        #expect(model.selectedSubtitleID == segment.id)

        model.cancelSubtitleSegmentMove(segmentID: segment.id)

        #expect(model.subtitles == [segment])
        #expect(model.timelineDragSession == nil)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.canUndoSubtitleEdit == false)
    }

    @Test func boundaryDragCancellationDiscardsSessionWithoutDocumentMutation() {
        let model = ContentViewModel(previewMode: false)
        let left = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Left")
        let right = SubtitleSegment(index: 2, start: 1.0, end: 2.0, text: "Right")
        model.subtitles = [left, right]

        model.beginSubtitleBoundaryDrag(
            segmentID: left.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.cancelSubtitleBoundaryDrag()

        #expect(model.subtitles == [left, right])
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.timelineDragSession == nil)
    }
}
