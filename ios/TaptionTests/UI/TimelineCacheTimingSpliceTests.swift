import Foundation
import Testing
@testable import Taption

/// D1 equivalence harness: a timing splice must be indistinguishable from a
/// fresh full rebuild on the post-edit document — full `Equatable` equality of
/// the entire `TimelineCache`, not just spot lookups. Precondition violations
/// must return nil (fall back to the full rebuild) rather than guess.
@MainActor
struct TimelineCacheTimingSpliceTests {
    private let fps = 30.0
    private let totalFrames = 18_000 // 10 minutes @ 30fps

    private func makeSubtitles() -> [SubtitleSegment] {
        [
            SubtitleSegment(index: 1, start: 2.0, end: 4.0, text: "A"),
            SubtitleSegment(index: 2, start: 6.0, end: 8.0, text: "B"),
            SubtitleSegment(index: 3, start: 8.0, end: 11.0, text: "C"),
            SubtitleSegment(index: 4, start: 15.0, end: 18.0, text: "D"),
            SubtitleSegment(index: 5, start: 25.0, end: 28.0, text: "E")
        ]
    }

    private func signature(fingerprint: Int) -> ContentViewModel.TimelineCacheSignature {
        ContentViewModel.TimelineCacheSignature(
            sourceFingerprint: fingerprint,
            fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()),
            totalFrames: max(1, totalFrames)
        )
    }

    private func build(_ subtitles: [SubtitleSegment], fingerprint: Int) -> ContentViewModel.TimelineCache {
        ContentViewModel.buildTimelineCache(
            sourceSubtitles: subtitles,
            signature: signature(fingerprint: fingerprint),
            normalizedFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            quantizationCorrectionFPS: fps
        )
    }

    private func spliceEqualsFreshRebuild(
        editedIndex: Int,
        newStart: TimeInterval,
        newEnd: TimeInterval,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let segmentID = subtitles[editedIndex].id
        let startFrame = FrameClockSync.frame(for: newStart, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: newEnd, fps: fps, mode: .nearest)
        subtitles[editedIndex] = subtitles[editedIndex].updatingTiming(
            startFrame: startFrame,
            endFrame: endFrame,
            fps: fps
        )

        let spliced = cache.replacingTiming(
            segmentID: segmentID,
            rawSubtitles: subtitles,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        let fresh = build(subtitles, fingerprint: 2)
        #expect(spliced != nil, sourceLocation: sourceLocation)
        #expect(spliced == fresh, sourceLocation: sourceLocation)
    }

    @Test func middleSegmentRetimeMatchesFreshRebuild() {
        // Shrink and grow within the surrounding gaps (topology preserved).
        spliceEqualsFreshRebuild(editedIndex: 3, newStart: 14.0, newEnd: 19.0)
        spliceEqualsFreshRebuild(editedIndex: 3, newStart: 15.5, newEnd: 17.0)
    }

    @Test func firstSegmentRetimeIncludesLeadingGap() {
        // The first real segment's leading gap resizes with the new start.
        spliceEqualsFreshRebuild(editedIndex: 0, newStart: 1.0, newEnd: 4.5)
        spliceEqualsFreshRebuild(editedIndex: 0, newStart: 3.0, newEnd: 5.0)
    }

    @Test func lastSegmentRetimeRebuildsTrailingGap() {
        spliceEqualsFreshRebuild(editedIndex: 4, newStart: 24.0, newEnd: 29.0)
    }

    @Test func adjacentPairRetimeReappliesQuantizationCorrection() {
        // B and C touch (end == start). Retiming C's start into a 1-frame
        // quantization overlap against B must re-trim exactly like a rebuild.
        spliceEqualsFreshRebuild(editedIndex: 2, newStart: 7.99, newEnd: 11.0)
    }

    @Test func gapAppearanceChangeFallsBackToFullRebuild() {
        // B currently touches C (no gap row between them). Retiming B to end
        // well before C introduces a NEW gap row — topology changes, so the
        // splice must decline and let the caller rebuild.
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let segmentID = subtitles[1].id
        subtitles[1] = subtitles[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: 6.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 7.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let spliced = cache.replacingTiming(
            segmentID: segmentID,
            rawSubtitles: subtitles,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        #expect(spliced == nil)
        // And the full rebuild remains the correct fallback result.
        let fresh = build(subtitles, fingerprint: 2)
        #expect(fresh.timelineSubtitles.count == cache.timelineSubtitles.count + 1)
    }

    @Test func orderViolatingRetimeFallsBackToFullRebuild() {
        // Moving D to start before C violates the displayed order.
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let segmentID = subtitles[3].id
        subtitles[3] = subtitles[3].updatingTiming(
            startFrame: FrameClockSync.frame(for: 7.5, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 9.0, fps: fps, mode: .nearest),
            fps: fps
        )
        #expect(
            cache.replacingTiming(
                segmentID: segmentID,
                rawSubtitles: subtitles,
                normalizedFPS: fps,
                quantizationCorrectionFPS: fps,
                rawCanvasTotalFrames: totalFrames,
                sourceFingerprint: 2
            ) == nil
        )
    }

    @Test func overlapCreatingRetimeMatchesFreshRebuildWhenTopologyHolds() {
        // Retiming D to overlap E keeps row COUNT only if no gap row separated
        // them... here a gap exists, so overlap removes it -> fallback. Use a
        // shrink of C into B instead: C starts where B ends; pulling C's start
        // earlier creates a real overlap while both rows stay adjacent (no gap
        // row between them), so the splice must reproduce the overlap set.
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let segmentID = subtitles[2].id
        subtitles[2] = subtitles[2].updatingTiming(
            startFrame: FrameClockSync.frame(for: 7.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 11.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let spliced = cache.replacingTiming(
            segmentID: segmentID,
            rawSubtitles: subtitles,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        let fresh = build(subtitles, fingerprint: 2)
        #expect(spliced == fresh)
        if let spliced {
            #expect(spliced.overlappingSubtitleIDs.contains(segmentID))
        }
    }

    @Test func pairedAdjacentSpanRetimeMatchesFreshRebuild() {
        // v2 span: a paired-boundary drag moves B.end and C.start together.
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        subtitles[1] = subtitles[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: 6.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 8.5, fps: fps, mode: .nearest),
            fps: fps
        )
        subtitles[2] = subtitles[2].updatingTiming(
            startFrame: FrameClockSync.frame(for: 8.5, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 11.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let spliced = cache.replacingTimings(
            changedSpan: 1...2,
            rawSubtitles: subtitles,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        let fresh = build(subtitles, fingerprint: 2)
        #expect(spliced != nil)
        #expect(spliced == fresh)
    }

    @Test func wholeSegmentMoveWithinGapsMatchesFreshRebuild() {
        // v2: a whole-segment move shifts start and end by the same delta while
        // staying between its neighbors (gap rows resize on both sides).
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        subtitles[3] = subtitles[3].updatingTiming(
            startFrame: FrameClockSync.frame(for: 13.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 16.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let spliced = cache.replacingTimings(
            changedSpan: 3...3,
            rawSubtitles: subtitles,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        let fresh = build(subtitles, fingerprint: 2)
        #expect(spliced != nil)
        #expect(spliced == fresh)
    }

    @Test func fingerprintReinstallMatchesFreshRebuildOfIdenticalContent() {
        // v2: an unchanged commit (drag cancel) only advances the revision; the
        // reinstalled cache must equal a fresh rebuild under the new revision.
        let subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let reinstalled = cache.updatingSourceFingerprint(7)
        let fresh = build(subtitles, fingerprint: 7)
        #expect(reinstalled == fresh)
    }

    @Test func totalFramesChangingRetimeFallsBackToFullRebuild() {
        // Extending the last segment beyond the video envelope changes
        // timelineTotalFrames -> trailing topology may move; must decline.
        var subtitles = makeSubtitles()
        let cache = build(subtitles, fingerprint: 1)
        let segmentID = subtitles[4].id
        let beyond = TimeInterval(totalFrames) / fps + 5.0
        subtitles[4] = subtitles[4].updatingTiming(
            startFrame: FrameClockSync.frame(for: 25.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: beyond, fps: fps, mode: .nearest),
            fps: fps
        )
        #expect(
            cache.replacingTiming(
                segmentID: segmentID,
                rawSubtitles: subtitles,
                normalizedFPS: fps,
                quantizationCorrectionFPS: fps,
                rawCanvasTotalFrames: totalFrames,
                sourceFingerprint: 2
            ) == nil
        )
    }
}
