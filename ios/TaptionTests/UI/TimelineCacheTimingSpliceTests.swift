import Foundation
import Testing
import UIKit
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

    @Test func profiledColdBuildReportsEveryStageWithoutChangingCache() {
        let subtitles = (0..<1_000).map { offset in
            let start = Double(offset) * 1.8
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1.2,
                text: "Caption \(offset + 1)"
            )
        }
        var recordedProfile: TimelineCacheBuildProfile?
        let profiled = ContentViewModel.buildTimelineCache(
            sourceSubtitles: subtitles,
            signature: signature(fingerprint: 100),
            normalizedFPS: fps,
            rawCanvasTotalFrames: 54_000,
            quantizationCorrectionFPS: fps,
            profileRecorder: { recordedProfile = $0 }
        )
        let unprofiled = ContentViewModel.buildTimelineCache(
            sourceSubtitles: subtitles,
            signature: signature(fingerprint: 100),
            normalizedFPS: fps,
            rawCanvasTotalFrames: 54_000,
            quantizationCorrectionFPS: fps
        )

        #expect(profiled == unprofiled)
        let samples = recordedProfile.map {
            [
                $0.totalMilliseconds,
                $0.sourceOrderCheckMilliseconds,
                $0.quantizationCorrectionMilliseconds,
                $0.displayedIndexMilliseconds,
                $0.timelineExtentMilliseconds,
                $0.timelineRowsMilliseconds,
                $0.overlapDetectionMilliseconds,
                $0.displayedFrameIndexMilliseconds,
                $0.timelineFrameIndexMilliseconds,
                $0.subtitleIndexSnapshotMilliseconds,
                $0.cacheAssemblyMilliseconds
            ]
        }
        #expect(samples?.count == 11)
        #expect(samples?.allSatisfy { $0.isFinite && $0 >= 0 } == true)
        #expect((recordedProfile?.totalMilliseconds ?? 0) > 0)
    }

    @Test func coldThousandCaptionBuildFitsOneFrameOnProMotionDevice() {
        let subtitles = (0..<1_000).map { offset in
            let start = Double(offset) * 1.8
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1.2,
                text: "Caption \(offset + 1)"
            )
        }
        var samplesMS: [Double] = []
        samplesMS.reserveCapacity(24)
        var retainedCount = 0
        for iteration in 0..<24 {
            let started = ProcessInfo.processInfo.systemUptime
            let cache = ContentViewModel.buildTimelineCache(
                sourceSubtitles: subtitles,
                signature: signature(fingerprint: 200 + iteration),
                normalizedFPS: fps,
                rawCanvasTotalFrames: 54_000,
                quantizationCorrectionFPS: fps
            )
            samplesMS.append(
                max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
            retainedCount += cache.editorSubtitles.count
        }

        let sorted = samplesMS.sorted()
        let p95Index = max(0, Int(ceil(Double(sorted.count) * 0.95)) - 1)
        let p95 = sorted[p95Index]
        #expect(retainedCount == 48_000)
        #expect(
            p95 <= InteractionFrameBudgetPolicy.budgetMilliseconds(),
            "Cold timeline p95 \(p95) ms exceeds the 240 Hz work budget"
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

    @Test func timingCommitWithLocalGapTopologyUsesBoundedReplacementFallback() {
        // A boundary retime that opens one adjacent silence row is still a
        // timing-only document change. The strict timing splice must decline
        // (its fixed row topology is no longer valid), then the commit router
        // must use the bounded replacement path instead of rebuilding every
        // subtitle on the input callback.
        let before = makeSubtitles()
        let cache = build(before, fingerprint: 1)
        var after = before
        after[1] = after[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: 6.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 7.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let script = ContentViewModel.timelineSpliceEditScript(
            before: before,
            after: after
        )
        guard case .timingOnly = script else {
            Issue.record("expected a timing-only edit script")
            return
        }

        let spliced = ContentViewModel.splicedTimelineCache(
            from: cache,
            editScript: script,
            after: after,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )

        #expect(spliced != nil)
        #expect(spliced == build(after, fingerprint: 2))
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

    // MARK: - v3: count-changing replacement splices

    private func replacementEqualsFreshRebuild(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeRange: Range<Int>,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let cache = build(before, fingerprint: 1)
        let spliced = cache.replacingSegments(
            beforeRange: beforeRange,
            rawSubtitles: after,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )
        let fresh = build(after, fingerprint: 2)
        #expect(spliced != nil, sourceLocation: sourceLocation)
        #expect(spliced == fresh, sourceLocation: sourceLocation)
    }

    @Test func splitLikeInsertMatchesFreshRebuild() {
        // Split B into B-left + B-right (retime + insert at the same slot).
        let before = makeSubtitles()
        var after = before
        let left = after[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: 6.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 7.0, fps: fps, mode: .nearest),
            fps: fps
        )
        let right = SubtitleSegment(index: 6, start: 7.0, end: 8.0, text: "B2")
        after.replaceSubrange(1...1, with: [left, right])
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: 1..<2)
    }

    @Test func deleteMiddleMatchesFreshRebuild() {
        let before = makeSubtitles()
        var after = before
        after.remove(at: 2) // C
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: 2..<3)
    }

    @Test func appendRowAtEndMatchesFreshRebuild() {
        let before = makeSubtitles()
        var after = before
        let count = after.count
        after.append(SubtitleSegment(index: 6, start: 30.0, end: 31.0, text: "F"))
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: count..<count)
    }

    @Test func tailRebuildTracksAnIncreasedSuffixIndex() {
        let before = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "A"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "B"),
            SubtitleSegment(index: 3, start: 7.0, end: 8.0, text: "C")
        ]
        let inserted = SubtitleSegment(index: 2, start: 2.5, end: 3.0, text: "inserted")
        let after = [
            before[0],
            inserted,
            before[1].updatingIndex(3),
            before[2].updatingIndex(4)
        ]
        let resident = FrameClockSegmentIndex(subtitles: before, fps: fps)
        let spliced = resident.rebuildingTail(
            replacingOffsets: 1..<1,
            with: [inserted],
            suffixSegments: after[2...],
            fps: fps
        )

        #expect(spliced == FrameClockSegmentIndex(subtitles: after, fps: fps))
        #expect(spliced?.nextPersistentSegmentIndex() == 5)
    }

    @Test func tailRebuildRecomputesWhenItRemovesTheMaximumIndex() {
        let before = [
            SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "A"),
            SubtitleSegment(index: 2, start: 4.0, end: 5.0, text: "B"),
            SubtitleSegment(index: 9, start: 7.0, end: 8.0, text: "C")
        ]
        let resident = FrameClockSegmentIndex(subtitles: before, fps: fps)

        let spliced = resident.rebuildingTail(
            replacingOffsets: 2..<3,
            with: [],
            suffixSegments: before[3...],
            fps: fps
        )

        #expect(spliced == FrameClockSegmentIndex(subtitles: Array(before[..<2]), fps: fps))
        #expect(spliced?.nextPersistentSegmentIndex() == 3)
    }

    @Test func mergePairMatchesFreshRebuild() {
        // Merge B+C into one segment (delete + retime + text rewrite).
        let before = makeSubtitles()
        var after = before
        let merged = SubtitleSegment(index: 2, start: 6.0, end: 11.0, text: "B C")
        after.replaceSubrange(1...2, with: [merged])
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: 1..<3)
    }

    @Test func canonicalSilenceInMiddleMatchesFreshRebuild() {
        // Insert a canonical silence row between B and C (SilenceSegmentEdit
        // shape) — gaps in the replaced middle must splice, not decline.
        let before = makeSubtitles()
        var after = before
        let silence = SubtitleTimelineRows.silenceSegment(
            startFrame: FrameClockSync.frame(for: 8.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 8.0, fps: fps, mode: .nearest) + 1,
            fps: fps,
            index: 9
        )
        after[2] = after[2].updatingTiming(
            startFrame: FrameClockSync.frame(for: 8.0, fps: fps, mode: .nearest) + 1,
            endFrame: FrameClockSync.frame(for: 11.0, fps: fps, mode: .nearest),
            fps: fps
        )
        after.insert(silence, at: 2)
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: 2..<3)
    }

    @Test func neighborCrossingMoveMatchesFreshRebuild() {
        // Move D to sit between B and C — v2 declined this (order violation);
        // the v3 replacement path re-localizes it via prefix/suffix stripping.
        let before = makeSubtitles()
        var after = before
        let moved = after[3].updatingTiming(
            startFrame: FrameClockSync.frame(for: 4.5, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 5.5, fps: fps, mode: .nearest),
            fps: fps
        )
        after.remove(at: 3)
        after.insert(moved, at: 1)
        replacementEqualsFreshRebuild(before: before, after: after, beforeRange: 1..<4)
    }

    @Test func envelopeChangingAppendFallsBackToFullRebuild() {
        let before = makeSubtitles()
        var after = before
        let count = after.count
        let beyond = TimeInterval(totalFrames) / fps + 3.0
        after.append(SubtitleSegment(index: 6, start: beyond - 1.0, end: beyond, text: "F"))
        let cache = build(before, fingerprint: 1)
        #expect(
            cache.replacingSegments(
                beforeRange: count..<count,
                rawSubtitles: after,
                normalizedFPS: fps,
                quantizationCorrectionFPS: fps,
                rawCanvasTotalFrames: totalFrames,
                sourceFingerprint: 2
            ) == nil
        )
    }

    // MARK: - v3: edit-script detector (pure)

    @Test func editScriptClassifiesShapes() {
        let base = makeSubtitles()
        #expect(ContentViewModel.timelineSpliceEditScript(before: base, after: base) == .unchanged)

        var retimed = base
        retimed[2] = retimed[2].updatingTiming(startFrame: 250, endFrame: 320, fps: fps)
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: retimed)
                == .timingOnly(span: 2...2)
        )

        var inserted = base
        inserted.insert(SubtitleSegment(index: 6, start: 12.0, end: 13.0, text: "X"), at: 3)
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: inserted)
                == .replacement(beforeRange: 3..<3)
        )

        var deleted = base
        deleted.remove(at: 1)
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: deleted)
                == .replacement(beforeRange: 1..<2)
        )

        // A single-row text rewrite is its own bounded route (C-4): the cache is
        // kept by swapping that one entry, not by rebuilding the index tail.
        var textChanged = base
        textChanged[0] = textChanged[0].updatingText("changed")
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: textChanged)
                == .textOnly(offset: 0)
        )

        // Two rows retexted in one commit still take the replacement route.
        var twoRowsTextChanged = base
        twoRowsTextChanged[0] = twoRowsTextChanged[0].updatingText("changed")
        twoRowsTextChanged[1] = twoRowsTextChanged[1].updatingText("changed too")
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: twoRowsTextChanged)
                == .replacement(beforeRange: 0..<2)
        )

        // Count-equal whole-document shifts stay timingOnly (the span splice is
        // correct at any width); the replacement cap guards COUNT-changing
        // rewrites like ripple-delete.
        let shifted = base.map { segment in
            segment.updatingTiming(
                startFrame: FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) + 30,
                endFrame: FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) + 30,
                fps: fps
            )
        }
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: base, after: shifted)
                == .timingOnly(span: 0...4)
        )

        // Ripple-delete shape: one removed AND every survivor shifted — the
        // middle spans the whole document with a count change, so it must
        // decline under the width cap.
        var rippled = Array(base.dropFirst())
        rippled = rippled.map { segment in
            segment.updatingTiming(
                startFrame: max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - 60),
                endFrame: max(1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - 60),
                fps: fps
            )
        }
        #expect(
            ContentViewModel.timelineSpliceEditScript(
                before: base,
                after: rippled,
                maximumReplacementWidth: 3
            ) == .unsupported
        )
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
