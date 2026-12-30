import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// FEAT-027, the drawn timeline. The project keeps a deleted clip at its frames;
/// the editor must not draw those frames as empty width, or a delete looks like a
/// gap. These tests pin the two things a renderer will rely on: how many frames
/// are drawn, and where a full-timeline frame lands.
struct NLETimelineDisplayTests {
    @Test func mixedRateTrimPreservesOriginalEndpointAfterCodingAndRestore() throws {
        let fps = 29.97
        let clip = AISSProjectMappedClip(
            id: "B", order: 0, kind: .video, sourceURL: nil, displayName: "sample",
            timelineStartFrame: 90, timelineEndFrame: 270, timelineStart: FrameClockSync.time(for: 90, fps: fps),
            timelineEnd: FrameClockSync.time(for: 270, fps: fps), sourceFrameCount: 361,
            sourceDuration: FrameClockSync.time(for: 361, fps: 60), sourceStartFrame: 180, sourceEndFrame: 541,
            sourceMediaFrameCount: 721, fps: 60, sourceSize: .zero, sourceInstanceID: "video")
        for edge in [NLEMulticlipTimelinePlanner.ClipAdjustmentEdge.leading, .trailing] {
            let short = try NLESingleVideoTrackEditor.apply(
                .trim(clipID: "B", edge: edge, direction: .shorten, frameDelta: 60, minimumFrameCount: 1),
                to: [clip], timelineFPS: fps, retainingTrimmedFootage: true).get().clips
            let data = try JSONEncoder().encode(short)
            let read = try JSONDecoder().decode([AISSProjectMappedClip].self, from: data)
            let restored = try NLESingleVideoTrackEditor.apply(
                .trim(clipID: "B", edge: edge, direction: .lengthen, frameDelta: 60, minimumFrameCount: 1),
                to: read, timelineFPS: fps, retainingTrimmedFootage: true).get().clips
            #expect(restored == [clip])
        }
    }

