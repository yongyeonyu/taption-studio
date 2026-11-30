import Testing
@testable import Taption

@MainActor
struct ContentViewModelDragTransactionTests {
    @Test func longPressMoveCommitsFirstAndLastRealSlotsAndReturnsCanonicalStart() throws {
        func makeFixture() -> (
            model: ContentViewModel,
            first: SubtitleSegment,
            moving: SubtitleSegment,
            last: SubtitleSegment
        ) {
            let model = ContentViewModel(previewMode: false)
            let first = SubtitleSegment(
                index: 1,
                start: 1,
                end: 2,
                text: "First"
            )
            let moving = SubtitleSegment(
                index: 2,
                start: 3,
                end: 4,
                text: "Moving"
            )
            let last = SubtitleSegment(
                index: 3,
                start: 5,
                end: 6,
                text: "Last"
            )
            model.videoState = VideoPresentationState(
                currentTime: 3.5,
                duration: 10,
                currentFrame: 105,
                totalFrames: 300,
                fps: 30,
                resolution: .zero,
                sourceName: "committed-outer-slots.mp4"
            )
            model.subtitles = [first, moving, last]
            return (model, first, moving, last)
        }

        func move(
            _ fixture: (
                model: ContentViewModel,
                first: SubtitleSegment,
                moving: SubtitleSegment,
                last: SubtitleSegment
            ),
            targetFrame: Int,
            translationX: CGFloat
        ) -> [Int] {
            let rows = fixture.model.timelineSubtitles
            let manager = SubtitleFrameTrackGestureManager()
            var scrubbedFrames: [Int] = []
            manager.configureCallbacks(SubtitleFrameTrackGestureCallbacks(
                onCancelSubtitleSelectionMove: {},
                onBeginSubtitleBoundaryDrag: { _, _, _ in },
                onFinishSubtitleBoundaryDrag: { _, _, _, _ in },
                onCancelSubtitleBoundaryDrag: {},
                onRequestSubtitleMergeProposal: { _ in },
                onApplySubtitleSegmentUXCommitPlan: { _, _ in },
                onBeginSubtitleSelectionMove: { _ in },
                onFinishSubtitleSelectionMove: { _, _ in },
                onBeginSubtitleSegmentMove: { segmentID in
                    fixture.model.beginSubtitleSegmentMove(segmentID: segmentID)
                },
                onFinishSubtitleSegmentMove: { segmentID, commitFrame in
                    fixture.model.finishSubtitleSegmentMove(
                        segmentID: segmentID,
                        targetStartFrame: commitFrame
                    )
                },
                onCancelSubtitleSegmentMove: { segmentID in
                    fixture.model.cancelSubtitleSegmentMove(
                        segmentID: segmentID
                    )
                },
                onTouchSelectSubtitleSegment: { _ in },
                onCancelSubtitleSelectionAction: {},
                onUserNavigationStarted: {},
                onScrubToFrame: { frame, _ in
                    scrubbedFrames.append(frame)
                },
                onCommitSubtitleMoveToFrame: { frame in
                    scrubbedFrames.append(frame)
                }
            ))
            manager.beginSegmentLongPressMerge(
                segmentID: fixture.moving.id,
                subtitles: rows,
                videoState: fixture.model.videoState
            )
            _ = manager.updateSegmentLongPressMerge(
                segmentID: fixture.moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: fixture.model.videoState,
                totalFrames: 300
            )
            manager.finishSegmentLongPressMerge(
                segmentID: fixture.moving.id,
                translationX: translationX,
                targetFrame: targetFrame,
                subtitles: rows,
                videoState: fixture.model.videoState,
                totalFrames: 300
            )
            return scrubbedFrames
        }

        let firstFixture = makeFixture()
        let firstScrubs = move(
            firstFixture,
            targetFrame: 0,
            translationX: -240
        )
        #expect(firstFixture.model.subtitles.filter { !$0.isGap }.map(\.id) == [
            firstFixture.moving.id,
            firstFixture.first.id,
            firstFixture.last.id,
        ])
        let firstCommitted = try #require(
            firstFixture.model.subtitles.first {
                $0.id == firstFixture.moving.id
            }
        )
        #expect(firstScrubs.last == FrameClockSync.segmentFrameRange(
            for: firstCommitted,
            fps: 30
        ).lowerBound)

        let lastFixture = makeFixture()
        let lastScrubs = move(
            lastFixture,
            targetFrame: 300,
            translationX: 240
        )
        #expect(lastFixture.model.subtitles.filter { !$0.isGap }.map(\.id) == [
            lastFixture.first.id,
            lastFixture.last.id,
            lastFixture.moving.id,
        ])
        let lastCommitted = try #require(
            lastFixture.model.subtitles.first {
                $0.id == lastFixture.moving.id
            }
        )
        #expect(lastScrubs.last == FrameClockSync.segmentFrameRange(
            for: lastCommitted,
            fps: 30
        ).lowerBound)
    }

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

    /// SEGEDT1130: a detached diamond dragged into a stored silence row must
    /// not leave the subtitle overlapping that row.
    @Test func diamondMoveIntoStoredSilenceRowLeavesNoOverlap() throws {
        let model = ContentViewModel(previewMode: false)
        let speech = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Speech")
        let silence = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 3.0,
            text: "",
            isGap: true,
            source: "WhisperKit Progressive Silence"
        )
        let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: .zero,
            sourceName: "diamond-into-silence.mp4"
        )
        model.subtitles = [speech, silence, next]

        model.beginSubtitleBoundaryDrag(segmentID: speech.id, edge: .end, behavior: .diamondMove)
        model.finishSubtitleBoundaryDrag(segmentID: speech.id, edge: .end, behavior: .diamondMove, targetFrame: 45)

        let movedSpeech = try #require(model.subtitles.first { $0.id == speech.id })
        #expect(FrameClockSync.segmentFrameRange(for: movedSpeech, fps: 30).upperBound == 45)
        let speechEnd = FrameClockSync.segmentFrameRange(for: movedSpeech, fps: 30).upperBound
        for row in model.subtitles where row.id != speech.id {
            let range = FrameClockSync.segmentFrameRange(for: row, fps: 30)
            #expect(range.lowerBound >= speechEnd, "row \(row.index) isGap=\(row.isGap) starts at \(range.lowerBound)")
        }
        #expect(model.overlappingSubtitleIDs.isEmpty)
    }

    /// SEGEDT1130: the silence row that touched the edge follows it back, and
    /// a silence row the edge swallows whole is removed.
    @Test func diamondMoveKeepsStoredSilenceContiguousAndRemovesASwallowedRow() throws {
        func makeModel() -> (ContentViewModel, SubtitleSegment, SubtitleSegment, SubtitleSegment) {
            let model = ContentViewModel(previewMode: false)
            let speech = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "Speech")
            let silence = SubtitleSegment(
                index: 2, start: 1.0, end: 3.0, text: "", isGap: true,
                source: "WhisperKit Progressive Silence"
            )
            let next = SubtitleSegment(index: 3, start: 3.0, end: 4.0, text: "Next")
            model.videoState = VideoPresentationState(
                currentTime: 0, duration: 5, currentFrame: 0, totalFrames: 150,
                fps: 30, resolution: .zero, sourceName: "diamond-silence.mp4"
            )
            model.subtitles = [speech, silence, next]
            return (model, speech, silence, next)
        }

        let (retreat, speech, silence, next) = makeModel()
        retreat.beginSubtitleBoundaryDrag(segmentID: speech.id, edge: .end, behavior: .diamondMove)
        retreat.finishSubtitleBoundaryDrag(segmentID: speech.id, edge: .end, behavior: .diamondMove, targetFrame: 20)
        let grownSilence = try #require(retreat.subtitles.first { $0.id == silence.id })
        #expect(FrameClockSync.segmentFrameRange(for: grownSilence, fps: 30) == 20...90)
        #expect(retreat.subtitles.first { $0.id == next.id } == next)

        let (swallow, speech2, silence2, next2) = makeModel()
        swallow.beginSubtitleBoundaryDrag(segmentID: speech2.id, edge: .end, behavior: .diamondMove)
        swallow.finishSubtitleBoundaryDrag(segmentID: speech2.id, edge: .end, behavior: .diamondMove, targetFrame: 90)
        let grownSpeech = try #require(swallow.subtitles.first { $0.id == speech2.id })
        #expect(FrameClockSync.segmentFrameRange(for: grownSpeech, fps: 30).upperBound == 90)
        #expect(!swallow.subtitles.contains { $0.id == silence2.id })
        #expect(swallow.subtitles.first { $0.id == next2.id }?.start == next2.start)
        #expect(swallow.overlappingSubtitleIDs.isEmpty)
        swallow.undoSubtitleEdit()
        #expect(swallow.subtitles.map(\.id) == [speech2.id, silence2.id, next2.id])

        let (startEdge, speech3, silence3, next3) = makeModel()
        startEdge.beginSubtitleBoundaryDrag(segmentID: next3.id, edge: .start, behavior: .diamondMove)
        startEdge.finishSubtitleBoundaryDrag(segmentID: next3.id, edge: .start, behavior: .diamondMove, targetFrame: 60)
        let trimmed = try #require(startEdge.subtitles.first { $0.id == silence3.id })
        #expect(FrameClockSync.segmentFrameRange(for: trimmed, fps: 30) == 30...60)
        #expect(startEdge.subtitles.first { $0.id == speech3.id } == speech3)
        #expect(startEdge.overlappingSubtitleIDs.isEmpty)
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
        #expect(model.selectedSubtitleID == current.id)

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

        let trailingGap = try #require(model.subtitles.first { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)
            return range.lowerBound == 120 && range.upperBound == 150
        })
        #expect(model.subtitles.map(\.id) == [
            first.id,
            previewGap.id,
            moving.id,
            crossed.id,
            trailingGap.id,
        ])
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

    @Test func syntheticSilenceCanMoveDirectlyAndCommitsOneUndoStep() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "direct-silence-move.mp4"
        )
        model.subtitles = [first, second]
        let initialTimelineRows = model.timelineSubtitles
        let gap = try #require(initialTimelineRows.first { $0.isGap })
        let trailingGap = try #require(initialTimelineRows.last { $0.isGap })

        model.beginSubtitleSegmentMove(segmentID: gap.id)
        #expect(model.selectedSubtitleID == gap.id)
        model.finishSubtitleSegmentMove(segmentID: gap.id, targetStartFrame: 90)

        #expect(model.subtitles.map(\.id) == [first.id, second.id, gap.id, trailingGap.id])
        let movedGap = try #require(model.subtitles.first { $0.id == gap.id })
        #expect(movedGap.isGap)
        #expect(FrameClockSync.segmentFrameRange(for: movedGap, fps: 30) == 60...90)
        let preservedTrailingGap = try #require(model.subtitles.first { $0.id == trailingGap.id })
        #expect(FrameClockSync.segmentFrameRange(for: preservedTrailingGap, fps: 30) == 90...120)
        #expect(model.canUndoSubtitleEdit)

        model.undoSubtitleEdit()
        #expect(model.subtitles == [first, second])
    }

    @Test func syntheticSilenceReturnToOriginalRangeIsACompleteNoOp() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 45,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-return-no-op.mp4"
        )
        model.subtitles = [first, second]
        model.resetSubtitleSaveBaseline()
        let canonicalBefore = model.subtitles
        let timelineBefore = model.timelineSubtitles
        let gap = try #require(timelineBefore.first { segment in
            segment.isGap
                && FrameClockSync.segmentFrameRange(for: segment, fps: 30)
                    == 30...60
        })

        model.beginSubtitleSegmentMove(segmentID: gap.id)
        model.finishSubtitleSegmentMove(
            segmentID: gap.id,
            targetStartFrame: 30
        )

        #expect(model.subtitles == canonicalBefore)
        #expect(model.timelineSubtitles == timelineBefore)
        #expect(!model.canUndoSubtitleEdit)
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.statusMessage != AppUIStrings.subtitleSegmentMovedMessage)
    }

    @Test func fixedOuterSilenceBoundaryAdjustmentsAreCompleteNoOps() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "fixed-outer-silence-boundary-no-op.mp4"
        )
        model.subtitles = [first, second]
        model.resetSubtitleSaveBaseline()
        let canonicalBefore = model.subtitles
        let timelineBefore = model.timelineSubtitles
        let revisionBefore = model.subtitleSourceRevision
        let leadingGap = try #require(timelineBefore.first { segment in
            segment.isGap
                && FrameClockSync.segmentFrameRange(for: segment, fps: 30)
                    == 0...30
        })
        let trailingGap = try #require(timelineBefore.first { segment in
            segment.isGap
                && FrameClockSync.segmentFrameRange(for: segment, fps: 30)
                    == 90...120
        })

        _ = model.adjustSubtitleBoundary(
            segmentID: leadingGap.id,
            edge: .start,
            targetFrame: 10
        )
        _ = model.adjustSubtitleBoundary(
            segmentID: trailingGap.id,
            edge: .end,
            targetFrame: 100
        )

        #expect(model.subtitles == canonicalBefore)
        #expect(model.timelineSubtitles == timelineBefore)
        #expect(model.subtitleSourceRevision == revisionBefore)
        #expect(model.timelineDragSession == nil)
        #expect(!model.canUndoSubtitleEdit)
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(model.statusMessage != AppUIStrings.segmentBoundaryAdjustedMessage)
    }

    @Test func silenceMoveHighlightsOnlyChangedRowsAndSaveBaselineClearsThem() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-highlight.mp4"
        )
        model.subtitles = [first, second]
        model.resetSubtitleSaveBaseline()
        let baselineRows = model.timelineSubtitles
        let movingGap = try #require(baselineRows.first { $0.isGap })
        let unchangedTrailingGap = try #require(baselineRows.last { $0.isGap })

        model.beginSubtitleSegmentMove(segmentID: movingGap.id)
        model.finishSubtitleSegmentMove(
            segmentID: movingGap.id,
            targetStartFrame: 90
        )

        #expect(model.unsavedSubtitleChanges.timingChangedIDs == [
            movingGap.id,
            second.id,
        ])
        #expect(model.unsavedSubtitleChanges.timingHighlightedIDs == [
            movingGap.id,
            second.id,
        ])
        #expect(!model.unsavedSubtitleChanges.timingChangedIDs.contains(first.id))
        #expect(!model.unsavedSubtitleChanges.timingChangedIDs.contains(unchangedTrailingGap.id))

        model.resetSubtitleSaveBaseline()
        #expect(model.unsavedSubtitleChanges == .empty)
    }

    @Test func zeroFrameSilenceBoundaryDeletesOnceAndOneUndoRestoresIt() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-boundary-delete.mp4"
        )
        model.subtitles = [first, second]
        let gap = try #require(model.timelineSubtitles.first { segment in
            guard segment.isGap else { return false }
            return FrameClockSync.segmentFrameRange(for: segment, fps: 30) == 30...60
        })

        model.beginSubtitleBoundaryDrag(
            segmentID: gap.id,
            edge: .start,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: gap.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: 60
        )

        #expect(!model.timelineSubtitles.contains { $0.id == gap.id })
        #expect(model.canUndoSubtitleEdit)
        #expect(FrameClockSync.segmentFrameRange(for: model.subtitles[0], fps: 30) == 30...60)
        #expect(FrameClockSync.segmentFrameRange(for: model.subtitles[1], fps: 30) == 60...90)

        model.undoSubtitleEdit()
        let restoredGap = try #require(model.timelineSubtitles.first { $0.id == gap.id })
        #expect(FrameClockSync.segmentFrameRange(for: restoredGap, fps: 30) == 30...60)
        #expect(model.subtitles == [first, second])
        #expect(!model.canUndoSubtitleEdit)
    }

    @Test func cancellingSilenceBoundaryDragRestoresExactCanonicalState() throws {
        let model = ContentViewModel(previewMode: false)
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-boundary-cancel.mp4"
        )
        model.subtitles = [first, second]
        let before = model.subtitles
        let gap = try #require(model.timelineSubtitles.first { $0.isGap })

        model.beginSubtitleBoundaryDrag(
            segmentID: gap.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.cancelSubtitleBoundaryDrag()

        #expect(model.subtitles == before)
        #expect(model.timelineDragSession == nil)
        #expect(!model.canUndoSubtitleEdit)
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
