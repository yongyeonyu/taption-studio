import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// FEAT-027: edits on a timeline that has a hidden clip.
///
/// The strip, the playhead and the cut-candidate store are drawn; the clips, the
/// subtitles and the speech ranges are stored. Every fixture here is
/// `a[0,60) · b hidden[60,120) · c[120,180)` unless it says otherwise, so the
/// two timelines differ by 60 frames after the join at drawn frame 60.
@MainActor
extension ContentViewModelTests {
    // MARK: - A rebuilt clip stays hidden

    @Test func rebuildingAClipKeepsItHidden() throws {
        let hidden = hiddenDomainClip("b", 60, 120, order: 1, deleted: true)

        let relinked = ContentViewModel.replacingClipSourceURL(
            hidden,
            with: URL(fileURLWithPath: "/tmp/relinked.mov")
        )
        #expect(relinked.isDeleted)

        let translated = TaptionTimelineFillerPlanner.translating(
            clips: [hidden],
            by: 30,
            timelineFPS: 30
        )
        #expect(translated.map(\.isDeleted) == [true])
        #expect(translated.map(\.timelineStartFrame) == [90])

        let plan = try #require(NLEClipReorderPreviewLayoutPlan(
            clips: [
                hiddenDomainClip("a", 0, 60, order: 0),
                hidden,
                hiddenDomainClip("c", 120, 180, order: 2)
            ],
            timelineFPS: 30
        ))
        let reordered = try #require(plan.reorderedClips(orderedClipIDs: ["b", "a", "c"]))
        let moved = try #require(reordered.first { $0.id == "b" })
        #expect(moved.timelineStartFrame == 0)
        #expect(moved.isDeleted)
        #expect(reordered.filter { $0.id != "b" }.allSatisfy { !$0.isDeleted })
    }

    // MARK: - Split and join

    @Test func aDrawnSplitFrameIsAnchoredOnItsClip() {
        let model = hiddenDomainModel()
        #expect(model.storedNLEClipFrame(forDrawnFrame: 90, inClip: "c") == 150)
        #expect(model.storedNLEClipFrame(forDrawnFrame: 30, inClip: "a") == 30)

        let plain = hiddenDomainModel(clips: [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("c", 60, 120, order: 1)
        ])
        #expect(plain.storedNLEClipFrame(forDrawnFrame: 90, inClip: "c") == 90)
    }

    @Test func splittingBehindAHiddenClipCutsTheStoredFrameAndFocusesTheDrawnOne() {
        let model = hiddenDomainModel()
        let storedFrame = model.storedNLEClipFrame(forDrawnFrame: 90, inClip: "c")

        #expect(model.splitNLEClip(
            "c",
            atFrame: storedFrame,
            defersExpensiveMediaRefresh: true
        ))

        #expect(model.nleTimelineClips.count == 4)
        let hidden = model.nleTimelineClips.first { $0.id == "b" }
        #expect(hidden?.isDeleted == true)
        #expect(hidden?.timelineStartFrame == 60)
        #expect(hidden?.timelineEndFrame == 120)
        #expect(model.nleTimelineClips.contains { $0.timelineStartFrame == 150 })
        #expect(model.nleTimelineDrawnClips.map(\.timelineStartFrame) == [0, 60, 90])
        #expect(model.videoState.currentFrame == 90)
        #expect(model.timelineCutBoundaryCandidates.exactFrames.contains(90))
        #expect(!model.timelineCutBoundaryCandidates.exactFrames.contains(150))
    }

    @Test func healingADrawnSeamBehindAHiddenClipJoinsTheStoredClips() {
        let model = hiddenDomainModel()
        #expect(model.splitNLEClip("c", atFrame: 150, defersExpensiveMediaRefresh: true))
        #expect(model.nleTimelineClips.count == 4)

        // The seam is drawn at 90 and stored at 150.
        #expect(model.joinNLEClipBoundaryNearFrame(90, toleranceFrames: 0, source: "test"))

        #expect(model.nleTimelineClips.count == 3)
        #expect(model.nleTimelineClips.filter(\.isDeleted).map(\.id) == ["b"])
        #expect(model.nleTimelineDrawnClips.map(\.timelineEndFrame) == [60, 120])
        #expect(!model.timelineCutBoundaryCandidates.exactFrames.contains(90))
    }

    @Test func theSeamAcrossAHiddenClipIsNotHealed() {
        let model = hiddenDomainModel()
        #expect(!model.joinNLEClipBoundaryNearFrame(60, toleranceFrames: 2, source: "test"))
        #expect(model.nleTimelineClips.map(\.id) == ["a", "b", "c"])
        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, true, false])
    }

    // MARK: - Focus, snapping and undo stay in their own domain

    @Test func anEditFocusesTheDrawnFrameOfAStoredClipSpan() {
        let model = hiddenDomainModel()
        model.videoState.currentFrame = 70
        // c is stored at [120,180) and drawn at [60,120); the playhead is in it.
        #expect(model.drawnNLEFocusFrame(withinStoredStart: 120, storedEnd: 180) == 70)
        model.videoState.currentFrame = 10
        #expect(model.drawnNLEFocusFrame(withinStoredStart: 120, storedEnd: 180) == 60)
        model.videoState.currentFrame = 119
        #expect(model.drawnNLEFocusFrame(withinStoredStart: 0, storedEnd: 60) == 59)
    }

    @Test func drawnCutCandidatesAreComparedInStoredFrames() {
        let model = hiddenDomainModel()
        let drawn = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 30, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 90, kind: .exact)
            ],
            totalFrames: 120
        )
        #expect(model.storedCutBoundaryCandidates(fromDrawn: drawn).exactFrames == [30, 150])
    }

    @Test func undoRebuildsCutCandidatesOnTheDrawnTimeline() {
        let model = hiddenDomainModel()
        model.restoreNLETimelineEditSnapshot(
            model.currentNLETimelineEditSnapshot(),
            reason: "test",
            restoresPlayback: false
        )
        // One drawn seam, at 60. The stored edges 60 and 120 are the same join.
        #expect(model.timelineCutBoundaryCandidates.exactFrames == [60])
    }

    // MARK: - Move

    @Test func aMoveIsMappedBackAroundTheHoleOrRefused() throws {
        let stored = [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
            hiddenDomainClip("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)
        let swapped = [
            hiddenDomainClip("c", 0, 60, order: 0),
            hiddenDomainClip("a", 60, 120, order: 1)
        ]
        let restored = try #require(ContentViewModel.nleStoredClipsAfterDrawnMove(
            movedDrawnClips: swapped,
            storedClips: stored,
            display: display,
            fps: 30
        ))
        #expect(restored.map(\.id) == ["c", "b", "a"])
        #expect(restored.map(\.isDeleted) == [false, true, false])
        #expect(restored.map(\.timelineStartFrame) == [0, 60, 120])
        #expect(restored.map(\.timelineEndFrame) == [60, 120, 180])

        // Unequal lengths: the longer clip would straddle the hole.
        let uneven = [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
            hiddenDomainClip("c", 120, 220, order: 2)
        ]
        #expect(ContentViewModel.nleStoredClipsAfterDrawnMove(
            movedDrawnClips: [
                hiddenDomainClip("c", 0, 100, order: 0),
                hiddenDomainClip("a", 100, 160, order: 1)
            ],
            storedClips: uneven,
            display: NLETimelineDisplay(clips: uneven, fps: 30),
            fps: 30
        ) == nil)
    }

    @Test func movingAClipWithAHiddenClipPresentKeepsTheHiddenClip() {
        let model = hiddenDomainModel(clips: [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
            hiddenDomainClip("c", 120, 180, order: 2),
            hiddenDomainClip("d", 180, 240, order: 3)
        ])

        // The strip shows a, c, d; index 1 is where c is drawn.
        #expect(model.moveNLEClip("d", toSameTrackIndex: 1))

        #expect(model.nleTimelineClips.map(\.id) == ["a", "b", "d", "c"])
        #expect(model.nleTimelineClips.map(\.isDeleted) == [false, true, false, false])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 120, 180])
        #expect(model.nleTimelineDrawnClips.map(\.id) == ["a", "d", "c"])
        #expect(model.videoState.currentFrame == 60)
    }

    @Test func aMoveRefusedByAHiddenClipReportsWhy() {
        let clips = [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
            hiddenDomainClip("c", 120, 220, order: 2)
        ]
        let model = hiddenDomainModel(clips: clips)
        model.statusMessage = ""

        // c is longer than a, so moving it first would straddle the hole.
        #expect(!model.moveNLEClip("c", toSameTrackIndex: 0))

        #expect(model.statusMessage == AppUIStrings.clipMoveBlockedByHiddenClipMessage)
        #expect(model.nleTimelineClips.map(\.id) == ["a", "b", "c"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 120])
    }

    // MARK: - Silence cut

    @Test func drawnSilenceIsSplitAroundAHiddenClip() {
        let stored = [
            hiddenDomainClip("a", 0, 60, order: 0),
            hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
            hiddenDomainClip("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: stored, fps: 30)

        let ranges = ContentViewModel.storedSilenceRanges(
            fromDrawn: [10..<20, 50..<70, 100..<120],
            display: display
        )
        #expect(ranges == [10..<20, 50..<60, 120..<130, 160..<180])
        #expect(ranges.allSatisfy { !$0.overlaps(60..<120) })

        let plain = NLETimelineDisplay(
            clips: [hiddenDomainClip("a", 0, 120, order: 0)],
            fps: 30
        )
        #expect(ContentViewModel.storedSilenceRanges(fromDrawn: [50..<70], display: plain) == [50..<70])
    }
}

@MainActor
private func hiddenDomainModel(
    clips: [AISSProjectMappedClip] = [
        hiddenDomainClip("a", 0, 60, order: 0),
        hiddenDomainClip("b", 60, 120, order: 1, deleted: true),
        hiddenDomainClip("c", 120, 180, order: 2)
    ]
) -> ContentViewModel {
    let model = ContentViewModel()
    model.nleTimelinePrimaryFPS = 30
    model.nleTimelineClips = clips
    model.refreshNLETimelinePresentation(
        focusFrame: 0,
        sourceName: "hidden-domain",
        resolution: CGSize(width: 1_920, height: 1_080),
        details: .empty,
        sourceTimecode: nil
    )
    return model
}

private func hiddenDomainClip(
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
