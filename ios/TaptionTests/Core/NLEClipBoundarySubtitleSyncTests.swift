import Foundation
import Testing
@testable import Taption

struct NLEClipBoundarySubtitleSyncTests {
    // MARK: - Lengthen leaves every subtitle untouched (owner I2: 늘림=자막 불변)

    @Test func trailingLengthenLeavesTouchingSubtitleUnchanged() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 130)
        let touching = subtitle(index: 1, start: 40, end: 100, text: "touching")
        let unrelated = subtitle(index: 2, start: 150, end: 180, text: "unchanged")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [touching, unrelated],
            fps: 30
        )

        #expect(!result.didChange)
        #expect(result.trimmedIDs.isEmpty)
        #expect(result.deletedIDs.isEmpty)
        #expect(result.subtitles == [touching, unrelated])
    }

    @Test func leadingLengthenLeavesTouchingSubtitleUnchanged() {
        let beforeClip = clip(start: 40, end: 140)
        let afterClip = clip(start: 20, end: 140)
        let unrelated = subtitle(index: 1, start: 0, end: 10, text: "unchanged")
        let touching = subtitle(index: 2, start: 40, end: 90, text: "touching")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .leading,
            subtitles: [unrelated, touching],
            fps: 30
        )

        #expect(!result.didChange)
        #expect(result.subtitles == [unrelated, touching])
    }

    // MARK: - Shorten trims crossing subtitles to the new boundary

    @Test func trailingShortenTrimsTouchingSubtitleToNewEdge() throws {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 80)
        let touching = subtitle(index: 1, start: 20, end: 100, text: "touching")
        let unrelated = subtitle(index: 2, start: 120, end: 160, text: "unchanged")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [touching, unrelated],
            fps: 30
        )

        #expect(result.trimmedIDs == [touching.id])
        #expect(result.deletedIDs.isEmpty)
        #expect(frameRange(result.subtitles[0]) == 20...80)
        #expect(result.subtitles[1] == unrelated)
    }

    @Test func leadingShortenTrimsTouchingSubtitleToNewEdge() {
        let beforeClip = clip(start: 40, end: 140)
        let afterClip = clip(start: 70, end: 140)
        let unrelated = subtitle(index: 1, start: 0, end: 20, text: "unchanged")
        let touching = subtitle(index: 2, start: 40, end: 100, text: "touching")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .leading,
            subtitles: [unrelated, touching],
            fps: 30
        )

        #expect(result.trimmedIDs == [touching.id])
        #expect(result.subtitles[0] == unrelated)
        #expect(frameRange(result.subtitles[1]) == 70...100)
    }

    // MARK: - Shorten deletes captions that fall entirely outside the clip

    @Test func trailingShortenDeletesSubtitleFullyPastNewEdge() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 30)
        let unrelated = subtitle(index: 1, start: 5, end: 20, text: "unchanged")
        let removed = subtitle(index: 2, start: 70, end: 100, text: "delete")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [unrelated, removed],
            fps: 30
        )

        #expect(result.deletedIDs == [removed.id])
        #expect(result.trimmedIDs.isEmpty)
        #expect(result.subtitles.map(\.id) == [unrelated.id])
    }

    // MARK: - Shorten fans out across EVERY crossing subtitle (owner I2 plural)

    @Test func trailingShortenTrimsAndDeletesAllCrossingSubtitles() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 50)
        let survivor = subtitle(index: 1, start: 10, end: 40, text: "survivor")
        let straddler = subtitle(index: 2, start: 45, end: 70, text: "straddler")
        let outside = subtitle(index: 3, start: 60, end: 90, text: "outside")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [survivor, straddler, outside],
            fps: 30
        )

        #expect(result.trimmedIDs == [straddler.id])
        #expect(result.deletedIDs == [outside.id])
        // Survivor keeps its timing; the straddler is clamped to the new edge;
        // the fully-outside caption is dropped and rows are renumbered.
        #expect(result.subtitles.map(\.id) == [survivor.id, straddler.id])
        #expect(frameRange(result.subtitles[0]) == 10...40)
        #expect(frameRange(result.subtitles[1]) == 45...50)
        #expect(result.subtitles.map(\.index) == [1, 2])
    }

    @Test func subtitlesFullyInsideSurvivingSpanRemainIdentical() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 80)
        let inside = subtitle(index: 1, start: 20, end: 60, text: "inside")
        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [inside],
            fps: 30
        )
        #expect(!result.didChange)
        #expect(result.subtitles == [inside])
    }

    @Test func subtitleEndingExactlyOnNewEdgeIsNotTrimmed() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 80)
        let onEdge = subtitle(index: 1, start: 40, end: 80, text: "on-edge")
        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [onEdge],
            fps: 30
        )
        #expect(!result.didChange)
        #expect(result.subtitles == [onEdge])
    }

    // MARK: - Helpers

    private func frameRange(_ subtitle: SubtitleSegment) -> ClosedRange<Int> {
        FrameClockSync.segmentFrameRange(for: subtitle, fps: 30)
    }

    private func subtitle(index: Int, start: Int, end: Int, text: String) -> SubtitleSegment {
        SubtitleSegment(
            index: index,
            start: FrameClockSync.time(for: start, fps: 30),
            end: FrameClockSync.time(for: end, fps: 30),
            text: text
        )
    }

    private func clip(start: Int, end: Int) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "clip",
            order: 0,
            kind: .video,
            sourceURL: nil,
            displayName: "clip.mov",
            timelineStartFrame: start,
            timelineEndFrame: end,
            timelineStart: FrameClockSync.time(for: start, fps: 30),
            timelineEnd: FrameClockSync.time(for: end, fps: 30),
            sourceFrameCount: max(1, end - start),
            sourceDuration: FrameClockSync.time(for: max(1, end - start), fps: 30),
            sourceStartFrame: start,
            sourceEndFrame: end,
            sourceMediaFrameCount: 1_000,
            fps: 30,
            sourceSize: nil
        )
    }
}
