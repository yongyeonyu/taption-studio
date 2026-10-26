import Foundation
import Testing
import TaptionCoreEngine

/// FEAT-027 step 2: the index is the engine's read surface, so it must answer
/// "there is no footage here" inside a tombstone's hole while keeping the hole
/// in the timeline's length. Nothing produces tombstones yet, which is why these
/// fixtures are built by hand: the point is to pin the reading *before* a writer
/// starts relying on it.
@Suite("NLETimelineIndex honours deleted clips")
struct NLETimelineIndexDeletedClipTests {
    private static func clip(
        _ id: String,
        _ start: Int,
        _ end: Int,
        deleted: Bool = false,
        isVideo: Bool = true
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video-1",
            trackType: isVideo ? "video" : "audio",
            trackOrder: 0,
            order: start,
            timelineStartFrame: start,
            timelineEndFrame: end,
            sourceStartFrame: start,
            sourceEndFrame: end,
            sourceMediaFrameCount: 900,
            sourceFPS: 30,
            sourceInstanceID: "instance-1",
            isVideo: isVideo,
            isDeleted: deleted
        )
    }

    @Test func aHoleHasNoFootageButTheTimelineKeepsItsFrames() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120, deleted: true),
            Self.clip("c", 120, 180)
        ])
        #expect(index.videoClip(at: 30)?.id == "a")
        #expect(index.videoClip(at: 90) == nil)
        #expect(index.videoClip(at: 120)?.id == "c")
        // 180, not 120: the hole is part of the timeline.
        #expect(index.totalFrames == 180)
        #expect(index.videoClipCount == 3)
        #expect(index.visibleVideoClipCount == 2)
    }

    /// Restoring a deleted clip needs the value, so ID lookup must still find it
    /// even though no frame returns it.
    @Test func theTombstoneIsStillReachableByID() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120, deleted: true)
        ])
        #expect(index.clip(id: "b")?.isDeleted == true)
        #expect(index.clip(id: "b")?.timelineStartFrame == 60)
        #expect(index.clipCount == 2)
        #expect(index.videoClip(at: 90) == nil)
    }

    /// Deleting the last clip must not shorten the timeline — that is the whole
    /// difference between a hole and a removal.
    @Test func aTrailingTombstoneStillSetsTheEnd() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120, deleted: true)
        ])
        #expect(index.totalFrames == 120)
        #expect(index.visibleVideoClipCount == 1)
        #expect(index.videoClip(at: 119) == nil)
    }

    @Test func aLeadingTombstoneStartsTheTimelineWithoutFootage() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60, deleted: true),
            Self.clip("b", 60, 120)
        ])
        #expect(index.videoClip(at: 0) == nil)
        #expect(index.videoClip(at: 59) == nil)
        #expect(index.videoClip(at: 60)?.id == "b")
        #expect(index.totalFrames == 120)
    }

    /// The hole's first frame equals the previous clip's exclusive end. The
    /// legacy boundary rule answers that frame with the clip ending there, which
    /// is right for contiguous clips and wrong across a hole: it would report
    /// footage for the deleted clip's own first frame.
    @Test func theFirstFrameOfAHoleDoesNotReportThePreviousClip() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120, deleted: true),
            Self.clip("c", 120, 180)
        ])
        #expect(index.videoClipID(at: 60) == nil)
        // The frame before it still belongs to `a`.
        #expect(index.videoClipID(at: 59) == "a")
    }

    /// The veto must not over-fire: with no hole, a boundary frame keeps its
    /// pre-existing answer.
    @Test func aContiguousBoundaryStillReportsTheClipThatEndsThere() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120)
        ])
        #expect(index.videoClipID(at: 60) == "b")
        // End of the timeline, no clip after it: the legacy fallback still answers.
        #expect(index.videoClipID(at: 120) == "b")
        #expect(index.totalFrames == 120)
        #expect(index.visibleVideoClipCount == 2)
    }

    /// Adjacent tombstones merge into one hole; the veto has to cover all of it,
    /// not just the first range.
    @Test func adjacentTombstonesFormOneHole() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("b", 60, 120, deleted: true),
            Self.clip("c", 120, 180, deleted: true),
            Self.clip("d", 180, 240)
        ])
        #expect(index.videoClipID(at: 60) == nil)
        #expect(index.videoClip(at: 150) == nil)
        #expect(index.videoClip(at: 179) == nil)
        #expect(index.videoClip(at: 180)?.id == "d")
        #expect(index.totalFrames == 240)
        #expect(index.visibleVideoClipCount == 2)
    }

    /// A non-video item is not a tombstone and must not be indexed as a hole.
    @Test func nonVideoItemsAreNotHoles() {
        let index = NLETimelineIndex(clips: [
            Self.clip("a", 0, 60),
            Self.clip("audio", 60, 120, deleted: true, isVideo: false),
            Self.clip("c", 120, 180)
        ])
        #expect(index.videoClip(at: 90) == nil)
        #expect(index.videoClipCount == 2)
        #expect(index.clipCount == 3)
        #expect(index.totalFrames == 180)
    }
}
