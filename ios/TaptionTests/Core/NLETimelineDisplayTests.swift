import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// FEAT-027, the drawn timeline. The project keeps a deleted clip at its frames;
/// the editor must not draw those frames as empty width, or a delete looks like a
/// gap. These tests pin the two things a renderer will rely on: how many frames
/// are drawn, and where a full-timeline frame lands.
struct NLETimelineDisplayTests {
    @Test func aTimelineWithNoDeletesIsDrawnAsItself() {
        let display = NLETimelineDisplay(clips: [mapped("a", 0, 60), mapped("b", 60, 180)], fps: 30)
        #expect(display.isCompressed == false)
        #expect(display.timelineFrameCount == 180)
        #expect(display.displayFrameCount == 180)
        for frame in [0, 1, 59, 60, 179, 180] {
            #expect(display.displayFrame(forTimelineFrame: frame) == frame)
            #expect(display.timelineFrame(forDisplayFrame: frame) == frame)
        }
    }

    /// The core claim: the hole takes no drawn width and everything after it
    /// slides left by exactly the hole's width.
    @Test func aDeletedClipTakesNoDrawnWidth() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)],
            fps: 30
        )
        #expect(display.isCompressed)
        #expect(display.timelineFrameCount == 180)
        #expect(display.displayFrameCount == 120)
        #expect(display.deletedFrameRanges == [60..<120])
        // Before the hole nothing moves.
        #expect(display.displayFrame(forTimelineFrame: 0) == 0)
        #expect(display.displayFrame(forTimelineFrame: 59) == 59)
        // The hole's first frame is where the next footage starts, and every
        // frame inside it answers the same position.
        #expect(display.displayFrame(forTimelineFrame: 60) == 60)
        #expect(display.displayFrame(forTimelineFrame: 90) == 60)
        #expect(display.displayFrame(forTimelineFrame: 119) == 60)
        // After the hole everything is shifted by its width.
        #expect(display.displayFrame(forTimelineFrame: 120) == 60)
        #expect(display.displayFrame(forTimelineFrame: 150) == 90)
        #expect(display.displayFrame(forTimelineFrame: 180) == 120)
    }

    /// A drawn frame must map back to the frame it came from, or a tap on the
    /// strip would seek somewhere else.
    @Test func keptFramesRoundTripThroughTheDrawnTimeline() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)],
            fps: 30
        )
        for frame in 0..<60 {
            #expect(display.timelineFrame(forDisplayFrame: display.displayFrame(forTimelineFrame: frame)) == frame)
        }
        for frame in 120...180 {
            #expect(display.timelineFrame(forDisplayFrame: display.displayFrame(forTimelineFrame: frame)) == frame)
        }
    }

    /// Two hidden clips that touch are one stretch. Compressing them as two ranges
    /// would subtract the shared edge twice.
    @Test func adjacentDeletedClipsAreOneStretch() {
        let display = NLETimelineDisplay(
            clips: [
                mapped("a", 0, 60, deleted: true),
                mapped("b", 60, 120, deleted: true),
                mapped("c", 120, 180)
            ],
            fps: 30
        )
        #expect(display.deletedFrameRanges == [0..<120])
        #expect(display.displayFrameCount == 60)
        #expect(display.displayFrame(forTimelineFrame: 120) == 0)
        #expect(display.displayFrame(forTimelineFrame: 180) == 60)
    }

    /// A gap between two visible clips is not a delete. It keeps its width, or
    /// every project that already has a gap would silently change shape.
    @Test func aGapBetweenVisibleClipsKeepsItsWidth() {
        let display = NLETimelineDisplay(
            clips: [
                mapped("a", 0, 60),
                mapped("b", 60, 90, deleted: true),
                // 90..120 is a real gap, not a delete.
                mapped("c", 120, 180)
            ],
            fps: 30
        )
        #expect(display.deletedFrameRanges == [60..<90])
        // 180 total minus the 30 deleted frames; the 30-frame gap stays.
        #expect(display.displayFrameCount == 150)
        #expect(display.displayFrame(forTimelineFrame: 120) == 90)
        #expect(display.displayFrame(forTimelineFrame: 180) == 150)
    }

    /// `FinalierTimelineMapping` spells "nothing is removed" as `kept: []`, so an
    /// all-deleted project cannot be expressed through it. It must not fall
    /// through to the identity mapping and draw the whole timeline.
    @Test func aProjectOfNothingButDeletesDrawsNothing() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60, deleted: true), mapped("b", 60, 120, deleted: true)],
            fps: 30
        )
        #expect(display.isCompressed)
        #expect(display.timelineFrameCount == 120)
        #expect(display.displayFrameCount == 0)
        #expect(display.displayFrame(forTimelineFrame: 0) == 0)
        #expect(display.displayFrame(forTimelineFrame: 120) == 0)
    }

    @Test func anEmptyTimelineDrawsNothing() {
        let display = NLETimelineDisplay(clips: [], fps: 30)
        #expect(display.isCompressed == false)
        #expect(display.timelineFrameCount == 0)
        #expect(display.displayFrameCount == 0)
    }

    @Test func aTrailingDeleteShortensTheDrawnTimeline() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true)],
            fps: 30
        )
        #expect(display.displayFrameCount == 60)
        #expect(display.displayFrame(forTimelineFrame: 60) == 60)
        #expect(display.displayFrame(forTimelineFrame: 120) == 60)
    }

    @Test func deletedRangeLookupCoversEveryFrameOfTheHoleAndNothingElse() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)],
            fps: 30
        )
        #expect(display.isInsideDeletedRange(59) == false)
        #expect(display.isInsideDeletedRange(60) == true)
        #expect(display.isInsideDeletedRange(119) == true)
        #expect(display.isInsideDeletedRange(120) == false)
    }

    // MARK: - Projection onto the drawn timeline

    @Test func projectingATimelineWithNoDeletesChangesNothing() {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 180)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        #expect(display.projectedClips(clips) == clips)
    }

    /// The projection is what lets the editor keep its "no holes" assumption: the
    /// hidden clip is gone and the clip after it sits flush against the one
    /// before, so every existing linear frame calculation stays correct.
    @Test func projectingDropsTheHiddenClipAndClosesTheTimeline() throws {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let projected = display.projectedClips(clips)

        #expect(projected.map(\.id) == ["a", "c"])
        #expect(projected.map(\.timelineStartFrame) == [0, 60])
        #expect(projected.map(\.timelineEndFrame) == [60, 120])
        #expect(projected.map(\.order) == [0, 1])
        #expect(projected.allSatisfy { $0.isDeleted == false })
        // The drawn timeline is contiguous: each clip starts where the last ended.
        #expect(zip(projected, projected.dropFirst()).allSatisfy {
            $0.timelineEndFrame == $1.timelineStartFrame
        })
    }

    /// A projected clip must keep its identity and its source range, or the
    /// renderer would draw the wrong footage at the right place.
    @Test func projectingPreservesIdentityAndSourceRange() throws {
        let hidden = mapped("b", 60, 120, deleted: true)
        let clips = [mapped("a", 0, 60), hidden, mapped("c", 120, 180)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let survivor = try #require(display.projectedClips(clips).first { $0.id == "c" })
        let original = try #require(clips.first { $0.id == "c" })
        #expect(survivor.sourceURL == original.sourceURL)
        #expect(survivor.sourceInstanceID == original.sourceInstanceID)
        #expect(survivor.sourceStartFrame == original.sourceStartFrame)
        #expect(survivor.sourceEndFrame == original.sourceEndFrame)
        #expect(survivor.sourceFrameCount == original.sourceFrameCount)
        #expect(survivor.displayName == original.displayName)
        // Its drawn times moved with its frames.
        #expect(survivor.timelineStart == FrameClockSync.time(for: 60, fps: 30))
        #expect(survivor.timelineEnd == FrameClockSync.time(for: 120, fps: 30))
    }

    @Test func projectingAProjectOfNothingButDeletesDrawsNothing() {
        let clips = [mapped("a", 0, 60, deleted: true), mapped("b", 60, 120, deleted: true)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        #expect(display.projectedClips(clips).isEmpty)
    }

    /// A gap between two visible clips is not a delete, so it survives the
    /// projection and the clips keep the spacing they had.
    @Test func projectingKeepsAGapBetweenVisibleClips() {
        let clips = [mapped("a", 0, 60), mapped("b", 60, 90, deleted: true), mapped("c", 120, 180)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let projected = display.projectedClips(clips)
        #expect(projected.map(\.timelineStartFrame) == [0, 90])
        #expect(projected.map(\.timelineEndFrame) == [60, 150])
    }

    @Test func displayTimeCollapsesTheHoleAndShiftsWhatFollows() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)],
            fps: 30
        )
        #expect(display.displayTime(0) == 0)
        #expect(display.displayTime(1) == 1)
        #expect(display.displayTime(2) == 2)
        // Inside the hole: the next footage starts here.
        #expect(display.displayTime(3) == 2)
        #expect(display.displayTime(4) == 2)
        // After it, shifted by the hole's width.
        #expect(display.displayTime(5) == 3)
        #expect(display.displayTime(6) == 4)
    }

    @Test func displayTimeIsIdentityWithoutDeletes() {
        let display = NLETimelineDisplay(clips: [mapped("a", 0, 180)], fps: 30)
        #expect(display.displayTime(3.5) == 3.5)
    }

    // MARK: - Projecting subtitles and speech ranges

    /// Clips 0..60 and 120..180 with 60..120 deleted: at 30fps the hole is
    /// 2s..4s and the drawn timeline is 0s..4s.
    private func holedDisplay() -> NLETimelineDisplay {
        NLETimelineDisplay(
            clips: [mapped("a", 0, 60), mapped("b", 60, 120, deleted: true), mapped("c", 120, 180)],
            fps: 30
        )
    }

    private func subtitle(_ index: Int, _ start: TimeInterval, _ end: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: "line \(index)")
    }

    @Test func projectingSubtitlesChangesNothingWithoutDeletes() {
        let segments = [subtitle(1, 0.5, 1.5), subtitle(2, 2.5, 3.5)]
        let display = NLETimelineDisplay(clips: [mapped("a", 0, 180)], fps: 30)
        #expect(display.projectedSubtitles(segments) == segments)
    }

    /// A subtitle that was inside the deleted footage has no drawn length, so it
    /// is gone rather than piled up at the seam.
    @Test func aSubtitleInsideTheHoleIsDropped() {
        let display = holedDisplay()
        let projected = display.projectedSubtitles([
            subtitle(1, 0.5, 1.5),
            subtitle(2, 2.5, 3.5),
            subtitle(3, 4.5, 5.5)
        ])
        #expect(projected.count == 2)
        #expect(projected.map(\.text) == ["line 1", "line 3"])
    }

    /// One that crosses the edge of a delete is shortened, not moved: both of its
    /// endpoints go through the same mapping.
    @Test func aSubtitleCrossingTheEdgeIsShortened() throws {
        let display = holedDisplay()
        let projected = display.projectedSubtitles([subtitle(1, 1.5, 2.5)])
        let only = try #require(projected.first)
        #expect(only.start == 1.5)
        #expect(only.end == 2)
    }

    @Test func aSubtitleAfterTheHoleMovesLeftWithItsClip() throws {
        let display = holedDisplay()
        let projected = display.projectedSubtitles([subtitle(1, 4.5, 5.5)])
        let only = try #require(projected.first)
        #expect(only.start == 2.5)
        #expect(only.end == 3.5)
    }

    /// The stored indices belong to the stored timeline. What a reader sees must
    /// not have holes in its numbering.
    @Test func projectedSubtitlesAreRenumberedFromOne() {
        let display = holedDisplay()
        let projected = display.projectedSubtitles([
            subtitle(1, 0.5, 1.5),
            subtitle(2, 2.5, 3.5),
            subtitle(3, 4.5, 5.5)
        ])
        #expect(projected.map(\.index) == [1, 2])
    }

    @Test func aProjectOfNothingButDeletesHasNoSubtitles() {
        let display = NLETimelineDisplay(
            clips: [mapped("a", 0, 120, deleted: true)],
            fps: 30
        )
        #expect(display.projectedSubtitles([subtitle(1, 0.5, 1.5)]).isEmpty)
    }

    @Test func projectingSpeechRangesChangesNothingWithoutDeletes() {
        let ranges = [WaveformSpeechRange(start: 0.5, end: 1.5)]
        let display = NLETimelineDisplay(clips: [mapped("a", 0, 180)], fps: 30)
        #expect(display.projectedSpeechRanges(ranges) == ranges)
    }

    @Test func aSpeechRangeInsideTheHoleIsDropped() {
        let display = holedDisplay()
        let projected = display.projectedSpeechRanges([
            WaveformSpeechRange(start: 0.5, end: 1.5),
            WaveformSpeechRange(start: 2.5, end: 3.5)
        ])
        #expect(projected == [WaveformSpeechRange(start: 0.5, end: 1.5)])
    }

    /// Speech on both sides of a delete ends up adjacent once the delete is
    /// closed up. Two touching ranges would draw a seam through audio that has
    /// none, so they are merged.
    @Test func speechRangesPulledTogetherByADeleteAreMerged() {
        let display = holedDisplay()
        let projected = display.projectedSpeechRanges([
            WaveformSpeechRange(start: 1.0, end: 2.0),
            WaveformSpeechRange(start: 4.0, end: 5.0)
        ])
        #expect(projected == [WaveformSpeechRange(start: 1.0, end: 3.0)])
    }

    @Test func speechAfterTheHoleMovesLeft() {
        let display = holedDisplay()
        let projected = display.projectedSpeechRanges([WaveformSpeechRange(start: 4.5, end: 5.5)])
        #expect(projected == [WaveformSpeechRange(start: 2.5, end: 3.5)])
    }
}

private func mapped(
    _ id: String,
    _ start: Int,
    _ end: Int,
    deleted: Bool = false
) -> AISSProjectMappedClip {
    let frameCount = max(1, end - start)
    return AISSProjectMappedClip(
        id: id,
        order: 0,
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
