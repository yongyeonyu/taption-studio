import Foundation
import Testing
@testable import Taption

struct NLEClipBoundarySubtitleSyncTests {
    @Test func trailingTrimAdjustsOnlyTouchingSubtitle() throws {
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

        #expect(result.outcome == .adjusted(touching.id))
        #expect(frameRange(result.subtitles[0]) == 20...80)
        #expect(result.subtitles[1] == unrelated)
    }

    @Test func leadingExtensionAdjustsOnlyTouchingSubtitle() {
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

        #expect(result.outcome == .adjusted(touching.id))
        #expect(result.subtitles[0] == unrelated)
        #expect(frameRange(result.subtitles[1]) == 20...90)
    }

    @Test func trailingExtensionGrowsOnlyTouchingSubtitle() {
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

        #expect(result.outcome == .adjusted(touching.id))
        #expect(frameRange(result.subtitles[0]) == 40...130)
        #expect(result.subtitles[1] == unrelated)
    }

    @Test func leadingShortenShrinksOnlyTouchingSubtitle() {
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

        #expect(result.outcome == .adjusted(touching.id))
        #expect(result.subtitles[0] == unrelated)
        #expect(frameRange(result.subtitles[1]) == 70...100)
    }

    @Test func shorteningPastSubtitleDeletesOnlyTouchingSubtitle() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 30)
        let unrelated = subtitle(index: 1, start: 5, end: 20, text: "unchanged")
        let touching = subtitle(index: 2, start: 70, end: 100, text: "delete")

        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [unrelated, touching],
            fps: 30
        )

        #expect(result.outcome == .deleted(touching.id))
        #expect(result.subtitles == [unrelated])
    }

    @Test func nonTouchingSubtitlesRemainIdentical() {
        let beforeClip = clip(start: 0, end: 100)
        let afterClip = clip(start: 0, end: 80)
        let subtitle = subtitle(index: 1, start: 20, end: 60, text: "inside")
        let result = NLEClipBoundarySubtitleSync.applying(
            previousClip: beforeClip,
            updatedClip: afterClip,
            edge: .trailing,
            subtitles: [subtitle],
            fps: 30
        )
        #expect(result == .init(subtitles: [subtitle], outcome: .unchanged))
    }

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
