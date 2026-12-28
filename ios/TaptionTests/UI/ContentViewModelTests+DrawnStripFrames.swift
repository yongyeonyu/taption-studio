import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// FEAT-027 4b-iii, the return trip.
///
/// The strip draws the drawn timeline and every write is a stored frame, so each
/// gesture entry point translates. These tests pin the translation itself: a drag
/// that moved nothing writes nothing, a drag of one drawn second writes one
/// second of footage, and a row the strip hands back resolves to the row the
/// document holds. The drawing is pinned by `NLETimelineDisplayTests`; what can
/// go wrong here is the seam.
@MainActor
extension ContentViewModelTests {
    /// Nothing is deleted, so every translation is the identity and every existing
    /// project keeps behaving exactly as it did.
    @Test func aProjectWithoutDeletesTranslatesNothing() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 180, order: 1)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "one")
        ]

        #expect(model.nleTimelineDisplay.isCompressed == false)
        #expect(model.timelineSubtitlesOnDrawnTimeline == model.timelineSubtitles)
        #expect(
            model.storedStripBoundaryFrame(
                segmentID: model.subtitles[0].id,
                edge: .start,
                drawnFrame: 40
            ) == 40
        )
        #expect(
            model.storedStripStartFrame(
                segmentID: model.subtitles[0].id,
                drawnStartFrame: 40
            ) == 40
        )
        #expect(model.storedStripRow(model.timelineSubtitles[0]) == model.timelineSubtitles[0])
    }

    /// A body pass reads the drawn rows many times. Only a subtitle edit or a clip
    /// change may project again, and each must show up in the very next read.
    @Test func theDrawnRowsAreProjectedOnceUntilASubtitleOrClipChanges() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("gone", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "kept"),
            SubtitleSegment(index: 2, start: 4.5, end: 5.5, text: "after")
        ]
        let fps = model.canvasVideoState.normalizedFPS

        let first = model.timelineSubtitlesOnDrawnTimeline
        _ = model.timelineSubtitleFrameIndexOnDrawnTimeline
        let settled = model.drawnTimelineProjectionCount
        for _ in 0..<20 {
            #expect(model.timelineSubtitlesOnDrawnTimeline == first)
            _ = model.timelineSubtitleFrameIndexOnDrawnTimeline
            _ = model.timelineSubtitles
        }
        #expect(model.drawnTimelineProjectionCount == settled)

        // A subtitle edit is visible in the next read, in both the rows and the index.
        model.subtitles = [
            model.subtitles[0],
            SubtitleSegment(index: 2, start: 4.5, end: 5.5, text: "edited")
        ]
        #expect(model.timelineSubtitlesOnDrawnTimeline.contains { $0.text == "edited" })
        #expect(model.drawnTimelineProjectionCount > settled)
        let movedStart = SubtitleTimeEditing.signedFrame(
            for: model.timelineSubtitlesOnDrawnTimeline.first { $0.text == "edited" }!.start,
            fps: fps
        )
        #expect(
            model.timelineSubtitleFrameIndexOnDrawnTimeline == FrameClockSegmentIndex(
                subtitles: model.timelineSubtitlesOnDrawnTimeline,
                fps: fps
            )
        )

        // Restoring the clip is a clip change: the row moves back to stored time.
        model.nleTimelineClips = [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("gone", 60, 120, order: 1),
            drawnStripClip("c", 120, 180, order: 2)
        ]
        let restoredStart = SubtitleTimeEditing.signedFrame(
            for: model.timelineSubtitlesOnDrawnTimeline.first { $0.text == "edited" }!.start,
            fps: fps
        )
        #expect(restoredStart > movedStart)
    }

    /// The SRT a person saves or exports is the film they see, so hidden rows and
    /// the hidden length are gone. The crash-recovery backup restores the document
    /// and keeps stored rows and times.
    @Test func theSRTExportIsDrawnAndTheRecoveryBackupIsStored() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("gone", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "kept"),
            SubtitleSegment(index: 2, start: 2.5, end: 3.5, text: "hidden"),
            SubtitleSegment(index: 3, start: 4.5, end: 5.5, text: "after")
        ]

        let exported = model.srtExportContent(for: .plain)
        #expect(exported.contains("hidden") == false)
        #expect(exported.contains("00:00:02,500 --> 00:00:03,500"))

        let backup = model.srtExportContent(for: .plain, usesStoredTimeline: true)
        #expect(backup.contains("hidden"))
        #expect(backup.contains("00:00:04,500 --> 00:00:05,500"))
    }

    /// The rows the strip draws are the stored rows with the hole closed: the row
    /// inside the hidden clip is gone, the one after it moved left, and the
    /// stored list did not move at all.
    @Test func theStripDrawsTheRowsWithTheHoleClosed() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "kept"),
            SubtitleSegment(index: 2, start: 2.5, end: 3.5, text: "hidden with its clip"),
            SubtitleSegment(index: 3, start: 4.5, end: 5.0, text: "moved left")
        ]

        let drawn = model.timelineSubtitlesOnDrawnTimeline.filter { !$0.isGap }
        #expect(drawn.map(\.text) == ["kept", "moved left"])
        #expect(abs((drawn.first?.start ?? -1) - 0.5) < 0.0001)
        #expect(abs((drawn.last?.start ?? -1) - 2.5) < 0.0001)
        #expect(abs((drawn.last?.end ?? -1) - 3.0) < 0.0001)

        // Stored rows are what a restore brings back and what the panel edits.
        #expect(model.timelineSubtitles.filter { !$0.isGap }.count == 3)
        #expect(model.subtitles.count == 3)
        // The hit-test index follows the drawing, so a tap lands on the block it
        // is over.
        let indexed = model.timelineSubtitleFrameIndexOnDrawnTimeline.segment(id: drawn[1].id)
        #expect(abs((indexed?.start ?? -1) - 2.5) < 0.0001)
    }

    /// A boundary drag arrives in drawn frames. Anchoring on the edge's own drawn
    /// position is what makes the translation exact: the join bias cancels.
    @Test func aBoundaryDragIsTranslatedBackToStoredTime() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 4.0, end: 5.0, text: "after the hole")
        ]
        let id = model.subtitles[0].id

        // Stored 4.0 s is frame 120; drawn that is frame 60, because the hidden
        // clip was two seconds wide.
        #expect(model.stripEdgeAnchors(segmentID: id, edge: .start)?.drawn == 60)
        #expect(model.stripEdgeAnchors(segmentID: id, edge: .start)?.stored == 120)

        // Moving the edge ten drawn frames right moves it ten stored frames right.
        #expect(
            model.storedStripBoundaryFrame(segmentID: id, edge: .start, drawnFrame: 70) == 130
        )
        // A press that moved nothing writes nothing, which is the whole reason
        // the translation is anchored rather than a bare point inverse: a point
        // inverse would answer 120 here only because the anchor happens to sit on
        // the join.
        #expect(
            model.storedStripBoundaryFrame(segmentID: id, edge: .start, drawnFrame: 60) == 120
        )
        // The end edge is anchored on its own drawn position too.
        #expect(
            model.storedStripBoundaryFrame(segmentID: id, edge: .end, drawnFrame: 95) == 155
        )
    }

    /// The case that makes the translation *anchored* rather than a bare point
    /// inverse, and the reason the two are not interchangeable: an edge sitting
    /// exactly where the hidden clip starts. A point inverse has to pick a side
    /// there, and for an end edge it picks the footage after the hole — so a press
    /// that moved nothing would stretch the row across the delete. Anchoring takes
    /// the same choice twice and it cancels.
    @Test func anEdgeOnAJoinIsNotStretchedAcrossTheHole() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "ends where the hole starts")
        ]
        let id = model.subtitles[0].id

        #expect(model.stripEdgeAnchors(segmentID: id, edge: .end)?.stored == 60)
        #expect(model.stripEdgeAnchors(segmentID: id, edge: .end)?.drawn == 60)
        // The bare inverse answers 120 — the far side of the hole. This assertion
        // is the negative control for the anchoring: delete the anchor and the
        // line below starts returning 120.
        #expect(model.nleTimelineDisplay.timelineFrame(forDisplayFrame: 60) == 120)
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .end, drawnFrame: 60) == 60)
        // A real movement lands where the drawing puts it. Dragging the edge
        // right of the join crosses the hidden clip: drawn 65 is footage 125,
        // because drawn 60 is footage 120. The earlier expectation of 65 wrote
        // the edge inside the hidden clip, where it draws at the join again and
        // the drag appeared to do nothing. Dragging left stays on kept footage.
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .end, drawnFrame: 65) == 125)
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .end, drawnFrame: 55) == 55)
    }

    /// A row whose stored edge lies inside the hidden clip is drawn with that
    /// edge on the join. Anchoring on it must not shift the edge by the hole's
    /// width on a drag, and a press that moved nothing writes nothing.
    @Test func anEdgeInsideTheHoleFollowsTheDrawingNotTheHiddenFootage() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 3.0, end: 5.0, text: "starts inside the hidden clip")
        ]
        let id = model.subtitles[0].id

        #expect(model.stripEdgeAnchors(segmentID: id, edge: .start)?.stored == 90)
        #expect(model.stripEdgeAnchors(segmentID: id, edge: .start)?.drawn == 60)
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .start, drawnFrame: 60) == 90)
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .start, drawnFrame: 70) == 130)
        #expect(model.storedStripBoundaryFrame(segmentID: id, edge: .start, drawnFrame: 50) == 50)
    }

    /// A block move uses the same translation on the block's leading edge.
    @Test func aBlockMoveIsTranslatedBackToStoredTime() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 4.0, end: 5.0, text: "after the hole")
        ]
        let id = model.subtitles[0].id

        #expect(model.storedStripStartFrame(segmentID: id, drawnStartFrame: 75) == 135)
        #expect(model.storedStripStartFrame(segmentID: id, drawnStartFrame: 60) == 120)
        // An unknown row drops the gesture rather than guessing zero.
        #expect(model.storedStripStartFrame(segmentID: UUID(), drawnStartFrame: 75) == nil)
    }

    /// The silence blocks the strip draws are synthetic rows that the document
    /// does not hold. They are resolved through their neighbours, which keep
    /// their ids, so a silence action still edits the silence it was tapped on.
    @Test func aSilenceBlockResolvesToItsStoredRow() throws {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.8, text: "one"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "two")
        ]

        let drawnGaps = model.timelineSubtitlesOnDrawnTimeline.filter(\.isGap)
        let middleGap = try #require(drawnGaps.first { $0.start > 0.7 && $0.end < 2.5 })
        // The drawn silence is short: the hole collapsed out of it.
        #expect(abs(middleGap.start - 0.8) < 0.0001)
        #expect(abs(middleGap.end - 2.0) < 0.0001)

        let stored = try #require(model.storedStripRow(middleGap))
        #expect(stored.isGap)
        // The document's silence still spans the hidden clip, because the silence
        // is stored time like everything else the engine reads.
        #expect(abs(stored.start - 0.8) < 0.0001)
        #expect(abs(stored.end - 4.0) < 0.0001)
    }

    /// A delete and a dissolve both shorten the composition, and they stack.
    ///
    /// This lives here rather than with the other composition-length tests because
    /// it needs a tombstone model. Three clips with the middle one hidden draw as
    /// two, so the dissolve that matters is the one between the *survivors*: a
    /// transition whose pair no longer exists on the drawn timeline is rejected by
    /// the planner, and the composition keeps the drawn length instead of growing
    /// back to the stored one.
    @Test func aDeleteAndADissolveBothShortenTheComposition() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])
        #expect(model.nleTimelineDrawnTotalFrames == 120, "180 stored frames, 60 hidden")
        #expect(model.nlePlaybackMinimumTimelineFrames() == 120)

        // A dissolve between the hidden clip and its neighbour cannot be played,
        // so it takes nothing off the length.
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: "a",
                rightClipID: "b",
                durationFrames: 6
            )
        ]
        #expect(model.nlePlaybackMinimumTimelineFrames() == 120)

        // The dissolve the person can actually see is between the two survivors.
        model.nleClipTransitions = [
            NLEClipTransition(
                leftClipID: "a",
                rightClipID: "c",
                durationFrames: 6
            )
        ]
        #expect(model.nlePlaybackMinimumTimelineFrames() == 114, "120 drawn frames, 6 of overlap")
    }

    /// A row under a hidden tail clip must not stretch the strip past the footage.
    ///
    /// The strip is as long as the picture. A row inside a hidden clip is not drawn
    /// at all — `projectedSubtitles` drops it — so using the *stored* extent to
    /// size the strip left trailing empty space after the last visible frame. The
    /// two numbers have to part company here, which is why `storedTimelineTotalFrames`
    /// exists: the time-edit popup edits stored rows and must still be able to
    /// reach this one.
    @Test func aSubtitleInsideAHiddenTailClipDoesNotStretchTheStrip() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 120, order: 0),
            drawnStripClip("b", 120, 180, order: 1, deleted: true)
        ])
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 130, fps: 30),
                end: FrameClockSync.time(for: 170, fps: 30),
                text: "under the hidden clip"
            )
        ]

        #expect(model.nleTimelineDrawnTotalFrames == 120)
        #expect(
            model.timelineTotalFrames == 120,
            "the strip stops with the picture, not with a row nobody can see"
        )
        #expect(
            model.storedTimelineTotalFrames == 180,
            "the popup still reaches the stored row and the stored clip"
        )
    }

    /// A row that hangs past the end of an untouched project still lengthens the
    /// strip: nothing was deleted, so the drawn extent *is* the stored one and the
    /// two numbers agree, exactly as before this existed.
    @Test func aRowPastTheEndStillLengthensTheStrip() {
        let model = drawnStripModel(clips: [drawnStripClip("a", 0, 60, order: 0)])
        model.subtitles = [
            SubtitleSegment(
                index: 1,
                start: FrameClockSync.time(for: 40, fps: 30),
                end: FrameClockSync.time(for: 90, fps: 30),
                text: "hangs past the end"
            )
        ]

        #expect(model.timelineTotalFrames == 90)
        #expect(model.storedTimelineTotalFrames == 90)
    }

    /// Nothing deleted → the stored playhead is the drawn one, so the two
    /// boundary-alignment gestures behave exactly as they did before.
    @Test func theStoredPlayheadIsTheDrawnOneWhenNothingIsDeleted() {
        let model = drawnStripModel(clips: [drawnStripClip("a", 0, 120, order: 0)])
        model.videoState.currentFrame = 90
        #expect(model.storedPlayheadFrame == 90)
    }

    /// On a compressed timeline the stored playhead adds back the footage the
    /// playhead is already past, which is the whole point: the gestures search
    /// stored rows and write stored frames.
    @Test func theStoredPlayheadAddsBackTheFootageItIsPast() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 180, order: 2)
        ])

        // 10 frames into the survivor that starts at stored 120
        model.videoState.currentFrame = 70
        #expect(model.storedPlayheadFrame == 130)

        // before the hole the two timelines are the same timeline
        model.videoState.currentFrame = 30
        #expect(model.storedPlayheadFrame == 30)
    }

    @Test func editorPanelSubtitlesHideDeletedClipRowsAndRestoreWithClips() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0, deleted: true),
            drawnStripClip("b", 60, 120, order: 1, deleted: true),
            drawnStripClip("c", 120, 360, order: 2)
        ])
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: ""),
            SubtitleSegment(index: 2, start: 2.0, end: 4.0, text: ""),
            SubtitleSegment(index: 3, start: 6.0, end: 7.0, text: "안녕하세요")
        ]

        let drawnPanel = model.editorPanelSubtitles
        #expect(drawnPanel.count >= 2)
        #expect(drawnPanel[0].isGap)
        #expect(abs(drawnPanel[0].start - 0.0) < 0.0001)
        #expect(abs(drawnPanel[0].end - 2.0) < 0.0001)
        #expect(drawnPanel[1].text == "안녕하세요")
        #expect(abs(drawnPanel[1].start - 2.0) < 0.0001)
        #expect(abs(drawnPanel[1].end - 3.0) < 0.0001)
        #expect(drawnPanel.filter { !$0.isGap }.map(\.text) == ["안녕하세요"])

        model.nleTimelineClips = [
            drawnStripClip("a", 0, 60, order: 0),
            drawnStripClip("b", 60, 120, order: 1),
            drawnStripClip("c", 120, 360, order: 2)
        ]

        let restoredPanel = model.editorPanelSubtitles
        let restoredSpoken = restoredPanel.first { $0.text == "안녕하세요" }
        // The restored empty cues retain both source IDs and intervals.
        // Only the row with actual text counts as a caption.
        #expect(Array(restoredPanel.prefix(2)) == Array(model.subtitles.prefix(2)))
        #expect(restoredPanel.prefix(2).map(\.isGap) == [true, true])
        #expect(restoredPanel.filter { !$0.isGap }.map(\.text) == ["안녕하세요"])
        #expect(abs((restoredSpoken?.start ?? -1) - 6.0) < 0.0001)
        #expect(abs((restoredSpoken?.end ?? -1) - 7.0) < 0.0001)
    }

    @Test func selectSubtitleAndSyncPlaybackUsesDrawnFramesOnCompressedTimeline() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0, deleted: true),
            drawnStripClip("b", 60, 180, order: 1)
        ])
        let spoken = SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "visible")
        model.subtitles = [spoken]

        model.selectSubtitleAndSyncPlayback(spoken.id)

        #expect(model.videoState.currentFrame == 30)
        #expect(model.selectedNLEClipID == "b")
    }

    @Test func storedTimingEditFramesTranslatesDrawnPopupEditsBackToStored() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0, deleted: true),
            drawnStripClip("b", 60, 180, order: 1)
        ])
        let spoken = SubtitleSegment(index: 1, start: 3.0, end: 4.0, text: "visible")
        model.subtitles = [spoken]

        let noop = model.storedTimingEditFrames(
            for: spoken.id,
            drawnStartFrame: 30,
            drawnEndFrame: 60
        )
        #expect(noop?.startFrame == 90)
        #expect(noop?.endFrame == 120)

        let shifted = model.storedTimingEditFrames(
            for: spoken.id,
            drawnStartFrame: 40,
            drawnEndFrame: 65
        )
        #expect(shifted?.startFrame == 100)
        #expect(shifted?.endFrame == 125)

        model.updateSubtitleTimingFrames(
            for: spoken.id,
            startFrame: shifted?.startFrame ?? -1,
            endFrame: shifted?.endFrame ?? -1
        )

        let updatedRow = model.editorPanelSubtitles.first { $0.id == spoken.id }
        let fps = model.canvasVideoState.normalizedFPS
        #expect(updatedRow.map { FrameClockSync.frame(for: $0.start, fps: fps, mode: .nearest) } == 40)
        #expect(updatedRow.map { FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest) } == 65)
    }

    @Test func focusTimelineNavigationFindsDrawnSubtitleAtDrawnFrame() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 60, order: 0, deleted: true),
            drawnStripClip("b", 60, 180, order: 1)
        ])
        let hidden = SubtitleSegment(index: 1, start: 0.5, end: 1.5, text: "hidden")
        let visible = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "visible")
        model.subtitles = [hidden, visible]

        model.focusTimelineNavigation(atFrame: 35)
        #expect(model.selectedSubtitleID == visible.id)
        #expect(model.videoState.currentFrame == 35)

        model.selectedSubtitleID = nil
        model.focusTimelineNavigationWithSelectionOnly(atFrame: 35)
        #expect(model.selectedSubtitleID == visible.id)
    }

    @Test func scrubReleaseAtCompressedTimelineTrailingSilenceSelectsTrailingGapNotEarlierSubtitle() {
        let model = drawnStripModel(clips: [
            drawnStripClip("a", 0, 180, order: 0, deleted: true),
            drawnStripClip("b", 180, 360, order: 1)
        ])
        let trailingGap = SubtitleSegment(index: 6, start: 11.0, end: 12.0, text: "", isGap: true)
        let subtitles: [SubtitleSegment] = [
            SubtitleSegment(index: 1, start: 0.5, end: 2.0, text: "hidden-1"),
            SubtitleSegment(index: 2, start: 2.5, end: 5.5, text: "hidden-2"),
            SubtitleSegment(index: 3, start: 6.0, end: 7.0, text: "kept-1"),
            SubtitleSegment(index: 4, start: 7.5, end: 9.0, text: "kept-2"),
            SubtitleSegment(index: 5, start: 9.5, end: 11.0, text: "kept-3"),
            trailingGap
        ]
        model.subtitles = subtitles
        #expect(model.nleTimelineDisplay.isCompressed)
        #expect(model.timelineSubtitlesOnDrawnTimeline.last?.id == trailingGap.id)

        model.scrubTimelineNavigation(toFrame: 175, finished: true, bypassesVADSnapping: true)
        #expect(model.selectedSubtitleID == trailingGap.id)
        #expect(model.activeSubtitleID == trailingGap.id)
        #expect(model.activeSubtitleText == "")

        model.videoState = TimelinePlayerSync.synchronizedTimelineState(
            from: model.videoState,
            targetFrame: 150
        )
        model.selectedSubtitleID = subtitles[3].id
        model.syncEditorSelectionAfterBoundaryJump()
        #expect(model.selectedSubtitleID == nil)
        #expect(model.activeSubtitleID == trailingGap.id)
        #expect(model.activeSubtitleText == "")

        // Also cover the unified empty-text trailing subtitle representation.
        let trailingEmpty = SubtitleSegment(index: 6, start: 11.0, end: 12.0, text: "")
        model.subtitles = Array(subtitles.dropLast()) + [trailingEmpty]
        #expect(model.timelineSubtitlesOnDrawnTimeline.last?.id == trailingEmpty.id)
        model.scrubTimelineNavigation(toFrame: 175, finished: true, bypassesVADSnapping: true)
        #expect(model.selectedSubtitleID == trailingEmpty.id)
        #expect(model.activeSubtitleID == trailingEmpty.id)
        #expect(model.activeSubtitleText == "")
    }
}

@MainActor
private func drawnStripModel(clips: [AISSProjectMappedClip]) -> ContentViewModel {
    let model = ContentViewModel()
    model.nleTimelineClips = clips
    model.refreshNLETimelinePresentation(
        focusFrame: 0,
        sourceName: "drawn-strip",
        resolution: CGSize(width: 1_920, height: 1_080),
        details: .empty,
        sourceTimecode: nil
    )
    return model
}

private func drawnStripClip(
    _ id: String,
    _ start: Int,
    _ end: Int,
    order: Int,
    deleted: Bool = false
) -> AISSProjectMappedClip {
    let frameCount = max(1, end - start)
    return AISSProjectMappedClip(
        id: id,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
        displayName: "\(id).mov",
        timelineStartFrame: start,
        timelineEndFrame: end,
        timelineStart: FrameClockSync.time(for: start, fps: 30),
        timelineEnd: FrameClockSync.time(for: end, fps: 30),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: 30),
        sourceStartFrame: 0,
        sourceEndFrame: frameCount,
        sourceMediaFrameCount: frameCount,
        fps: 30,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)",
        isDeleted: deleted
    )
}
