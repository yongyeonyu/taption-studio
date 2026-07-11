import Foundation
import Testing
@testable import Taption

/// item#3 — recomputing subtitle timeline positions after a clip trim/ripple so
/// each subtitle stays anchored to the source content it covers. Exercises the
/// pure `NLESubtitleTrimSync` bridge end-to-end over the live models.
struct NLESubtitleTrimSyncTests {
    private let fps = 30.0
    private func t(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: 30) }

    // Fixture clips default to ONE shared media file (`displayName`/media frame
    // count); placement across clips requires shared source identity AND, since
    // KPD-154 #5, shared per-instance lineage (`instance`). `instance: nil` uses
    // the deterministic same-file fallback, so same-`displayName` fixtures still
    // share exactly as before the lineage change.
    private func clip(
        _ id: String,
        tl: Int,
        src: Int,
        frames: Int,
        displayName: String = "shared-source",
        instance: String? = nil
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id, order: 0, kind: .video, sourceURL: nil, displayName: displayName,
            timelineStartFrame: tl, timelineEndFrame: tl + frames,
            timelineStart: Double(tl) / fps, timelineEnd: Double(tl + frames) / fps,
            sourceFrameCount: frames, sourceDuration: Double(frames) / fps,
            sourceStartFrame: src, sourceEndFrame: src + frames,
            sourceStart: Double(src) / fps, sourceEnd: Double(src + frames) / fps,
            sourceMediaFrameCount: 200,
            fps: fps, sourceSize: nil,
            sourceInstanceID: instance
        )
    }

    @Test func rippleShiftMovesSubtitleWithItsSource() {
        // Clip A [0,100)/src[0,100), clip B [100,200)/src[100,200); subtitle at
        // sequence [110,120) lives in clip B (source [110,120)). Trimming clip A
        // to 70 frames ripples B left to [70,170); the subtitle must follow its
        // source to sequence [80,90).
        let previous = [clip("A", tl: 0, src: 0, frames: 100), clip("B", tl: 100, src: 100, frames: 100)]
        let updated = [clip("A", tl: 0, src: 0, frames: 70), clip("B", tl: 70, src: 100, frames: 100)]
        let subtitles = [SubtitleSegment(index: 1, start: t(110), end: t(120), text: "cap")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(abs(result[0].start - t(80)) < 0.001)
        #expect(abs(result[0].end - t(90)) < 0.001)
        #expect(result[0].text == "cap")
        #expect(result[0].id == subtitles[0].id) // one-clip case preserves id
    }

    @Test func subtitleTrimmedOutOfEveryClipIsDropped() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100)]
        let updated = [clip("A", tl: 0, src: 0, frames: 50)] // source shortened to [0,50)
        let subtitles = [SubtitleSegment(index: 1, start: t(80), end: t(90), text: "gone")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.isEmpty)
    }

    @Test func subtitleSpanningACutSplitsIntoTwo() {
        // One clip split at source 50 into two contiguous same-source clips; a
        // subtitle over source [40,60) becomes one segment per clip.
        let previous = [clip("A", tl: 0, src: 0, frames: 100)]
        let updated = [clip("A1", tl: 0, src: 0, frames: 50), clip("A2", tl: 50, src: 50, frames: 50)]
        let subtitles = [SubtitleSegment(index: 1, start: t(40), end: t(60), text: "split")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 2)
        #expect(abs(result[0].start - t(40)) < 0.001)
        #expect(abs(result[0].end - t(50)) < 0.001)
        #expect(abs(result[1].start - t(50)) < 0.001)
        #expect(abs(result[1].end - t(60)) < 0.001)
        #expect(result[0].id != result[1].id) // split → distinct ids
        #expect(result[0].index == 1 && result[1].index == 2) // renumbered
    }

    @Test func clipReorderCarriesSubtitlesWithTheirClips() {
        // Swapping A and B (a clip move) must carry each subtitle to its clip's
        // new timeline position via the same source-frame anchoring as a trim.
        let previous = [clip("A", tl: 0, src: 0, frames: 60), clip("B", tl: 60, src: 100, frames: 60)]
        let updated = [clip("B", tl: 0, src: 100, frames: 60), clip("A", tl: 60, src: 0, frames: 60)]
        let subtitles = [
            SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in A"),
            SubtitleSegment(index: 2, start: t(70), end: t(80), text: "in B")
        ]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.map(\.text) == ["in B", "in A"])
        #expect(result.map(\.index) == [1, 2])
        #expect(abs(result[0].start - t(10)) < 0.001)
        #expect(abs(result[0].end - t(20)) < 0.001)
        #expect(abs(result[1].start - t(70)) < 0.001)
        #expect(abs(result[1].end - t(80)) < 0.001)
        #expect(result[0].id == subtitles[1].id) // ids preserved across the move
        #expect(result[1].id == subtitles[0].id)
    }

    @Test func subtitleNotOwnedByAnyClipPassesThroughUnchanged() {
        // Subtitle sits past clip A's timeline end (a gap) → untouched by A's trim.
        let previous = [clip("A", tl: 0, src: 0, frames: 50)]
        let updated = [clip("A", tl: 0, src: 0, frames: 60)]
        let subtitles = [SubtitleSegment(index: 1, start: t(80), end: t(90), text: "gap")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(abs(result[0].start - t(80)) < 0.001)
        #expect(abs(result[0].end - t(90)) < 0.001)
        #expect(result[0].id == subtitles[0].id)
    }

    // KPD-154 #5 (a): the SAME file added twice as two independent clips must NOT
    // cross-place. Both clips share every source-identity field (same file from
    // source frame 0), so pre-lineage they'd collide; distinct minted lineages
    // now keep them independent. Clip A (instance-1, src[0,100)) owns a subtitle;
    // trimming A must not duplicate it onto B (instance-2, same source range).
    @Test func sameFileAddedTwiceDoesNotCrossPlaceOnTrim() {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 100, instance: "instance-1"),
            clip("B", tl: 100, src: 0, frames: 100, instance: "instance-2")
        ]
        let updated = [
            clip("A", tl: 0, src: 0, frames: 60, instance: "instance-1"), // A trimmed
            clip("B", tl: 60, src: 0, frames: 100, instance: "instance-2") // B rippled left
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in A only")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        // Exactly one segment, staying inside trimmed A; nothing duplicated onto
        // B's timeline window (which begins at frame 60 after the ripple).
        #expect(result.count == 1)
        #expect(result[0].text == "in A only")
        #expect(abs(result[0].start - t(10)) < 0.001)
        #expect(abs(result[0].end - t(20)) < 0.001)
        #expect(result.allSatisfy { $0.start < t(60) })
    }

    // KPD-154 #5 (b): split-derived siblings still share (KPD-117 split contract).
    // One instance split at the cut produces two pieces carrying the SAME minted
    // lineage (not merely the same-file fallback), so a subtitle spanning the cut
    // still splits one segment per piece even though their ids differ.
    @Test func splitDerivedSiblingsShareViaPropagatedLineage() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100, instance: "minted-1")]
        let updated = [
            clip("A", tl: 0, src: 0, frames: 50, instance: "minted-1"),
            clip("A_cut_50", tl: 50, src: 50, frames: 50, instance: "minted-1")
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(40), end: t(60), text: "split")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 2)
        #expect(abs(result[0].start - t(40)) < 0.001)
        #expect(abs(result[0].end - t(50)) < 0.001)
        #expect(abs(result[1].start - t(50)) < 0.001)
        #expect(abs(result[1].end - t(60)) < 0.001)
        #expect(result[0].id != result[1].id)
    }

    // KPD-154 #5 (e) / KPD-117 regression: two DIFFERENT files whose source frame
    // numbers collide (both start at 0) must never cross-place. Here the guard is
    // the source-identity mismatch (distinct `displayName`), independent of
    // lineage — the original KPD-117 fix must stay intact.
    @Test func differentFilesNeverCrossPlace() {
        let previous = [
            clip("X", tl: 0, src: 0, frames: 100, displayName: "fileX", instance: "x"),
            clip("Y", tl: 100, src: 0, frames: 100, displayName: "fileY", instance: "y")
        ]
        let updated = [
            clip("X", tl: 0, src: 0, frames: 60, displayName: "fileX", instance: "x"),
            clip("Y", tl: 60, src: 0, frames: 100, displayName: "fileY", instance: "y")
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in X only")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(result[0].text == "in X only")
        #expect(result.allSatisfy { $0.start < t(60) })
    }
}
