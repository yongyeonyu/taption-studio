import Foundation
import Testing
@testable import Taption

/// C-4: the frame index (`FrameClockSegmentIndex`) itself is fast; the defect is
/// how often the whole timeline cache — and with it BOTH frame indexes — is
/// rebuilt from scratch. These tests pin the two halves of the fix:
///
/// 1. every commit shape that CAN be spliced produces a cache that is
///    bit-identical to the full `buildTimelineCache` rebuild, proven over a
///    deterministic random edit sequence, and
/// 2. the routing actually takes the bounded route (a single-row text edit is
///    an O(1) entry swap, not a tail rebuild of 646 entries plus two fresh
///    UUID maps).
@MainActor
struct TimelineCacheIncrementalRebuildTests {
    private let fps = 30.0
    private let totalFrames = 18_000 // 10 minutes @ 30 fps

    private func signature(fingerprint: Int) -> ContentViewModel.TimelineCacheSignature {
        ContentViewModel.TimelineCacheSignature(
            sourceFingerprint: fingerprint,
            fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()),
            totalFrames: max(1, totalFrames)
        )
    }

    private func build(
        _ subtitles: [SubtitleSegment],
        fingerprint: Int
    ) -> ContentViewModel.TimelineCache {
        ContentViewModel.buildTimelineCache(
            sourceSubtitles: subtitles,
            signature: signature(fingerprint: fingerprint),
            normalizedFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            quantizationCorrectionFPS: fps
        )
    }

    private func route(
        _ cache: ContentViewModel.TimelineCache,
        script: TimelineSpliceEditScript,
        after: [SubtitleSegment],
        fingerprint: Int
    ) -> ContentViewModel.TimelineCache? {
        ContentViewModel.splicedTimelineCache(
            from: cache,
            editScript: script,
            after: after,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: fingerprint
        )
    }

    private func document(rowCount: Int) -> [SubtitleSegment] {
        (0..<rowCount).map { offset in
            let start = Double(offset) * 4.0 + 1.0
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 2.0,
                text: "Caption \(offset + 1)"
            )
        }
    }

    /// Deterministic 64-bit generator so a failure is reproducible from the seed
    /// alone (no dependence on the system RNG).
    private struct SeededGenerator: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    /// Compact, reproducible description of the first divergence: which cache
    /// component differs plus the exact document that produced it, so a failure
    /// can be turned into a deterministic minimal test.
    private static func mismatchReport(
        step: Int,
        kind: String,
        script: TimelineSpliceEditScript,
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        spliced: ContentViewModel.TimelineCache,
        fresh: ContentViewModel.TimelineCache
    ) -> String {
        var differing: [String] = []
        if spliced.displayedSubtitles != fresh.displayedSubtitles { differing.append("displayedSubtitles") }
        if spliced.editorSubtitles != fresh.editorSubtitles { differing.append("editorSubtitles") }
        if spliced.timelineSubtitles != fresh.timelineSubtitles { differing.append("timelineSubtitles") }
        if spliced.displayedSubtitleFrameIndex != fresh.displayedSubtitleFrameIndex {
            differing.append("displayedFrameIndex")
        }
        if spliced.timelineSubtitleFrameIndex != fresh.timelineSubtitleFrameIndex {
            differing.append("timelineFrameIndex")
        }
        if spliced.playbackBoundarySnapshot != fresh.playbackBoundarySnapshot {
            differing.append("playbackBoundarySnapshot")
        }
        if spliced.overlappingSubtitleIDs != fresh.overlappingSubtitleIDs {
            differing.append("overlappingSubtitleIDs")
        }
        if spliced.timelineTotalFrames != fresh.timelineTotalFrames { differing.append("timelineTotalFrames") }
        func compact(_ segments: [SubtitleSegment]) -> String {
            segments
                .map { "(\($0.index),\($0.start),\($0.end),\($0.isGap ? "gap" : "row"))" }
                .joined(separator: " ")
        }
        let splicedRowCount = spliced.timelineSubtitles.count
        let freshRowCount = fresh.timelineSubtitles.count
        return "step=\(step) kind=\(kind) script=\(script) differing=\(differing) "
            + "rows spliced=\(splicedRowCount) fresh=\(freshRowCount)\nBEFORE \(compact(before))\nAFTER \(compact(after))"
    }

    // MARK: - Classification

    @Test func singleRowTextEditIsClassifiedAsTextOnly() {
        let before = document(rowCount: 6)
        var after = before
        after[3] = after[3].updatingText("edited")
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: before, after: after)
                == .textOnly(offset: 3)
        )

        // A text change that also moves timing is NOT text-only.
        var retimedAndRetexted = before
        retimedAndRetexted[3] = retimedAndRetexted[3]
            .updatingText("edited")
            .updatingTiming(startFrame: 400, endFrame: 460, fps: fps)
        #expect(
            ContentViewModel.timelineSpliceEditScript(
                before: before,
                after: retimedAndRetexted
            ) == .replacement(beforeRange: 3..<4)
        )

        // Two rows retexted in one commit stays on the replacement route: one
        // `replacingText` per row would copy the row arrays once per row.
        var twoRows = before
        twoRows[2] = twoRows[2].updatingText("edited a")
        twoRows[3] = twoRows[3].updatingText("edited b")
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: before, after: twoRows)
                == .replacement(beforeRange: 2..<4)
        )

        // Timing-only must keep its own route (the preserved path C-4 asked to
        // verify still exists).
        var retimed = before
        retimed[3] = retimed[3].updatingTiming(startFrame: 400, endFrame: 460, fps: fps)
        #expect(
            ContentViewModel.timelineSpliceEditScript(before: before, after: retimed)
                == .timingOnly(span: 3...3)
        )
    }

    @Test func sourceProjectionIndexNormalizationUsesBoundedSplices() {
        var before = document(rowCount: 120)
        for position in before.indices {
            before[position] = before[position].updatingIndex(10_000 + position * 3)
        }

        let indexOnly = before.enumerated().map { position, segment in
            segment.updatingIndex(position + 1)
        }
        let indexOnlyScript = ContentViewModel.timelineSpliceEditScript(
            before: before,
            after: indexOnly
        )
        #expect(indexOnlyScript == .indexOnly)
        #expect(
            route(
                build(before, fingerprint: 1),
                script: indexOnlyScript,
                after: indexOnly,
                fingerprint: 2
            ) == build(indexOnly, fingerprint: 2)
        )

        var normalizedTextEdit = indexOnly
        normalizedTextEdit[7] = normalizedTextEdit[7].updatingText("projected edit")
        let replacementScript = ContentViewModel.timelineSpliceEditScript(
            before: before,
            after: normalizedTextEdit
        )
        #expect(
            replacementScript
                == .replacementWithIndexNormalization(beforeRange: 7..<8)
        )
        #expect(
            route(
                build(before, fingerprint: 1),
                script: replacementScript,
                after: normalizedTextEdit,
                fingerprint: 2
            ) == build(normalizedTextEdit, fingerprint: 2)
        )
    }

    @Test func avatarPerformanceEditReplacesTheWarmCachedSubtitle() {
        let before = document(rowCount: 6)
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 9
            ),
            animationSeed: 91
        )
        var after = before
        after[3] = after[3].updatingSpeakerAvatarPerformance(
            performance,
            at: 0,
            visibleLineCount: 1
        )

        let script = ContentViewModel.timelineSpliceEditScript(
            before: before,
            after: after
        )
        #expect(script == .replacement(beforeRange: 3..<4))

        let spliced = route(
            build(before, fingerprint: 1),
            script: script,
            after: after,
            fingerprint: 2
        )
        #expect(spliced == build(after, fingerprint: 2))
        #expect(
            spliced?.displayedSubtitles[3]
                .speakerAvatarPerformance(at: 0)?
                .manualSelection?.tile == 9
        )
    }

    @Test func sourceBackedLocalReorderStaysInside240HzBudgetAt1290Rows() {
        var before = document(rowCount: 1_290)
        for position in before.indices {
            before[position] = before[position].updatingIndex(20_000 + position * 2)
        }
        var after = before
        let left = before[8]
        let right = before[9]
        after[8] = right.updatingTiming(start: left.start, end: left.end)
        after[9] = left.updatingTiming(start: right.start, end: right.end)
        let cache = build(before, fingerprint: 1)
        let script = ContentViewModel.timelineSpliceEditScript(before: before, after: after)
        #expect(script == .replacement(beforeRange: 8..<10))

        var samples: [Double] = []
        samples.reserveCapacity(240)
        for fingerprint in 2..<242 {
            let started = ProcessInfo.processInfo.systemUptime
            let result = route(
                cache,
                script: script,
                after: after,
                fingerprint: fingerprint
            )
            samples.append(
                max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
            #expect(result != nil)
        }
        let ordered = samples.sorted()
        let p95 = ordered[min(ordered.count - 1, Int(Double(ordered.count) * 0.95))]
        let maximum = ordered.last ?? .infinity
        print(
            "source_backed_reorder_splice_240hz samples=\(samples.count) "
                + "p95_ms=\(p95) max_ms=\(maximum) budget_ms=\(1_000.0 / 240.0)"
        )
        #expect(p95 <= 1_000.0 / 240.0)
    }

    // MARK: - Bit-identity

    @Test func textOnlySpliceIsBitIdenticalToFullRebuildAndToTheOldRoute() {
        let before = document(rowCount: 60)
        var after = before
        after[7] = after[7].updatingText("edited caption body")
        let cache = build(before, fingerprint: 1)

        let script = ContentViewModel.timelineSpliceEditScript(before: before, after: after)
        #expect(script == .textOnly(offset: 7))
        let spliced = route(cache, script: script, after: after, fingerprint: 2)
        let fresh = build(after, fingerprint: 2)
        // The route the commit used to take before C-4.
        let legacyReplacement = cache.replacingSegments(
            beforeRange: 7..<8,
            rawSubtitles: after,
            normalizedFPS: fps,
            quantizationCorrectionFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            sourceFingerprint: 2
        )

        #expect(spliced != nil)
        #expect(spliced == fresh)
        #expect(legacyReplacement == fresh)
    }

    @Test func textOnlySpliceHandlesFirstLastAndQuantizationTrimmedRows() {
        let before = document(rowCount: 12)
        for offset in [0, 5, 11] {
            var after = before
            after[offset] = after[offset].updatingText("row \(offset) rewritten")
            let cache = build(before, fingerprint: 1)
            let script = ContentViewModel.timelineSpliceEditScript(before: before, after: after)
            #expect(script == .textOnly(offset: offset))
            #expect(route(cache, script: script, after: after, fingerprint: 2) == build(after, fingerprint: 2))
        }

        // A row whose cached end was trimmed by quantization correction must
        // keep the trimmed end after the text swap.
        var touching = document(rowCount: 4)
        touching[1] = touching[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: touching[1].start, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: touching[2].start, fps: fps, mode: .nearest) + 1,
            fps: fps
        )
        var after = touching
        after[1] = after[1].updatingText("trimmed row rewritten")
        let cache = build(touching, fingerprint: 1)
        let script = ContentViewModel.timelineSpliceEditScript(before: touching, after: after)
        #expect(script == .textOnly(offset: 1))
        #expect(route(cache, script: script, after: after, fingerprint: 2) == build(after, fingerprint: 2))
    }

    /// Fail-closed: when the canonical array order is NOT start-time order the
    /// index's sorted offset addresses a different row, so the text route must
    /// decline instead of patching the wrong caption.
    @Test func textOnlySpliceDeclinesWhenCanonicalOrderIsNotSortedOrder() {
        var unsorted = document(rowCount: 6)
        unsorted.swapAt(1, 4)
        let cache = build(unsorted, fingerprint: 1)
        var after = unsorted
        after[1] = after[1].updatingText("rewritten out-of-order row")

        let script = ContentViewModel.timelineSpliceEditScript(before: unsorted, after: after)
        #expect(script == .textOnly(offset: 1))
        #expect(route(cache, script: script, after: after, fingerprint: 2) == nil)
    }

    /// Regression (found by the property test below): extending a caption's end
    /// PAST the following caption's start carries the row builder's running
    /// cursor beyond the spliced neighbourhood, so the next synthesized silence
    /// row starts later than the cached one. Row count and gap pattern both stay
    /// identical, so the topology check cannot see it — the cursor guard must
    /// decline and let the full rebuild answer.
    @Test func overlapExtendingRetimeThatMovesALaterGapDeclines() {
        // A(0.5-1.0) B(1.0-1.4) C(1.35-1.7) D(3.0-3.5): C overlaps B, and a gap
        // separates C from D. Extending B past C's end moves that gap's start.
        let before = [
            SubtitleSegment(index: 1, start: 0.5, end: 1.0, text: "A"),
            SubtitleSegment(index: 2, start: 1.0, end: 1.4, text: "B"),
            SubtitleSegment(index: 3, start: 1.35, end: 1.7, text: "C"),
            SubtitleSegment(index: 4, start: 3.0, end: 3.5, text: "D")
        ]
        var after = before
        after[1] = after[1].updatingTiming(
            startFrame: FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest),
            endFrame: FrameClockSync.frame(for: 2.2, fps: fps, mode: .nearest),
            fps: fps
        )
        let cache = build(before, fingerprint: 1)
        let script = ContentViewModel.timelineSpliceEditScript(before: before, after: after)
        #expect(script == .timingOnly(span: 1...1))
        let spliced = route(cache, script: script, after: after, fingerprint: 2)
        let fresh = build(after, fingerprint: 2)
        // The cursor guard must decline: the cached neighbourhood cannot see the
        // gap that moved behind it.
        #expect(spliced == nil)
        // The full rebuild is the authority: the gap before D now starts at B's
        // new end (2.2 s), not at C's end.
        let dStartFrame = FrameClockSync.frame(for: 3.0, fps: fps, mode: .nearest)
        let gapBeforeD = fresh.timelineSubtitles.first {
            $0.isGap
                && FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest) == dStartFrame
        }
        #expect(gapBeforeD != nil)
        #expect(
            FrameClockSync.frame(for: gapBeforeD?.start ?? -1, fps: fps, mode: .nearest)
                == FrameClockSync.frame(for: 2.2, fps: fps, mode: .nearest)
        )
    }

    /// Property test: a deterministic random edit sequence drives the SHIPPED
    /// routing (`timelineSpliceEditScript` -> `splicedTimelineCache`). Every
    /// accepted splice must equal the full rebuild of the same document, field
    /// for field. A declined splice is allowed (the caller falls back), but it
    /// must never produce a WRONG cache.
    @Test func randomEditSequenceKeepsSplicedCacheBitIdenticalToFullRebuild() {
        var generator = SeededGenerator(seed: 0xC4_5EED_1234)
        var raw = document(rowCount: 40)
        var cache = build(raw, fingerprint: 1)
        var revision = 1
        var scriptCounts: [String: Int] = [:]
        var acceptedByKind: [String: Int] = [:]
        var mismatchesByKind: [String: Int] = [:]
        var firstMismatchReport: String?
        var acceptedSpliceCount = 0
        var declinedSpliceCount = 0

        for step in 0..<240 {
            let before = raw
            var after = raw
            switch Int.random(in: 0..<6, using: &generator) {
            case 0:
                // Text-only rewrite.
                let offset = Int.random(in: 0..<after.count, using: &generator)
                after[offset] = after[offset].updatingText("rewritten \(step)")
            case 1:
                // Timing nudge inside the neighbouring gaps.
                let offset = Int.random(in: 0..<after.count, using: &generator)
                let delta = Int.random(in: -12...12, using: &generator)
                let startFrame = max(
                    0,
                    FrameClockSync.frame(for: after[offset].start, fps: fps, mode: .nearest) + delta
                )
                let endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frame(for: after[offset].end, fps: fps, mode: .nearest) + delta
                )
                after[offset] = after[offset].updatingTiming(
                    startFrame: startFrame,
                    endFrame: endFrame,
                    fps: fps
                )
            case 2:
                // Boundary drag: move one edge only.
                let offset = Int.random(in: 0..<after.count, using: &generator)
                let startFrame = FrameClockSync.frame(
                    for: after[offset].start,
                    fps: fps,
                    mode: .nearest
                )
                let endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frame(for: after[offset].end, fps: fps, mode: .nearest)
                        + Int.random(in: -20...20, using: &generator)
                )
                after[offset] = after[offset].updatingTiming(
                    startFrame: startFrame,
                    endFrame: endFrame,
                    fps: fps
                )
            case 3 where after.count < 60:
                // Insert a new row inside a gap.
                let offset = Int.random(in: 0..<after.count, using: &generator)
                let anchorEnd = FrameClockSync.frame(
                    for: after[offset].end,
                    fps: fps,
                    mode: .nearest
                )
                let inserted = SubtitleSegment(
                    index: after.count + 1,
                    start: FrameClockSync.time(for: anchorEnd + 4, fps: fps),
                    end: FrameClockSync.time(for: anchorEnd + 20, fps: fps),
                    text: "inserted \(step)"
                )
                after.insert(inserted, at: offset + 1)
                after.sort { lhs, rhs in
                    lhs.start == rhs.start ? lhs.index < rhs.index : lhs.start < rhs.start
                }
            case 4 where after.count > 8:
                // Delete a row.
                after.remove(at: Int.random(in: 0..<after.count, using: &generator))
            default:
                // No-op commit (drag released without a change).
                break
            }

            // Keep the walk on ordered documents: order violations have their
            // own dedicated fallback tests, and an unordered canonical array
            // would only measure how often every route declines.
            if !SubtitleTimelineRows.areSortedByStartTime(after) {
                after = before
            }

            let script = ContentViewModel.timelineSpliceEditScript(before: before, after: after)
            let kind: String
            switch script {
            case .unchanged: kind = "unchanged"
            case .indexOnly: kind = "indexOnly"
            case .textOnly: kind = "textOnly"
            case .timingOnly: kind = "timingOnly"
            case .replacement: kind = "replacement"
            case .replacementWithIndexNormalization:
                kind = "replacementWithIndexNormalization"
            case .unsupported: kind = "unsupported"
            }
            scriptCounts[kind, default: 0] += 1

            revision += 1
            let spliced = route(cache, script: script, after: after, fingerprint: revision)
            let fresh = build(after, fingerprint: revision)
            if let spliced {
                acceptedSpliceCount += 1
                acceptedByKind[kind, default: 0] += 1
                if spliced != fresh {
                    mismatchesByKind[kind, default: 0] += 1
                    if firstMismatchReport == nil {
                        firstMismatchReport = Self.mismatchReport(
                            step: step,
                            kind: kind,
                            script: script,
                            before: before,
                            after: after,
                            spliced: spliced,
                            fresh: fresh
                        )
                    }
                }
            } else {
                declinedSpliceCount += 1
            }
            // Each step is judged independently: carrying a diverged cache
            // forward would report one root cause as dozens of failures.
            cache = fresh
            raw = after
        }

        #expect(
            mismatchesByKind.isEmpty,
            "\(mismatchesByKind) — first: \(firstMismatchReport ?? "none")"
        )

        // The property is only meaningful if the sequence actually exercised
        // every bounded route — and if the routes were actually ACCEPTED, not
        // silently declining into the full rebuild the fix exists to avoid.
        #expect((scriptCounts["textOnly"] ?? 0) >= 20)
        #expect((scriptCounts["timingOnly"] ?? 0) >= 20)
        #expect((scriptCounts["replacement"] ?? 0) >= 10)
        #expect((scriptCounts["unchanged"] ?? 0) >= 5)
        #expect((acceptedByKind["textOnly"] ?? 0) >= 10)
        #expect((acceptedByKind["timingOnly"] ?? 0) >= 10)
        #expect(acceptedSpliceCount >= 100)
        #expect(declinedSpliceCount + acceptedSpliceCount == 240)
    }

    /// Mutation pin: routing a single-row text edit back through the bounded
    /// REPLACEMENT splice (what the commit did before C-4) rebuilds the index
    /// tail and both UUID maps. Same answer, order-of-magnitude more work — so
    /// reverting the incremental route fails this ratio.
    @Test func textOnlyRouteCostsFarLessThanTheReplacementRouteItReplaced() {
        let before = document(rowCount: 1_000)
        var after = before
        after[9] = after[9].updatingText("edited caption body")
        let cache = ContentViewModel.buildTimelineCache(
            sourceSubtitles: before,
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: 1,
                fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()),
                totalFrames: 260_000
            ),
            normalizedFPS: fps,
            rawCanvasTotalFrames: 260_000,
            quantizationCorrectionFPS: fps
        )

        func median(_ samples: [Double]) -> Double {
            let sorted = samples.sorted()
            return sorted[sorted.count / 2]
        }

        var textSamples: [Double] = []
        var replacementSamples: [Double] = []
        for iteration in 0..<11 {
            let fingerprint = 100 + iteration
            var started = ProcessInfo.processInfo.systemUptime
            let textResult = ContentViewModel.splicedTimelineCache(
                from: cache,
                editScript: .textOnly(offset: 9),
                after: after,
                normalizedFPS: fps,
                quantizationCorrectionFPS: fps,
                rawCanvasTotalFrames: 260_000,
                sourceFingerprint: fingerprint
            )
            textSamples.append(max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000)

            started = ProcessInfo.processInfo.systemUptime
            let replacementResult = ContentViewModel.splicedTimelineCache(
                from: cache,
                editScript: .replacement(beforeRange: 9..<10),
                after: after,
                normalizedFPS: fps,
                quantizationCorrectionFPS: fps,
                rawCanvasTotalFrames: 260_000,
                sourceFingerprint: fingerprint
            )
            replacementSamples.append(
                max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
            )

            // Both routes must agree; the cheap one is not an approximation.
            #expect(textResult != nil)
            #expect(textResult == replacementResult)
        }

        let textMedian = median(textSamples)
        let replacementMedian = median(replacementSamples)
        // One line of evidence per run: the shipped route's cost against the
        // route it replaced, on the same machine, same document, same edit.
        print(
            "c4_route_cost text_median_ms=\(textMedian) "
                + "replacement_median_ms=\(replacementMedian) "
                + "text_max_ms=\(textSamples.max() ?? 0) "
                + "replacement_max_ms=\(replacementSamples.max() ?? 0)"
        )
        #expect(
            textMedian * 3.0 <= replacementMedian,
            "text splice median \(textMedian) ms vs replacement route \(replacementMedian) ms"
        )
    }

    // MARK: - rebuild_reason instrumentation

    @Test func singleRowTextCommitKeepsTheTimelineCacheWarm() {
        let model = ContentViewModel(previewMode: false)
        let subtitles = document(rowCount: 120)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-text-commit.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = subtitles
        _ = model.timelineDerivedState()
        let rebuildsAfterLoad = model.timelineCacheFullRebuildTotalCount

        model.updateSubtitleText(for: subtitles[42].id, to: "rewritten row")
        let snapshot = model.timelineDerivedState()

        #expect(model.timelineCacheFullRebuildTotalCount == rebuildsAfterLoad)
        #expect(model.pendingTimelineCacheRebuildReason == nil)
        #expect(snapshot.displayedSubtitles[42].text == "rewritten row")
        #expect(
            snapshot.displayedSubtitleFrameIndex.segment(id: subtitles[42].id)?.text
                == "rewritten row"
        )
        #expect(
            snapshot.timelineSubtitleFrameIndex.segment(id: subtitles[42].id)?.text
                == "rewritten row"
        )
        // Mutation guard: the counter above is only meaningful because a genuine
        // invalidation still costs exactly one attributed rebuild.
        model.timelineCache = nil
        model.noteTimelineCacheRebuildReason(.recognitionStreamingPublish)
        _ = model.timelineDerivedState()
        #expect(model.timelineCacheFullRebuildTotalCount == rebuildsAfterLoad + 1)
        #expect(
            model.timelineCacheFullRebuildReasonCounts[.recognitionStreamingPublish] == 1
        )
        #expect(
            model.timelineCacheFullRebuildReasonHistogram()
                .contains("recognition_streaming_publish=1")
        )
    }

    @Test func fullRebuildLogRowNamesItsTrigger() {
        var rows: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "timeline_cache_full_rebuild" {
                rows.append(fields)
            }
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 60,
            currentFrame: 0,
            totalFrames: 1_800,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-reason.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = document(rowCount: 10)
        _ = model.timelineDerivedState()

        #expect(!rows.isEmpty)
        let first = rows[0]
        #expect(first["rebuild_reason"] != nil)
        #expect(first["rebuild_reason_histogram"] != nil)
        #expect(first["full_rebuild_total"] != nil)
        #expect(first["subtitle_count"] != nil)
        #expect(first["is_interaction_active"] != nil)
        #expect(first["is_timeline_drag_active"] != nil)
        #expect(first["status"] == .string("ok"))
    }

    @Test func recognitionStreamingPublishOwnsItsRebuildReason() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 60,
            currentFrame: 0,
            totalFrames: 1_800,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-streaming.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = document(rowCount: 10)
        _ = model.timelineDerivedState()
        let before = model.timelineCacheFullRebuildTotalCount

        model.invalidateTimelineCachesForProgressiveSubtitlePublish()
        _ = model.timelineDerivedState()

        #expect(model.timelineCacheFullRebuildTotalCount == before + 1)
        #expect(
            model.timelineCacheFullRebuildReasonCounts[.recognitionStreamingPublish] == 1
        )
    }

    @Test func clipTimelineChangeIsAttributedToTheClipSeam() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 60,
            currentFrame: 0,
            totalFrames: 1_800,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-clips.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = document(rowCount: 10)
        _ = model.timelineDerivedState()
        let before = model.timelineCacheFullRebuildTotalCount

        model.nleTimelineClips = [
            AISSProjectMappedClip(
                id: "clip_1",
                order: 0,
                kind: .video,
                sourceURL: nil,
                displayName: "c4-clips.mp4",
                timelineStartFrame: 0,
                timelineEndFrame: 300,
                timelineStart: 0,
                timelineEnd: 10,
                sourceFrameCount: 300,
                sourceDuration: 10,
                fps: fps,
                sourceSize: nil
            )
        ]
        _ = model.timelineDerivedState()

        #expect(model.timelineCacheFullRebuildTotalCount >= before + 1)
        #expect((model.timelineCacheFullRebuildReasonCounts[.clipTimelineChanged] ?? 0) >= 1)
    }
}