    @Test func onlyRetainedTrimsKeepWidthAndOrdinaryDeletesKeepTheirRestoreMarker() {
        let id = "trimmed-abcdef12-1234-1234-1234-123456789012"
        let clips = [
            mapped("A", 0, 60), mapped("hidden", 60, 90, deleted: true),
            mapped("B", 90, 210), mapped(id, 210, 270, deleted: true), mapped("C", 270, 360)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let clock = display.trimClock(in: clips)
        #expect(display.displayFrameCount == 270)
        #expect(display.timelineFrame(forDisplayFrame: 180) == 270)
        #expect(clock.spans.map(\.visual) == [180..<240])
        #expect(clock.visual(180) == 240)
        #expect(display.hiddenMarkers(in: clips).flatMap(\.clipIDs) == ["hidden"])
    }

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

    /// The identity case has to be exact, not merely close. The editor is about
    /// to derive the timeline's length from this number, so if a seconds round
    /// trip landed one frame off at a non-integer frame rate, every project at
    /// 29.97fps would change shape the day the editor starts using it.
    @Test(arguments: [23.976, 24.0, 25.0, 29.97, 30.0, 59.94, 60.0])
    func aTimelineWithNoDeletesHasExactlyTheStoredLength(fps: Double) {
        let clips = [mapped("a", 0, 60, fps: fps), mapped("b", 60, 137, fps: fps)]
        let display = NLETimelineDisplay(clips: clips, fps: fps)
        #expect(display.isCompressed == false)
        #expect(display.timelineFrameCount == 137)
        #expect(display.displayFrameCount == 137)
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

    // MARK: - Rebuilding the stored timeline from the drawn one

    /// The claim the whole projection design rests on: if the editor works on
    /// the drawn clips and hands them back with the tombstones, it gets exactly
    /// the timeline it started with. If this ever stops being true, saving after
    /// a delete silently moves footage.
    @Test func theProjectionRoundTripsThroughTheTombstones() {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        #expect(stored == clips)
    }

    /// The clip that finishes exactly where the delete begins sits on the join,
    /// and the kit's inverse deliberately puts a position on a join on the
    /// footage *after* it. Mapping the end would therefore stretch this clip
    /// across the entire hole — the drawn end is 60 and the answer would be 120.
    /// The stored end is the stored start plus the drawn length instead, and this
    /// test is what holds that decision in place.
    @Test func aClipEndingWhereADeleteBeginsDoesNotStretchAcrossTheHole() throws {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        let first = try #require(stored.first { $0.id == "a" })
        #expect(first.timelineStartFrame == 0)
        #expect(first.timelineEndFrame == 60)
        #expect(first.timelineEnd == FrameClockSync.time(for: 60, fps: 30))
    }

    /// The tombstone is a stored value: it did not move, so rebuilding must not
    /// move it, and it must not come back playable.
    @Test func aTombstoneComesBackAtItsOwnFrames() throws {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        let hidden = try #require(stored.first { $0.id == "b" })
        #expect(hidden.timelineStartFrame == 60)
        #expect(hidden.timelineEndFrame == 120)
        #expect(hidden.isDeleted)
        #expect(hidden.timelineStart == FrameClockSync.time(for: 60, fps: 30))
        #expect(hidden.timelineEnd == FrameClockSync.time(for: 120, fps: 30))
    }

    /// `order` is a stored field, so the rebuilt timeline must number itself the
    /// way the stored timeline does — hole included, no gap in the numbering.
    @Test func theRebuiltTimelineIsNumberedAcrossTheHole() {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        #expect(stored.map(\.id) == ["a", "b", "c"])
        #expect(stored.map(\.order) == [0, 1, 2])
    }

    /// Trimming on the drawn timeline is the case that would break a naive
    /// implementation: the clip's drawn end moves, and the stored end has to move
    /// with it while the hole stays exactly where it was.
    @Test func trimmingADrawnClipKeepsTheHoleWhereItIs() throws {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        // The user shortens the last clip to 30 drawn frames.
        var drawn = display.projectedClips(clips)
        let index = try #require(drawn.firstIndex { $0.id == "c" })
        drawn[index] = rebuilt(drawn[index], start: 60, end: 90)

        let stored = display.storedClips(fromDrawn: drawn, tombstones: clips.filter(\.isDeleted))
        let trimmed = try #require(stored.first { $0.id == "c" })
        #expect(trimmed.timelineStartFrame == 120)
        #expect(trimmed.timelineEndFrame == 150)
        let hidden = try #require(stored.first { $0.id == "b" })
        #expect(hidden.timelineStartFrame == 60)
        #expect(hidden.timelineEndFrame == 120)
    }

    @Test func rebuildingWithoutDeletesIsTheIdentity() {
        let clips = [mapped("a", 0, 60, order: 0), mapped("b", 60, 180, order: 1)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        #expect(display.storedClips(fromDrawn: clips, tombstones: []) == clips)
    }

    /// Every clip hidden: nothing is drawn, and the stored timeline is exactly
    /// the tombstones that were handed over.
    @Test func anAllDeletedProjectRoundTrips() {
        let clips = [
            mapped("a", 0, 60, order: 0, deleted: true),
            mapped("b", 60, 120, order: 1, deleted: true)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        #expect(stored == clips)
    }

    /// A trailing delete shortens the drawn timeline, so the rebuilt total is the
    /// drawn total plus the hole — not the drawn total.
    @Test func rebuildingATrailingDeleteRestoresTheTimelineLength() {
        let clips = [mapped("a", 0, 60, order: 0), mapped("b", 60, 120, order: 1, deleted: true)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let stored = display.storedClips(
            fromDrawn: display.projectedClips(clips),
            tombstones: clips.filter(\.isDeleted)
        )
        #expect(stored == clips)
        #expect(stored.map(\.timelineEndFrame).max() == 120)
    }

    // MARK: - Hidden markers

    /// The marker is the only address a hidden clip keeps. It has to land on the
    /// join the delete created, because that is where the user's finger will go
    /// looking for the clip that disappeared.
    @Test func aHiddenClipLeavesAMarkerAtTheJoinItCollapsedTo() {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let markers = display.hiddenMarkers(in: clips)
        #expect(markers == [NLETimelineHiddenMarker(displayFrame: 60, clipIDs: ["b"])])
        // The marker sits on the seam between the two clips that are now
        // adjacent, which is also exactly where `c` starts on the drawn timeline.
        let drawnC = display.projectedClips(clips).first { $0.id == "c" }
        #expect(drawnC?.timelineStartFrame == markers.first?.displayFrame)
    }

    @Test func aProjectWithNoDeletesHasNoMarkers() {
        let clips = [mapped("a", 0, 60, order: 0), mapped("b", 60, 120, order: 1)]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        #expect(display.hiddenMarkers(in: clips).isEmpty)
    }

    /// Two adjacent deletes are one hole, so they are one marker. Tapping it
    /// restores the first clip, which is what splits the run back apart.
    @Test func adjacentHiddenClipsShareOneMarkerInStoredOrder() {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2, deleted: true),
            mapped("d", 180, 240, order: 3)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let markers = display.hiddenMarkers(in: clips)
        #expect(markers.count == 1)
        #expect(markers.first?.clipCount == 2)
        #expect(markers.first?.clipIDs == ["b", "c"])
        #expect(markers.first?.displayFrame == 60)
    }

    /// Two deletes with footage between them are two holes and two markers. The
    /// second marker is already in drawn coordinates, so a consumer can use it
    /// without mapping anything itself.
    @Test func separatedHolesKeepSeparateMarkers() {
        let clips = [
            mapped("a", 0, 60, order: 0, deleted: true),
            mapped("b", 60, 120, order: 1),
            mapped("c", 120, 180, order: 2, deleted: true),
            mapped("d", 180, 240, order: 3)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let markers = display.hiddenMarkers(in: clips)
        #expect(markers.map(\.displayFrame) == [0, 60])
        #expect(markers.map(\.clipIDs) == [["a"], ["c"]])
        #expect(display.displayFrameCount == 120)
    }

    /// A trailing delete collapses to the end of the drawn timeline, which is an
    /// edge rather than a join. It still needs a marker or the last clip can
    /// never be brought back.
    @Test func aTrailingHiddenClipMarksTheEndOfTheDrawnTimeline() {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true)
        ]
        let display = NLETimelineDisplay(clips: clips, fps: 30)
        let markers = display.hiddenMarkers(in: clips)
        #expect(markers == [NLETimelineHiddenMarker(displayFrame: 60, clipIDs: ["b"])])
        #expect(markers.first?.displayFrame == display.displayFrameCount)
    }

    /// Restoring the first clip of a shared marker must leave the rest of the run
    /// hidden — one tap, one clip, one undo entry.
    @Test func restoringTheFirstClipOfAMarkerSplitsTheRun() throws {
        let clips = [
            mapped("a", 0, 60, order: 0),
            mapped("b", 60, 120, order: 1, deleted: true),
            mapped("c", 120, 180, order: 2, deleted: true),
            mapped("d", 180, 240, order: 3)
        ]
        let before = NLETimelineDisplay(clips: clips, fps: 30)
        let firstID = try #require(before.hiddenMarkers(in: clips).first?.clipIDs.first)
        #expect(firstID == "b")

        let restored = clips.map { clip -> AISSProjectMappedClip in
            guard clip.id == firstID else { return clip }
            return mapped(clip.id, clip.timelineStartFrame, clip.timelineEndFrame,
                          order: clip.order, deleted: false)
        }
        let after = NLETimelineDisplay(clips: restored, fps: 30)
        // `b` is back on screen and only `c` is still a hole.
        #expect(after.projectedClips(restored).map(\.id) == ["a", "b", "d"])
        #expect(after.hiddenMarkers(in: restored).map(\.clipIDs) == [["c"]])
        // Restoring footage lengthens the drawn timeline by exactly that
        // footage, because the hole it was part of has shrunk.
        #expect(after.displayFrameCount == before.displayFrameCount + 60)
    }
}

private func mapped(
    _ id: String,
    _ start: Int,
    _ end: Int,
    order: Int = 0,
    deleted: Bool = false,
    fps: Double = 30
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
        timelineStart: FrameClockSync.time(for: start, fps: fps),
        timelineEnd: FrameClockSync.time(for: end, fps: fps),
        sourceFrameCount: frameCount,
        sourceDuration: FrameClockSync.time(for: frameCount, fps: fps),
        sourceStartFrame: 0,
        sourceEndFrame: frameCount,
        sourceMediaFrameCount: frameCount,
        fps: fps,
        sourceSize: CGSize(width: 1_920, height: 1_080),
        sourceInstanceID: "instance_\(id)",
        isDeleted: deleted
    )
}

/// The same clip at new timeline frames, everything else carried — what a trim
/// does to a drawn clip before it is handed back for storage.
private func rebuilt(
    _ clip: AISSProjectMappedClip,
    start: Int,
    end: Int
) -> AISSProjectMappedClip {
    AISSProjectMappedClip(
        id: clip.id,
        timelineTrackID: clip.timelineTrackID,
        timelineTrackType: clip.timelineTrackType,
        timelineTrackOrder: clip.timelineTrackOrder,
        order: clip.order,
        kind: clip.kind,
        sourceURL: clip.sourceURL,
        displayName: clip.displayName,
        timelineStartFrame: start,
        timelineEndFrame: end,
        timelineStart: FrameClockSync.time(for: start, fps: 30),
        timelineEnd: FrameClockSync.time(for: end, fps: 30),
        sourceFrameCount: clip.sourceFrameCount,
        sourceDuration: clip.sourceDuration,
        sourceStartFrame: clip.sourceStartFrame,
        sourceEndFrame: clip.sourceEndFrame,
        sourceStart: clip.sourceStart,
        sourceEnd: clip.sourceEnd,
        sourceMediaFrameCount: clip.sourceMediaFrameCount,
        sourceMediaDuration: clip.sourceMediaDuration,
        fps: clip.fps,
        sourceSize: clip.sourceSize,
        sourceInstanceID: clip.sourceInstanceID,
        isDeleted: clip.isDeleted
    )
}
