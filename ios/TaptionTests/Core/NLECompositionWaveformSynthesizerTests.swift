import XCTest
import CoreGraphics
@testable import Taption

/// Decoder-parity synthesis (C2/C3/C4/C5): source→timeline peak resampling that
/// matches a real `AudioWaveformExtractor` composition decode — source-density
/// output (no hardcoded 100 pps / 96 000 cap), interval **max** aggregation that
/// preserves speed transients, half-open cut boundaries, and global-max
/// normalization — verified against an *independent* simple interval reference
/// oracle (not a copy of the production reducer), plus the feature-flag resolver
/// and the honest O(clips log clips + points + mapped source samples) bound.
final class NLECompositionWaveformSynthesizerTests: XCTestCase {

    private let fps = 60.0
    private let mediaFrames = 600
    /// Source peaks: first half quiet (0.25), second half loud (0.75); density
    /// 60 pps (600 peaks / 10 s) so source frame N ≈ peak index N.
    private var sourcePeaks: WaveformPeakResult {
        // 600 peaks over 10 s → explicit validated 60 pps (P1-1: reuse requires it).
        WaveformPeakResult(
            waveform: (0..<mediaFrames).map { $0 < mediaFrames / 2 ? Float(0.25) : Float(0.75) },
            duration: Double(mediaFrames) / 60.0,
            pointsPerSecond: 60
        )
    }

    private func clip(
        id: String,
        timeline: Range<Int>,
        source: Range<Int>,
        mediaFrames: Int? = nil,
        fps: Double? = nil,
        instance: String = "instance_a"
    ) -> AISSProjectMappedClip {
        let resolvedFPS = fps ?? self.fps
        let resolvedMediaFrames = mediaFrames ?? self.mediaFrames
        return AISSProjectMappedClip(
            id: id,
            order: 0,
            kind: .video,
            sourceURL: nil,
            displayName: id,
            timelineStartFrame: timeline.lowerBound,
            timelineEndFrame: timeline.upperBound,
            timelineStart: Double(timeline.lowerBound) / resolvedFPS,
            timelineEnd: Double(timeline.upperBound) / resolvedFPS,
            sourceFrameCount: source.count,
            sourceDuration: Double(source.count) / resolvedFPS,
            sourceStartFrame: source.lowerBound,
            sourceEndFrame: source.upperBound,
            sourceMediaFrameCount: resolvedMediaFrames,
            sourceMediaDuration: Double(resolvedMediaFrames) / resolvedFPS,
            fps: resolvedFPS,
            sourceSize: CGSize(width: 100, height: 100),
            sourceInstanceID: instance
        )
    }

    private func synthesize(
        clips: [AISSProjectMappedClip],
        totalFrames: Int,
        fps: Double? = nil,
        peaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> NLECompositionWaveformSynthesizer.Synthesis? {
        NLECompositionWaveformSynthesizer.synthesize(
            clips: clips,
            timelineFPS: fps ?? self.fps,
            timelineTotalFrames: totalFrames,
            sourcePeaks: peaks
        )
    }

    // MARK: - Independent reference oracle

    /// Independent brute-force **time-axis** oracle (F4/F5). For each output
    /// bucket it scans *every* clip (an obvious `O(points × clips)` double loop —
    /// the opposite of production's single monotonic cursor) and, for every clip
    /// whose timeline interval genuinely overlaps the bucket, maps the overlap
    /// through the *source time axis* to a half-open source-peak interval and
    /// takes its max. Crucially it does NOT copy production's frame-ratio ×
    /// `peakCount / sourceMediaFrameCount` stretch (the very formula F5 corrects):
    /// it places source peak `j` at source-time `[j/density, (j+1)/density)` from
    /// the peaks' own declared density (explicit `pointsPerSecond`, else
    /// `round(peakCount/duration)`), and maps timeline time → source time by the
    /// clip's time-span endpoints. Uncovered timeline contributes 0; a zero-width
    /// intersection is never read. It shares only `FrameClockSync` /
    /// `waveformPointCount` (frame↔time + point count) with production. An
    /// integer ε on the floor/ceil absorbs float hair on exact boundaries without
    /// borrowing production's snap.
    private func referenceWaveform(
        clips: [AISSProjectMappedClip],
        fps: Double,
        totalFrames: Int,
        outputPointsPerSecond: Int,
        sources: (AISSProjectMappedClip) -> WaveformPeakResult
    ) -> [Float] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let duration = FrameClockSync.time(for: totalFrames, fps: normalizedFPS)
        let pointCount = AudioWaveformExtractor.waveformPointCount(
            duration: duration,
            pointsPerSecond: outputPointsPerSecond
        )
        let videoClips = clips.filter {
            $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame
        }
        let epsilon = 0.000_000_001
        var output = [Float](repeating: 0, count: pointCount)
        for i in 0..<pointCount {
            // Bucket timeline-time interval, clamped to the composition duration.
            let t0 = Double(i) / Double(outputPointsPerSecond)
            var t1 = Double(i + 1) / Double(outputPointsPerSecond)
            if t1 > duration { t1 = duration }
            guard t1 > t0 else { continue }

            var maxValue: Float = 0
            var covered = false
            for clip in videoClips {  // brute force: scan every clip, no cursor
                let source = sources(clip)
                let peaks = source.waveform
                guard !peaks.isEmpty,
                      clip.sourceMediaFrameCount > 0,
                      source.duration > 0 else { continue }
                // Clip timeline-time bounds and the overlap with this bucket.
                let clipTimelineStart = Double(clip.timelineStartFrame) / normalizedFPS
                let clipTimelineEnd = Double(clip.timelineEndFrame) / normalizedFPS
                let a = max(t0, clipTimelineStart)
                let b = min(t1, clipTimelineEnd)
                guard b > a, clipTimelineEnd > clipTimelineStart else { continue }
                // Peaks live on the source time axis at this declared density.
                let density = Double(source.pointsPerSecond
                    ?? max(1, Int((Double(peaks.count) / source.duration).rounded())))
                guard density > 0 else { continue }
                // Source-time span of the clip, from its media-frame endpoints.
                let sourceMediaFPS = Double(clip.sourceMediaFrameCount) / source.duration
                guard sourceMediaFPS > 0 else { continue }
                let sourceStartTime = Double(clip.sourceStartFrame) / sourceMediaFPS
                let sourceEndTime = Double(clip.sourceEndFrame) / sourceMediaFPS
                // Linear timeline-time → source-time map inside the clip.
                let sourceRate = (sourceEndTime - sourceStartTime)
                    / (clipTimelineEnd - clipTimelineStart)
                let sourceA = sourceStartTime + (a - clipTimelineStart) * sourceRate
                let sourceB = sourceStartTime + (b - clipTimelineStart) * sourceRate
                // Peaks whose [j/density,(j+1)/density) intersect [sourceA,sourceB).
                var lo = Int((sourceA * density + epsilon).rounded(.down))
                var hi = Int((sourceB * density - epsilon).rounded(.up))
                if lo < 0 { lo = 0 }
                if hi > peaks.count { hi = peaks.count }
                guard hi > lo else { continue }
                covered = true
                var k = lo
                while k < hi {
                    if peaks[k] > maxValue { maxValue = peaks[k] }
                    k += 1
                }
            }
            if covered { output[i] = min(1, max(0, maxValue)) }
        }
        if let m = output.max(), m > 0.000001 {
            output = output.map { max(0, min(1, $0 / m)) }
        }
        return output
    }

    private func assertMatchesOracle(
        _ clips: [AISSProjectMappedClip],
        totalFrames: Int,
        fps: Double? = nil,
        sources: @escaping (AISSProjectMappedClip) -> WaveformPeakResult,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let resolvedFPS = fps ?? self.fps
        let synthesis = NLECompositionWaveformSynthesizer.synthesize(
            clips: clips,
            timelineFPS: resolvedFPS,
            timelineTotalFrames: totalFrames,
            sourcePeaks: { sources($0) }
        )
        guard let synthesis else {
            XCTFail("expected synthesis, got nil", file: file, line: line)
            return
        }
        let reference = referenceWaveform(
            clips: clips,
            fps: resolvedFPS,
            totalFrames: totalFrames,
            outputPointsPerSecond: synthesis.outputPointsPerSecond,
            sources: sources
        )
        XCTAssertEqual(
            synthesis.waveform.waveform.count,
            reference.count,
            "point count parity",
            file: file,
            line: line
        )
        let count = min(synthesis.waveform.waveform.count, reference.count)
        for index in 0..<count {
            XCTAssertEqual(
                synthesis.waveform.waveform[index],
                reference[index],
                accuracy: 0.0005,
                "index \(index) diverged from reference oracle",
                file: file,
                line: line
            )
        }
    }

    private func value(_ synthesis: NLECompositionWaveformSynthesizer.Synthesis, atFraction f: Double) -> Float {
        let peaks = synthesis.waveform.waveform
        let index = min(peaks.count - 1, max(0, Int(f * Double(peaks.count))))
        return peaks[index]
    }

    // MARK: - Oracle-equality across cut / gap / trim / reorder / fps / speed

    func testSingleClipFullSourceMatchesOracleAndClampsEndpointGapToZero() {
        let c = clip(id: "c0", timeline: 0..<600, source: 0..<600)
        assertMatchesOracle([c], totalFrames: 600) { _ in self.sourcePeaks }
        let synthesis = synthesize(clips: [c], totalFrames: 600) { _ in sourcePeaks }!
        XCTAssertEqual(synthesis.gapPointCount, 0)          // endpoint gap 0 (C3)
        XCTAssertEqual(synthesis.reusedClipCount, 1)
        XCTAssertEqual(synthesis.outputPointsPerSecond, 60) // = source density
        // Normalized: loud (0.75) -> 1.0, quiet (0.25) -> 0.333.
        XCTAssertEqual(value(synthesis, atFraction: 0.9), 1.0, accuracy: 0.002)
        XCTAssertEqual(value(synthesis, atFraction: 0.1), 0.25 / 0.75, accuracy: 0.002)
    }

    func testTrimReorderCutGapMatchOracle() {
        // trim: timeline[0,300) reads source[300,600)
        assertMatchesOracle(
            [clip(id: "c0", timeline: 0..<300, source: 300..<600)],
            totalFrames: 300
        ) { _ in self.sourcePeaks }
        // reorder: later source range first
        assertMatchesOracle(
            [
                clip(id: "c0", timeline: 0..<300, source: 300..<600),
                clip(id: "c1", timeline: 300..<600, source: 0..<300)
            ],
            totalFrames: 600
        ) { _ in self.sourcePeaks }
        // cut + gap: clip / silence / clip
        assertMatchesOracle(
            [
                clip(id: "c0", timeline: 0..<300, source: 0..<300),
                clip(id: "c1", timeline: 600..<900, source: 300..<600)
            ],
            totalFrames: 900
        ) { _ in self.sourcePeaks }
    }

    func testIntegerSpeedRatioVariantsAreExactAndMatchOracle() {
        // Only whole-peak-aligned edits survive the F6 conservative gate. Integer
        // speed-ups pack N whole source peaks into each bucket (exact interval
        // max); a full-source 1:1 clip is trivially exact. Each must publish (0
        // conservative) and match the independent time-axis oracle.
        // 2x speed-up (source 600 over timeline 300): 2 whole peaks per bucket.
        let twoX = synthesize(clips: [clip(id: "c0", timeline: 0..<300, source: 0..<600)], totalFrames: 300) { _ in self.sourcePeaks }!
        XCTAssertEqual(twoX.conservativeBucketCount, 0)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<300, source: 0..<600)], totalFrames: 300) { _ in self.sourcePeaks }
        // 60 -> 30 fps ratio (source span double the timeline span): also 2x.
        assertMatchesOracle([clip(id: "c0", timeline: 0..<300, source: 0..<600)], totalFrames: 300) { _ in self.sourcePeaks }
        // 3x speed-up (source 600 over timeline 200): 3 whole peaks per bucket.
        let threeX = synthesize(clips: [clip(id: "c0", timeline: 0..<200, source: 0..<600)], totalFrames: 200) { _ in self.sourcePeaks }!
        XCTAssertEqual(threeX.conservativeBucketCount, 0)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<200, source: 0..<600)], totalFrames: 200) { _ in self.sourcePeaks }
    }

    func testFractionalSpeedAndSlowMotionRejectToDecodeFallback() {
        // F6: an edit that maps buckets onto fractional source-peak edges cannot
        // reproduce a real partial-PCM decode, so synthesis rejects (returns nil)
        // and the caller decodes. These are exactly the legacy `assertMatchesOracle`
        // slow-motion / half-ratio cases from before the conservative gate.
        // 0.5x slow-motion (source 600 over timeline 1200): half a peak per bucket.
        XCTAssertNil(synthesize(clips: [clip(id: "c0", timeline: 0..<1200, source: 0..<600)], totalFrames: 1200) { _ in self.sourcePeaks })
        XCTAssertEqual(
            NLECompositionWaveformSynthesizer.synthesizeResult(
                clips: [clip(id: "c0", timeline: 0..<1200, source: 0..<600)],
                timelineFPS: fps, timelineTotalFrames: 1200,
                sourcePeaks: { _ in self.sourcePeaks }
            ),
            .failure(.conservativeBucketsPresent)
        )
        // 30 -> 60 fps ratio (source span half the timeline span): also 0.5x.
        XCTAssertNil(synthesize(clips: [clip(id: "c0", timeline: 0..<600, source: 0..<300)], totalFrames: 600) { _ in self.sourcePeaks })
    }

    func testAnySlowMotionClipInCompositionRejectsWholeComposition() {
        // F6: waveform truth is all-or-nothing per composition. c0 is an exact 3x
        // speed-up but c1 is a 0.5x slow-down (source 200 -> timeline 400) whose
        // fractional edges cannot be reconstructed, so the *entire* composition
        // rejects to a decode rather than publish a partly-approximate waveform.
        let c0 = clip(id: "c0", timeline: 0..<200, source: 0..<600)
        let c1 = clip(id: "c1", timeline: 200..<600, source: 0..<200)
        XCTAssertNil(synthesize(clips: [c0, c1], totalFrames: 600) { _ in self.sourcePeaks })
    }

    // MARK: - C2 interval-max preserves a transient point-sampling would miss

    func testIntervalMaxCapturesTransientPointSamplingWouldMiss() {
        // A single-frame impulse at an EVEN source index inside a 2x speed-up.
        // Each output bucket maps to two source peaks; the bucket centers land on
        // odd source indices, so a point-sample of the center misses the even
        // impulse — the interval MAX must still capture it.
        let impulseIndex = 200
        let impulseSource = WaveformPeakResult(
            waveform: (0..<mediaFrames).map { $0 == impulseIndex ? Float(1.0) : Float(0.0) },
            duration: Double(mediaFrames) / 60.0,
            pointsPerSecond: 60
        )
        let c = clip(id: "c0", timeline: 0..<300, source: 0..<600)
        let synthesis = synthesize(clips: [c], totalFrames: 300) { _ in impulseSource }!
        // Bucket that maps to source [200,202): timeline frame ~100 -> output 100.
        let bucket = 100
        XCTAssertEqual(synthesis.waveform.waveform[bucket], 1.0, accuracy: 0.0001,
                       "interval max must capture the impulse")
        // Everything else stays silent.
        for index in 0..<synthesis.waveform.waveform.count where index != bucket {
            XCTAssertEqual(synthesis.waveform.waveform[index], 0.0, accuracy: 0.0001)
        }
    }

    // MARK: - C2 normalization parity (trim excludes the global max)

    func testTrimExcludingGlobalMaxRenormalizesLikeCompositionDecode() {
        // Source: moderate 0.5 in [0,500), a loud 1.0 spike in [500,600).
        let spikeSource = WaveformPeakResult(
            waveform: (0..<mediaFrames).map { $0 < 500 ? Float(0.5) : Float(1.0) },
            duration: Double(mediaFrames) / 60.0,
            pointsPerSecond: 60
        )
        // Trim to source [0,500): the 1.0 spike is excluded from the timeline.
        let c = clip(id: "c0", timeline: 0..<500, source: 0..<500)
        let synthesis = synthesize(clips: [c], totalFrames: 500) { _ in spikeSource }!
        // A real composition decode of just the trimmed audio sees max 0.5 and
        // normalizes it to 1.0 — the synthesized waveform must do the same.
        XCTAssertEqual(synthesis.waveform.waveform.max() ?? 0, 1.0, accuracy: 0.001)
        for sample in synthesis.waveform.waveform {
            XCTAssertLessThanOrEqual(sample, 1.0 + 0.0001)
            XCTAssertGreaterThanOrEqual(sample, -0.0001)
        }
    }

    // MARK: - Canonical 30-minute expectation at device 96 pps

    func testCanonical30MinuteSingleClipProduces172800PointsAt96pps() {
        // Device high-tier peak policy is 96 pps. A source extracted at 96 pps
        // over 30 minutes has 172 800 peaks; a full-span single clip over a
        // 30-minute timeline must reproduce exactly 172 800 output points — never
        // clamped to the old 96 000 display cap.
        let minutes = 30
        let seconds = minutes * 60
        let pps = 96
        let totalFrames = seconds * 60 // 60 fps timeline
        let source = WaveformPeakResult(
            waveform: [Float](repeating: 0.5, count: seconds * pps),
            duration: Double(seconds),
            pointsPerSecond: pps
        )
        let mediaFrames = totalFrames
        let c = AISSProjectMappedClip(
            id: "c0", order: 0, kind: .video, sourceURL: nil, displayName: "c0",
            timelineStartFrame: 0, timelineEndFrame: totalFrames,
            timelineStart: 0, timelineEnd: Double(seconds),
            sourceFrameCount: totalFrames, sourceDuration: Double(seconds),
            sourceStartFrame: 0, sourceEndFrame: totalFrames,
            sourceMediaFrameCount: mediaFrames, sourceMediaDuration: Double(seconds),
            fps: 60, sourceSize: CGSize(width: 100, height: 100),
            sourceInstanceID: "shared"
        )
        let synthesis = synthesize(clips: [c], totalFrames: totalFrames) { _ in source }!
        XCTAssertEqual(synthesis.outputPointsPerSecond, 96)
        XCTAssertEqual(synthesis.waveform.waveform.count, 172_800)
        XCTAssertEqual(synthesis.gapPointCount, 0)
    }

    // MARK: - C4 overlap fallback / missing / different-source / degenerate

    func testOverlappingClipsRejectToDecode() {
        let c0 = clip(id: "c0", timeline: 0..<400, source: 0..<400)
        let c1 = clip(id: "c1", timeline: 300..<600, source: 0..<300)
        XCTAssertEqual(
            NLECompositionWaveformSynthesizer.synthesizeResult(
                clips: [c0, c1], timelineFPS: fps, timelineTotalFrames: 600,
                sourcePeaks: { _ in self.sourcePeaks }
            ),
            .failure(.overlappingClips)
        )
    }

    func testMissingSourcePeaksAbortsSynthesis() {
        let c0 = clip(id: "c0", timeline: 0..<300, source: 0..<300)
        let c1 = clip(id: "c1", timeline: 300..<600, source: 300..<600)
        XCTAssertNil(synthesize(clips: [c0, c1], totalFrames: 600) { $0.id == "c1" ? nil : self.sourcePeaks })
    }

    func testDifferentSourcesAreNotCrossReused() {
        let quiet = WaveformPeakResult(waveform: Array(repeating: Float(0.20), count: mediaFrames), duration: 10, pointsPerSecond: 60)
        let loud = WaveformPeakResult(waveform: Array(repeating: Float(0.90), count: mediaFrames), duration: 10, pointsPerSecond: 60)
        let c0 = clip(id: "c0", timeline: 0..<300, source: 0..<300, instance: "inst_quiet")
        let c1 = clip(id: "c1", timeline: 300..<600, source: 0..<300, instance: "inst_loud")
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 600) { $0.id == "c0" ? quiet : loud }!
        // Normalized by global max 0.90: quiet region -> 0.20/0.90, loud -> 1.0.
        XCTAssertEqual(value(synthesis, atFraction: 0.1), 0.20 / 0.90, accuracy: 0.003)
        XCTAssertEqual(value(synthesis, atFraction: 0.9), 1.0, accuracy: 0.003)
    }

    func testEmptyOrDegenerateInputsReturnNil() {
        XCTAssertNil(synthesize(clips: [], totalFrames: 600) { _ in self.sourcePeaks })
        XCTAssertNil(synthesize(clips: [clip(id: "c0", timeline: 0..<0, source: 0..<0)], totalFrames: 0) { _ in self.sourcePeaks })
        // Empty source peaks -> abort (missing).
        XCTAssertNil(synthesize(clips: [clip(id: "c0", timeline: 0..<600, source: 0..<600)], totalFrames: 600) { _ in
            WaveformPeakResult(waveform: [], duration: 10)
        })
    }

    // MARK: - C3/C5 honest complexity + off-main at 30-min / 300 clips

    func testLargeCompositionHonestComplexityAndRunsOffMain() async {
        let clipCount = 300
        let framesPerClip = 360        // 108000 / 300 -> 30 minutes @60
        let totalFrames = clipCount * framesPerClip
        let smallSource = WaveformPeakResult(
            waveform: (0..<framesPerClip).map { $0 < framesPerClip / 2 ? Float(0.3) : Float(0.7) },
            duration: Double(framesPerClip) / 60.0,
            pointsPerSecond: 60
        )
        var clips: [AISSProjectMappedClip] = []
        clips.reserveCapacity(clipCount)
        for index in 0..<clipCount {
            clips.append(
                AISSProjectMappedClip(
                    id: "clip_\(index)", order: index, kind: .video, sourceURL: nil,
                    displayName: "clip_\(index)",
                    timelineStartFrame: index * framesPerClip,
                    timelineEndFrame: (index + 1) * framesPerClip,
                    timelineStart: Double(index * framesPerClip) / 60.0,
                    timelineEnd: Double((index + 1) * framesPerClip) / 60.0,
                    sourceFrameCount: framesPerClip, sourceDuration: Double(framesPerClip) / 60.0,
                    sourceStartFrame: 0, sourceEndFrame: framesPerClip,
                    sourceMediaFrameCount: framesPerClip, sourceMediaDuration: Double(framesPerClip) / 60.0,
                    fps: 60, sourceSize: CGSize(width: 100, height: 100),
                    sourceInstanceID: "shared_instance"
                )
            )
        }

        // Callback-actor probe: the sourcePeaks closure runs during synthesis, so
        // if it observes the main thread the heavy work ran on the main actor.
        // Run synthesis in a detached task (as production does) and assert the
        // closure never saw the main thread — a real off-main probe, not just the
        // self-referential complexity counter.
        let observedMain = MainThreadObservation()
        let startUptime = ProcessInfo.processInfo.systemUptime
        let synthesis = await Task.detached {
            NLECompositionWaveformSynthesizer.synthesize(
                clips: clips, timelineFPS: 60, timelineTotalFrames: totalFrames,
                sourcePeaks: { _ in
                    if Thread.isMainThread { observedMain.markMainThread() }
                    return smallSource
                }
            )
        }.value
        let wallSeconds = ProcessInfo.processInfo.systemUptime - startUptime

        let result = try! XCTUnwrap(synthesis)
        XCTAssertFalse(observedMain.sawMainThread, "synthesis must run off the main actor")
        XCTAssertEqual(result.reusedClipCount, clipCount)
        let points = result.waveform.waveform.count
        // Honest complexity: points + cursor advances (<= clips) + source-sample
        // reads. NOT a self-referential constant: source reads are measured.
        XCTAssertEqual(result.sortedClipCount, clipCount)
        XCTAssertGreaterThan(result.sourceSampleReads, 0)
        // Honest sweep bound: points (outer) + clip–bucket incidences (<= points +
        // clips) + cursor advances (<= clips) + source reads. Linear, NOT a
        // self-referential constant: the source reads and incidences are measured.
        XCTAssertLessThanOrEqual(
            result.complexitySteps,
            2 * points + 2 * clipCount + result.sourceSampleReads + 4
        )
        // Far below the quadratic product a per-point full clip re-scan would cost.
        XCTAssertLessThan(result.complexitySteps, points * clipCount)
        // Wall-clock probe: a linear pass over ~108k points completes fast; a
        // quadratic 108k×300 pass would not.
        XCTAssertLessThan(wallSeconds, 3.0, "synthesis wall time indicates non-linear work")
    }

    // MARK: - F7 bounded cancellation

    func testBoundedCancellationAbortsSynthesisImmediately() {
        // A cancelled reuse must not compute a 30-minute synthesis to completion.
        // With `isCancelled` already true, the loop aborts at its first bounded
        // check and returns `.cancelled` instead of a full result (F7).
        let source = WaveformPeakResult(
            waveform: [Float](repeating: 0.5, count: 172_800), duration: 1800, pointsPerSecond: 96
        )
        let c = AISSProjectMappedClip(
            id: "c0", order: 0, kind: .video, sourceURL: nil, displayName: "c0",
            timelineStartFrame: 0, timelineEndFrame: 108_000,
            timelineStart: 0, timelineEnd: 1800,
            sourceFrameCount: 108_000, sourceDuration: 1800,
            sourceStartFrame: 0, sourceEndFrame: 108_000,
            sourceMediaFrameCount: 108_000, sourceMediaDuration: 1800,
            fps: 60, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: "shared"
        )
        let result = NLECompositionWaveformSynthesizer.synthesizeResult(
            clips: [c], timelineFPS: 60, timelineTotalFrames: 108_000,
            isCancelled: { true },
            sourcePeaks: { _ in source }
        )
        XCTAssertEqual(result, .failure(.cancelled))
    }

    // MARK: - C5 feature-flag resolver (absent / 0 / 1 / invalid)

    func testFeatureFlagResolverDistinguishesAbsentZeroOneInvalid() {
        let absent = NLECompositionWaveformSynthesizer.resolveSourceReuseFlag(rawValue: nil)
        XCTAssertEqual(absent.source, .absentDefault)
        XCTAssertFalse(absent.effective)
        XCTAssertFalse(absent.isInvalidRaw)
        XCTAssertEqual(absent.statusDescription, "absent_default_off")

        let zero = NLECompositionWaveformSynthesizer.resolveSourceReuseFlag(rawValue: "0")
        XCTAssertEqual(zero.source, .environment)
        XCTAssertFalse(zero.effective)
        XCTAssertFalse(zero.isInvalidRaw)
        XCTAssertEqual(zero.statusDescription, "off")

        let one = NLECompositionWaveformSynthesizer.resolveSourceReuseFlag(rawValue: "1")
        XCTAssertEqual(one.source, .environment)
        XCTAssertTrue(one.effective)
        XCTAssertFalse(one.isInvalidRaw)
        XCTAssertEqual(one.statusDescription, "on")

        let invalid = NLECompositionWaveformSynthesizer.resolveSourceReuseFlag(rawValue: "banana")
        XCTAssertEqual(invalid.source, .environment)
        XCTAssertFalse(invalid.effective, "invalid raw defaults OFF")
        XCTAssertTrue(invalid.isInvalidRaw)
        XCTAssertEqual(invalid.statusDescription, "invalid_raw_default_off")
        XCTAssertEqual(invalid.rawValue, "banana")
    }

    func testSourceReuseFeatureGateDefaultsOff() {
        // Ships off until AISS_NLE_WAVEFORM_SOURCE_REUSE is explicitly enabled;
        // the 421 parallel-decode flag and serial fallback are untouched (C8).
        if getenv("AISS_NLE_WAVEFORM_SOURCE_REUSE") == nil {
            XCTAssertFalse(NLECompositionWaveformSynthesizer.isSourceReuseEnabled)
            XCTAssertEqual(NLECompositionWaveformSynthesizer.sourceReuseFlag.source, .absentDefault)
        }
    }

    // MARK: - F6 contiguous-cut coalescing (canonical owner 14-clip split)

    /// The canonical owner case: a single source split at 13 arbitrary frame
    /// boundaries into 14 contiguous timeline clips (same instance, source- and
    /// timeline-adjacent, 1:1 speed). Coalescing folds them back into the uncut
    /// source span, so every bucket lands on a whole source peak: 0 conservative,
    /// full-source point count, and `reusedClipCount == 14` (each original clip is
    /// still counted). Impulses at the internal cut boundaries survive exactly.
    func testContiguousArbitrary14ClipSplitCoalescesToExactFullSource() {
        // 600-peak source @60pps with loud impulses at several arbitrary indices.
        let impulseIndices: Set<Int> = [17, 113, 249, 400, 583]
        let source = WaveformPeakResult(
            waveform: (0..<600).map { impulseIndices.contains($0) ? Float(1.0) : Float(0.1) },
            duration: 10, pointsPerSecond: 60
        )
        // 13 arbitrary interior cut frames -> 14 contiguous clips over [0,600).
        let cuts = [17, 60, 113, 145, 200, 249, 300, 351, 400, 452, 500, 549, 583]
        var boundaries = [0] + cuts + [600]
        boundaries = Array(Set(boundaries)).sorted()
        var clips: [AISSProjectMappedClip] = []
        for index in 0..<(boundaries.count - 1) {
            let lo = boundaries[index]
            let hi = boundaries[index + 1]
            clips.append(clip(id: "split_\(index)", timeline: lo..<hi, source: lo..<hi))
        }
        XCTAssertEqual(clips.count, 14)
        let synthesis = synthesize(clips: clips, totalFrames: 600) { _ in source }!
        XCTAssertEqual(synthesis.conservativeBucketCount, 0, "contiguous split coalesces to exact full source")
        XCTAssertEqual(synthesis.reusedClipCount, 14, "every original split clip is counted")
        XCTAssertEqual(synthesis.outputPointsPerSecond, 60)
        XCTAssertEqual(synthesis.gapPointCount, 0)
        // The synthesized composition equals a full-source decode (normalized: the
        // impulses -> 1.0, the quiet floor -> 0.1). Every impulse survives.
        for impulse in impulseIndices {
            XCTAssertEqual(synthesis.waveform.waveform[impulse], 1.0, accuracy: 0.0001,
                           "impulse at internal-cut source index \(impulse) preserved")
        }
        assertMatchesOracle(clips, totalFrames: 600) { _ in source }
    }

    /// A contiguous split with an intervening gap does NOT fully coalesce (the gap
    /// breaks the run) but each contiguous sub-run still coalesces to whole-peak
    /// alignment, so it publishes with the gap silent and matches the oracle.
    func testContiguousSubRunsCoalesceAcrossAGapAndMatchOracle() {
        let source = WaveformPeakResult(
            waveform: (0..<600).map { $0 < 300 ? Float(0.4) : Float(0.8) },
            duration: 10, pointsPerSecond: 60
        )
        // [0,150)+[150,300) contiguous, gap [300,450), then [450,600) reads src[300,450).
        let clips = [
            clip(id: "a0", timeline: 0..<150, source: 0..<150),
            clip(id: "a1", timeline: 150..<300, source: 150..<300),
            clip(id: "b0", timeline: 450..<600, source: 300..<450)
        ]
        let synthesis = synthesize(clips: clips, totalFrames: 600) { _ in source }!
        XCTAssertEqual(synthesis.conservativeBucketCount, 0)
        XCTAssertEqual(synthesis.reusedClipCount, 3)
        XCTAssertGreaterThan(synthesis.gapPointCount, 0, "the [300,450) gap is silent")
        assertMatchesOracle(clips, totalFrames: 600) { _ in source }
    }

    func testAdjacentCutNoGapAndPureGapMatchOracleWithoutForcedPeak() {
        // Adjacent cut (no gap): c0 then c1 share the boundary frame exactly.
        let adjacent = [
            clip(id: "c0", timeline: 0..<300, source: 0..<300),
            clip(id: "c1", timeline: 300..<600, source: 300..<600)
        ]
        assertMatchesOracle(adjacent, totalFrames: 600) { _ in self.sourcePeaks }
        // Pure gap in the middle: buckets fully inside [300,600) must be silent 0
        // (no forced read of either neighbour) and counted as gaps.
        let gapped = [
            clip(id: "c0", timeline: 0..<300, source: 0..<300),
            clip(id: "c1", timeline: 600..<900, source: 300..<600)
        ]
        let synthesis = synthesize(clips: gapped, totalFrames: 900) { _ in self.sourcePeaks }!
        XCTAssertGreaterThan(synthesis.gapPointCount, 0)
        // A point squarely in the gap (timeline frame ~450 -> output 450 at 60 pps).
        XCTAssertEqual(synthesis.waveform.waveform[450], 0.0, accuracy: 0.0001)
        assertMatchesOracle(gapped, totalFrames: 900) { _ in self.sourcePeaks }
    }

    func testOneFrameClipContributesAndMatchesOracle() {
        // A single-frame clip surrounded by gaps: it must contribute exactly its
        // one-frame source interval and match the brute-force oracle.
        let oneFrame = clip(id: "cf", timeline: 100..<101, source: 200..<201)
        let synthesis = synthesize(clips: [oneFrame], totalFrames: 300) { _ in self.sourcePeaks }!
        XCTAssertEqual(synthesis.reusedClipCount, 1)
        assertMatchesOracle([oneFrame], totalFrames: 300) { _ in self.sourcePeaks }
    }

    func testFractionalSpeedRejectsWithNoPhantomSpike() {
        // A 1.5× time speed-up maps each output bucket onto 1.5 source peaks, so
        // odd buckets straddle a fractional source-peak boundary. Under F6 the
        // synthesizer must NOT publish an over-read (which could raise a phantom
        // spike where the real partial-PCM decode has none) — it rejects, and the
        // caller decodes. A loud source spike near a fractional edge therefore
        // never leaks into an adjacent quiet bucket as a phantom.
        let mediaFrames = 600
        // Single loud spike at index 301; everything else silent.
        let source = WaveformPeakResult(
            waveform: (0..<mediaFrames).map { $0 == 301 ? Float(1.0) : Float(0.0) },
            duration: Double(mediaFrames) / 60.0,   // 60 pps source
            pointsPerSecond: 60
        )
        // timeline span 200 frames reads source span 300 frames -> ratio 1.5.
        let totalFrames = 200
        let c = AISSProjectMappedClip(
            id: "c0", order: 0, kind: .video, sourceURL: nil, displayName: "c0",
            timelineStartFrame: 0, timelineEndFrame: totalFrames,
            timelineStart: 0, timelineEnd: Double(totalFrames) / 60.0,
            sourceFrameCount: 300, sourceDuration: 300.0 / 60.0,
            sourceStartFrame: 0, sourceEndFrame: 300,
            sourceMediaFrameCount: mediaFrames, sourceMediaDuration: Double(mediaFrames) / 60.0,
            fps: 60, sourceSize: CGSize(width: 100, height: 100),
            sourceInstanceID: "shared"
        )
        XCTAssertNil(
            synthesize(clips: [c], totalFrames: totalFrames, fps: 60) { _ in source },
            "fractional-speed edges must fall back to a decode, never publish an over-read"
        )
        XCTAssertEqual(
            NLECompositionWaveformSynthesizer.synthesizeResult(
                clips: [c], timelineFPS: 60, timelineTotalFrames: totalFrames,
                sourcePeaks: { _ in source }
            ),
            .failure(.conservativeBucketsPresent)
        )
    }

    // MARK: - P1-2 independent real-PCM decode oracle (NTSC, full count)

    private func fullSourceClip(totalFrames: Int, duration: TimeInterval, fps: Double) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: "c0", order: 0, kind: .video, sourceURL: nil, displayName: "c0",
            timelineStartFrame: 0, timelineEndFrame: totalFrames,
            timelineStart: 0, timelineEnd: duration,
            sourceFrameCount: totalFrames, sourceDuration: duration,
            sourceStartFrame: 0, sourceEndFrame: totalFrames,
            sourceMediaFrameCount: totalFrames, sourceMediaDuration: duration,
            fps: fps, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: "shared"
        )
    }

    /// Independent REAL-PCM decode oracle at production `waveformPointCount`
    /// (**ceil**) resolution: it buckets raw PCM directly on the output time grid
    /// (`[i/pps,(i+1)/pps)` max, final bucket clamped to `duration`), then
    /// global-max normalizes — exactly what a real `AudioWaveformExtractor` pass
    /// over the composition audio yields. It deliberately uses the ceil
    /// `waveformPointCount`, **not** the floored `WaveformPeaks.downsample` count
    /// which would silently drop the final partial bucket (the very masking P1-2
    /// removes). It shares only `waveformPointCount` with production and never
    /// remaps peaks, so it is a genuinely independent decode reference for the
    /// source-remap synthesis.
    private func realPCMDecodeCeil(
        _ pcm: [Float], sampleRate: Int, pointsPerSecond: Int, duration: TimeInterval
    ) -> WaveformPeakResult {
        let pointCount = AudioWaveformExtractor.waveformPointCount(
            duration: duration, pointsPerSecond: pointsPerSecond
        )
        var out = [Float](repeating: 0, count: pointCount)
        for i in 0..<pointCount {
            let t0 = Double(i) / Double(pointsPerSecond)
            var t1 = Double(i + 1) / Double(pointsPerSecond)
            if t1 > duration { t1 = duration }
            guard t1 > t0 else { continue }
            var lo = Int((t0 * Double(sampleRate)).rounded(.down))
            var hi = Int((t1 * Double(sampleRate)).rounded(.up))
            if lo < 0 { lo = 0 }
            if hi > pcm.count { hi = pcm.count }
            var peak: Float = 0
            var k = lo
            while k < hi { peak = max(peak, abs(pcm[k])); k += 1 }
            out[i] = peak
        }
        if let maxPeak = out.max(), maxPeak > 0.000001 {
            out = out.map { max(0, min(1, $0 / maxPeak)) }
        }
        return WaveformPeakResult(waveform: out, duration: duration, pointsPerSecond: pointsPerSecond)
    }

    /// A full-source 1:1 clip at each broadcast frame rate — including the
    /// 1000/1001 pulldowns and 96 pps device density — maps every source peak onto
    /// exactly one output bucket via the explicit-PPS time axis (0 conservative), so
    /// a loud impulse at source peak `P` lands at output index `P`, never
    /// floor-shifted (the old `peakCount / sourceMediaFrameCount` stretch would
    /// misplace it at 29.97 / 59.94). The source peaks are a REAL decode of
    /// independently-built PCM through the production `WaveformPeaks.downsample`,
    /// not fabricated peaks, and the whole composition is compared to the
    /// independent time-axis oracle over the FULL output count — every bucket
    /// including the final endpoint — with no `min()` truncation.
    func testExplicitPPSFrameRateMatrixMapsImpulseFromRealPCMOverFullCount() {
        let rates: [(String, Double)] = [
            ("23.976", 24000.0 / 1001.0), ("24", 24), ("25", 25),
            ("29.97", 30000.0 / 1001.0), ("30", 30), ("50", 50),
            ("59.94", 60000.0 / 1001.0), ("60", 60)
        ]
        let pps = 96
        let sampleRate = WaveformPeaks.sampleRate
        for (label, fps) in rates {
            let totalFrames = Int((5.0 * fps).rounded())              // ~5 s of frames
            let sourceDuration = FrameClockSync.time(for: totalFrames, fps: fps)
            let sampleCount = max(2, Int((sourceDuration * Double(sampleRate)).rounded()))
            // Real PCM: quiet floor with one loud impulse near mid-source.
            var pcm = [Float](repeating: 0.2, count: sampleCount)
            pcm[sampleCount / 2] = 1.0
            // Production decode of the source via `WaveformPeaks.downsample`, which
            // carries the explicit 96 pps density.
            let source = WaveformPeaks.downsample(
                pcm, sampleRate: sampleRate, pointsPerSecond: pps, duration: sourceDuration
            )
            XCTAssertEqual(source.pointsPerSecond, pps, "\(label): source carries explicit density")
            let clip = fullSourceClip(totalFrames: totalFrames, duration: sourceDuration, fps: fps)
            let synthesis = synthesize(clips: [clip], totalFrames: totalFrames, fps: fps) { _ in source }!
            XCTAssertEqual(synthesis.outputPointsPerSecond, pps, "\(label): output density = source 96 pps")
            XCTAssertEqual(synthesis.conservativeBucketCount, 0, "\(label): full-source 1:1 is whole-peak aligned")
            let outWave = synthesis.waveform.waveform
            // Full-count parity against the independent time-axis oracle — every
            // bucket incl. the final endpoint (a gap when the source's floored count
            // leaves the ceil-rounded last output bucket uncovered, resolved
            // identically by both), with NO `min()` masking.
            let oracle = referenceWaveform(
                clips: [clip], fps: fps, totalFrames: totalFrames,
                outputPointsPerSecond: pps
            ) { _ in source }
            XCTAssertEqual(outWave.count, oracle.count, "\(label): full output count incl final endpoint")
            for index in 0..<outWave.count {
                XCTAssertEqual(outWave[index], oracle[index], accuracy: 0.0005,
                               "\(label): bucket \(index) diverged from the independent oracle")
            }
            // The impulse maps to its exact source-peak index via the time axis.
            let sourceImpulseIndex = source.waveform.firstIndex(of: source.waveform.max() ?? 0)
            let outMax = outWave.max() ?? 0
            XCTAssertEqual(outMax, 1.0, accuracy: 0.0001, "\(label): impulse amplitude preserved")
            XCTAssertEqual(outWave.firstIndex(of: outMax), sourceImpulseIndex,
                           "\(label): impulse must land at its source index via time mapping")
        }
    }

    /// P1-2 independent NTSC composition-PCM parity, built entirely from **real 48 kHz
    /// PCM in the video-frame coordinate domain** — no fabricated per-bucket sample
    /// count, no "source frame index == peak index", no forced `sourceMediaFrameCount ==
    /// peakCount`. Two *distinct* 48 kHz source PCMs (each 1875 real NTSC video frames)
    /// are decoded independently through the production `WaveformPeaks.downsample`. The
    /// composition PCM is assembled by **rearranging the source audio-sample intervals in
    /// the sample/time domain** — a leading gap (silence), a trimmed slice of source B,
    /// then a reordered trimmed slice of source A — and decoded separately through the
    /// same reducer. That composition decode is the expected oracle; nothing copies the
    /// synthesizer's frame-ratio / floor-ceil / interval mapping. The synthesizer (fed
    /// only the two source peak arrays and video-frame clip coordinates) must match the
    /// oracle over the FULL count — every bucket including the final endpoint — with
    /// **no `min()` truncation**. Run at both NTSC pulldowns.
    ///
    /// The 625-frame unit is what makes this exact: at 48 kHz / 96 pps, `625 / fps`
    /// seconds is an integer number of both audio samples and output buckets for both
    /// `30000/1001` and `60000/1001` (proven independently below), so clip boundaries
    /// land on whole audio-sample AND whole output-bucket edges. Each source's global-max
    /// sample sits inside its used region, so the aggregate-peak synthesis and the real
    /// per-sample composition decode normalize identically and agree bucket-for-bucket
    /// (0 conservative) rather than approximately.
    func testNTSCIndependentCompositionPCMTrimReorderGapParityOverFullCount() {
        let pps = 96
        let sampleRate = 48_000                       // real audio sample rate
        let unitFrames = 625
        let sourceMediaFrames = unitFrames * 3        // 1875 real NTSC video frames
        let totalFrames = sourceMediaFrames
        // (label, fps, expected unitSamples at 48 kHz, expected unitBuckets at 96 pps).
        let cases: [(String, Double, Int, Int)] = [
            ("29.97", 30000.0 / 1001.0, 1_001_000, 2002),
            ("59.94", 60000.0 / 1001.0,   500_500, 1001)
        ]
        for (label, fps, expectedUnitSamples, expectedUnitBuckets) in cases {
            // Independent proof of the unit arithmetic (not read off the synthesizer):
            // 625 video frames is exactly `expectedUnitSamples` audio samples and exactly
            // `expectedUnitBuckets` output buckets — no rounding.
            let unitDuration = Double(unitFrames) / fps
            let unitSamplesExact = Double(sampleRate) * unitDuration
            let unitBucketsExact = Double(pps) * unitDuration
            XCTAssertEqual(unitSamplesExact, unitSamplesExact.rounded(),
                           "\(label): 48 kHz × (625/fps) is an exact integer sample count")
            XCTAssertEqual(unitBucketsExact, unitBucketsExact.rounded(),
                           "\(label): 96 pps × (625/fps) is an exact integer bucket count")
            XCTAssertEqual(Int(unitSamplesExact), expectedUnitSamples, "\(label): unit sample count")
            XCTAssertEqual(Int(unitBucketsExact), expectedUnitBuckets, "\(label): unit bucket count")
            let unitSamples = expectedUnitSamples
            let unitBuckets = expectedUnitBuckets
            let samplesPerBucket = sampleRate / pps
            XCTAssertEqual(samplesPerBucket, 500)
            XCTAssertEqual(unitSamples, unitBuckets * samplesPerBucket,
                           "\(label): unit samples partition into whole 500-sample buckets")

            let sourceSampleCount = unitSamples * 3
            let sourcePeakCount = unitBuckets * 3
            let sourceDuration = FrameClockSync.time(for: sourceMediaFrames, fps: fps)
            let duration = FrameClockSync.time(for: totalFrames, fps: fps)
            let expectedCount = AudioWaveformExtractor.waveformPointCount(
                duration: duration, pointsPerSecond: pps
            )
            XCTAssertEqual(expectedCount, sourcePeakCount,
                           "\(label): 3 whole 625-frame units → \(sourcePeakCount) whole buckets, clean full count")

            // Two DISTINCT real 48 kHz PCMs (1875 video frames each). Raw samples in
            // (0,1); each has a single global-max 1.0 placed *inside its used region* so
            // its independent `downsample` normalization matches the composition decode's.
            //   Source B used region = video frames [0, 625)     → samples [0, unitSamples)
            //   Source A used region = video frames [625, 1250)  → samples [unitSamples, 2·unitSamples)
            var pcmA = [Float](repeating: 0, count: sourceSampleCount)
            var pcmB = [Float](repeating: 0, count: sourceSampleCount)
            for i in 0..<sourceSampleCount {
                pcmA[i] = 0.1 + Float((i * 31 + 13) % 80) / 100.0     // 0.10…0.89
                pcmB[i] = 0.1 + Float((i * 17 + 41) % 70) / 100.0     // distinct 0.10…0.79
            }
            pcmA[unitSamples] = 1.0            // A global max, first sample of A's used region
            pcmB[0] = 1.0                      // B global max, first sample of B's used region

            let sourceA = WaveformPeaks.downsample(
                pcmA, sampleRate: sampleRate, pointsPerSecond: pps, duration: sourceDuration
            )
            let sourceB = WaveformPeaks.downsample(
                pcmB, sampleRate: sampleRate, pointsPerSecond: pps, duration: sourceDuration
            )
            XCTAssertEqual(sourceA.waveform.count, sourcePeakCount, "\(label): source A decoded at 96 pps")
            XCTAssertEqual(sourceB.waveform.count, sourcePeakCount, "\(label): source B decoded at 96 pps")
            XCTAssertEqual(sourceA.pointsPerSecond, pps)
            XCTAssertEqual(sourceB.pointsPerSecond, pps)

            // Independently assemble the composition PCM in the AUDIO-SAMPLE domain by
            // rearranging real source samples (nothing peak-based):
            //   U0 [frames 0..625)     → silence (gap)
            //   U1 [frames 625..1250)  → source B audio for frames [0, 625)        (reordered first)
            //   U2 [frames 1250..1875) → source A audio for frames [625, 1250)      (trim of A)
            var compositionPCM = [Float](repeating: 0, count: unitSamples)     // U0 silence
            compositionPCM += Array(pcmB[0..<unitSamples])                     // U1 = B frames [0,625)
            compositionPCM += Array(pcmA[unitSamples..<(2 * unitSamples)])     // U2 = A frames [625,1250)
            XCTAssertEqual(compositionPCM.count, sourceSampleCount)
            let compositionDecode = WaveformPeaks.downsample(
                compositionPCM, sampleRate: sampleRate, pointsPerSecond: pps, duration: duration
            )

            // The two timeline clips (reorder + trim), all coordinates in the VIDEO-FRAME
            // domain: real trimmed frame spans, real 1875-frame source media count, real
            // NTSC fps. Speed is 1 (625 timeline frames ← 625 source frames).
            func trimClip(
                id: String, instance: String,
                timeline: Range<Int>, sourceFrames: Range<Int>
            ) -> AISSProjectMappedClip {
                AISSProjectMappedClip(
                    id: id, order: 0, kind: .video, sourceURL: nil, displayName: id,
                    timelineStartFrame: timeline.lowerBound, timelineEndFrame: timeline.upperBound,
                    timelineStart: Double(timeline.lowerBound) / fps,
                    timelineEnd: Double(timeline.upperBound) / fps,
                    sourceFrameCount: sourceFrames.count,
                    sourceDuration: Double(sourceFrames.count) / fps,
                    sourceStartFrame: sourceFrames.lowerBound, sourceEndFrame: sourceFrames.upperBound,
                    sourceMediaFrameCount: sourceMediaFrames, sourceMediaDuration: sourceDuration,
                    fps: fps, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: instance
                )
            }
            let clipB = trimClip(id: "B", instance: "srcB",
                                 timeline: unitFrames..<(2 * unitFrames), sourceFrames: 0..<unitFrames)
            let clipA = trimClip(id: "A", instance: "srcA",
                                 timeline: (2 * unitFrames)..<(3 * unitFrames),
                                 sourceFrames: unitFrames..<(2 * unitFrames))

            let synthesis = synthesize(clips: [clipB, clipA], totalFrames: totalFrames, fps: fps) { clip in
                clip.sourceInstanceID == "srcA" ? sourceA : sourceB
            }
            guard let synthesis else {
                XCTFail("\(label): expected synthesis of the aligned trim/reorder/gap composition")
                continue
            }
            XCTAssertEqual(synthesis.outputPointsPerSecond, pps, "\(label): output density = source 96 pps")
            XCTAssertEqual(synthesis.conservativeBucketCount, 0,
                           "\(label): whole-bucket-aligned trim/reorder is exact, 0 conservative")
            XCTAssertEqual(synthesis.reusedClipCount, 2, "\(label): both source clips reused")
            XCTAssertEqual(synthesis.gapPointCount, unitBuckets, "\(label): the leading U0 gap contributes silence")
            // FULL-count parity — every bucket incl. the final endpoint, no min() truncation.
            XCTAssertEqual(synthesis.waveform.waveform.count, expectedCount,
                           "\(label): full output count, final endpoint included")
            XCTAssertEqual(compositionDecode.waveform.count, expectedCount,
                           "\(label): independent composition decode has the same full count")
            for index in 0..<expectedCount {
                XCTAssertEqual(
                    synthesis.waveform.waveform[index], compositionDecode.waveform[index], accuracy: 0.0005,
                    "\(label): bucket \(index) (incl final \(expectedCount - 1)) diverged from the independent composition-PCM decode"
                )
            }
            // Explicit final-endpoint and gap checks over the real decode.
            XCTAssertGreaterThan(synthesis.waveform.waveform[expectedCount - 1], 0.0,
                                 "\(label): final endpoint carries a real value, not a masked 0")
            XCTAssertEqual(synthesis.waveform.waveform[0], 0.0, accuracy: 0.0005,
                           "\(label): first (gap) bucket is silence in both")
        }
    }

    /// P1-2 speed clause, built from **real 48 kHz PCM in the video-frame domain** with
    /// an independent **time-stretch full-decode oracle**. A clip plays 1000 real source
    /// frames over a 625-frame timeline unit (speed 1.6), so the timeline→source map is a
    /// genuine per-sample resample. The composition audio the caller would decode is
    /// built by time-compressing the real source samples (`sourceSample = timelineSample ×
    /// 1.6`) and decoding through the production `WaveformPeaks.downsample` — the true
    /// fallback oracle. A whole-source-peak reuse cannot bit-match it: the source's loud
    /// impulse lives at source-peak index 800, but the time-stretch decode places its
    /// energy at output bucket 500 — a different bucket — so peak-domain parity is
    /// arithmetically impossible. The synthesizer must therefore DETERMINISTICALLY reject
    /// (`conservativeBucketsPresent`) so the caller decodes; it never masks or publishes
    /// an approximate sped-up waveform. Proven at both NTSC rates.
    func testNTSCFractionalSpeedClipRejectsToDecodeFallback() {
        let pps = 96
        let sampleRate = 48_000
        let unitFrames = 625
        let sourceMediaFrames = unitFrames * 3         // 1875 real video frames
        let clipSourceFrames = 1000                    // trim → speed 1000/625 = 1.6
        let speed = Double(clipSourceFrames) / Double(unitFrames)
        let impulseSample = 400_000                    // inside the used source region for both rates
        // (label, fps, unitSamples at 48 kHz, unitBuckets at 96 pps)
        let cases: [(String, Double, Int, Int)] = [
            ("29.97", 30000.0 / 1001.0, 1_001_000, 2002),
            ("59.94", 60000.0 / 1001.0,   500_500, 1001)
        ]
        for (label, fps, unitSamples, unitBuckets) in cases {
            let sourceSampleCount = unitSamples * 3
            let sourceDuration = FrameClockSync.time(for: sourceMediaFrames, fps: fps)
            // Real 48 kHz source PCM: quiet floor with one loud impulse.
            var pcmSource = [Float](repeating: 0.2, count: sourceSampleCount)
            pcmSource[impulseSample] = 1.0
            let source = WaveformPeaks.downsample(
                pcmSource, sampleRate: sampleRate, pointsPerSecond: pps, duration: sourceDuration
            )
            XCTAssertEqual(source.pointsPerSecond, pps, "\(label): source carries explicit 96 pps")
            let sourceArgmax = source.waveform.firstIndex(of: source.waveform.max() ?? 0)
            XCTAssertEqual(sourceArgmax, impulseSample / (sampleRate / pps),
                           "\(label): source impulse sits at source-peak index 800")

            // Independent time-stretch full-decode oracle: the composition audio the
            // caller decodes on the fallback path. Timeline sample s ← source sample
            // s × speed (1.6), then production downsample over the timeline duration.
            let timelineDuration = FrameClockSync.time(for: unitFrames, fps: fps)
            let timelineSampleCount = unitSamples          // 625 frames = one whole unit
            var compositionPCM = [Float](repeating: 0.2, count: timelineSampleCount)
            for s in 0..<timelineSampleCount {
                let srcIndex = Int(Double(s) * speed)
                if srcIndex < sourceSampleCount { compositionPCM[s] = pcmSource[srcIndex] }
            }
            let oracle = WaveformPeaks.downsample(
                compositionPCM, sampleRate: sampleRate, pointsPerSecond: pps, duration: timelineDuration
            )
            let expectedCount = AudioWaveformExtractor.waveformPointCount(
                duration: timelineDuration, pointsPerSecond: pps
            )
            XCTAssertEqual(expectedCount, unitBuckets, "\(label): whole 625-frame unit → \(unitBuckets) buckets")
            XCTAssertEqual(oracle.waveform.count, expectedCount, "\(label): full-count time-stretch decode oracle")
            let oracleArgmax = oracle.waveform.firstIndex(of: oracle.waveform.max() ?? 0)
            // Deterministic: the impulse (source sample 400 000) time-compresses to
            // composition sample 400 000 / 1.6 = 250 000 → output bucket 250 000 / 500 = 500.
            let expectedOracleBucket = 500
            XCTAssertEqual(oracleArgmax, expectedOracleBucket,
                           "\(label): the time-stretch decode places the impulse at output bucket 500")
            // Exact peak-domain parity is impossible: the decode's energy is at a
            // DIFFERENT output bucket than the source-peak identity index.
            XCTAssertNotEqual(oracleArgmax, sourceArgmax,
                              "\(label): a whole-source-peak reuse cannot reproduce the time-stretch decode")

            // Video-frame-domain fractional-speed clip: 1000 source frames over 625
            // timeline frames, real 1875-frame source media.
            let clip = AISSProjectMappedClip(
                id: "speed", order: 0, kind: .video, sourceURL: nil, displayName: "speed",
                timelineStartFrame: 0, timelineEndFrame: unitFrames,
                timelineStart: 0, timelineEnd: timelineDuration,
                sourceFrameCount: clipSourceFrames, sourceDuration: Double(clipSourceFrames) / fps,
                sourceStartFrame: 0, sourceEndFrame: clipSourceFrames,
                sourceMediaFrameCount: sourceMediaFrames, sourceMediaDuration: sourceDuration,
                fps: fps, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: "srcSpeed"
            )
            // Deterministic conservative rejection → the caller decodes the composition
            // (the oracle above), never a masked approximate sped-up waveform.
            let result = NLECompositionWaveformSynthesizer.synthesizeResult(
                clips: [clip], timelineFPS: fps, timelineTotalFrames: unitFrames
            ) { _ in source }
            XCTAssertEqual(result, .failure(.conservativeBucketsPresent),
                           "\(label): a fractional-speed clip deterministically rejects to a decode fallback")
        }
    }

    /// The counterpart: with a production-parity CEIL-count source at an NTSC
    /// duration whose `duration × 96` is FRACTIONAL, the final output bucket is a
    /// conservative over-read of the last source peak that cannot bit-exactly
    /// reproduce a real partial-PCM decode. The synthesizer REJECTS the whole
    /// composition (`conservativeBucketsPresent`) so the caller decodes — it never
    /// masks or publishes a wrong final partial endpoint.
    func testNTSCFractionalFinalBucketRejectsToDecodeFallbackNotMasked() {
        let sampleRate = WaveformPeaks.sampleRate
        let pps = 96
        let cases: [(String, Double, Int)] = [
            ("29.97", 30000.0 / 1001.0, 150),   // ≈ 5.005 s → 96 × 5.005 = 480.48 → ceil 481
            ("59.94", 60000.0 / 1001.0, 300)    // ≈ 5.005 s → same fractional tail
        ]
        for (label, fps, totalFrames) in cases {
            let duration = FrameClockSync.time(for: totalFrames, fps: fps)
            let expectedCount = AudioWaveformExtractor.waveformPointCount(
                duration: duration, pointsPerSecond: pps
            )
            XCTAssertGreaterThan(Double(expectedCount), duration * Double(pps),
                                 "\(label): fixture must exercise a fractional final bucket")
            let sampleCount = max(2, Int((duration * Double(sampleRate)).rounded()))
            var pcm = [Float](repeating: 0, count: sampleCount)
            for i in 0..<sampleCount {
                pcm[i] = Float((i * 41 + 7) % 100) / 100.0 * (i < sampleCount / 2 ? 0.6 : 1.0)
            }
            // Production-parity ceil-count source (matches AudioWaveformExtractor,
            // which sizes peaks by ceil `waveformPointCount`).
            let source = realPCMDecodeCeil(
                pcm, sampleRate: sampleRate, pointsPerSecond: pps, duration: duration
            )
            XCTAssertEqual(source.waveform.count, expectedCount, "\(label): source at production ceil count")
            let clip = fullSourceClip(totalFrames: totalFrames, duration: duration, fps: fps)
            let result = NLECompositionWaveformSynthesizer.synthesizeResult(
                clips: [clip], timelineFPS: fps, timelineTotalFrames: totalFrames
            ) { _ in source }
            XCTAssertEqual(result, .failure(.conservativeBucketsPresent),
                           "\(label): fractional final bucket rejects to a decode fallback, never a masked endpoint")
        }
    }

    // MARK: - F3/F4 real PCM decode fixture (strict aligned parity)

    func testAlignedReorderExactlyReconstructsRealPCMDecode() {
        // Strict-path evidence: for an aligned reorder (cut on a whole source-peak
        // boundary, no speed change) the synthesized composition waveform equals a
        // REAL decode of the reordered PCM — computed by the production
        // `WaveformPeaks.downsample` over the actually-rearranged samples, an
        // independent decode oracle, not the synthesizer. This is the honest
        // exact-reconstructible contract; unaligned edges are separately flagged
        // conservative (see the 96pps test).
        // Standard 60 fps timeline with a 60 pps source → 1 output bucket per
        // source peak per timeline frame (outputPPS == fps, no non-standard-fps
        // snapping), so an aligned reorder is exactly reconstructible.
        let seconds = 10
        let pps = 60
        let frames = seconds * pps                   // 600 (1 frame per peak)
        let sampleCount = 12000                       // decoupled from sampleRate
        let samplesPerFrame = sampleCount / frames    // 20
        var pcm = [Float](repeating: 0, count: sampleCount)
        for i in 0..<sampleCount {
            // Per-frame constant so each chunk's max is exactly the frame's value —
            // removes chunk-phase ambiguity and makes the aligned reorder
            // bit-comparable to a real decode.
            let frame = i / samplesPerFrame
            let base = Float((frame * 37) % 100) / 100.0
            let amp: Float = frame < frames / 2 ? 0.5 : 1.0  // second half louder
            pcm[i] = base * amp
        }
        let source = WaveformPeaks.downsample(
            pcm, sampleRate: WaveformPeaks.sampleRate, pointsPerSecond: pps, duration: Double(seconds)
        )
        XCTAssertEqual(source.waveform.count, frames)
        XCTAssertEqual(source.pointsPerSecond, pps)

        // Reorder: timeline first half plays source second half and vice versa.
        let c0 = AISSProjectMappedClip(
            id: "c0", order: 0, kind: .video, sourceURL: nil, displayName: "c0",
            timelineStartFrame: 0, timelineEndFrame: 300,
            timelineStart: 0, timelineEnd: 5, sourceFrameCount: 300, sourceDuration: 5,
            sourceStartFrame: 300, sourceEndFrame: 600,
            sourceMediaFrameCount: frames, sourceMediaDuration: Double(seconds),
            fps: 60, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: "shared"
        )
        let c1 = AISSProjectMappedClip(
            id: "c1", order: 1, kind: .video, sourceURL: nil, displayName: "c1",
            timelineStartFrame: 300, timelineEndFrame: 600,
            timelineStart: 5, timelineEnd: 10, sourceFrameCount: 300, sourceDuration: 5,
            sourceStartFrame: 0, sourceEndFrame: 300,
            sourceMediaFrameCount: frames, sourceMediaDuration: Double(seconds),
            fps: 60, sourceSize: CGSize(width: 100, height: 100), sourceInstanceID: "shared"
        )
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 600, fps: 60) { _ in source }!
        XCTAssertEqual(synthesis.conservativeBucketCount, 0, "aligned reorder is exact-reconstructible")
        XCTAssertEqual(synthesis.outputPointsPerSecond, 60)

        // Real decode of the actually-rearranged PCM.
        func frameSlice(_ range: Range<Int>) -> [Float] {
            Array(pcm[(range.lowerBound * samplesPerFrame)..<(range.upperBound * samplesPerFrame)])
        }
        let compositionPCM = frameSlice(300..<600) + frameSlice(0..<300)
        let realDecode = WaveformPeaks.downsample(
            compositionPCM, sampleRate: WaveformPeaks.sampleRate, pointsPerSecond: pps, duration: Double(seconds)
        )
        XCTAssertEqual(synthesis.waveform.waveform.count, realDecode.waveform.count)
        for index in 0..<realDecode.waveform.count {
            XCTAssertEqual(
                synthesis.waveform.waveform[index],
                realDecode.waveform[index],
                accuracy: 0.01,
                "aligned synthesis must equal the real PCM composition decode at \(index)"
            )
        }
    }

    // MARK: - F5 explicit source PPS metadata (no round-inference)

    func testExplicitSourcePointsPerSecondOverridesRoundInference() {
        // One 60 fps frame extracted at 96 pps -> ceil(96/60) = 2 peaks. Inferring
        // round(peakCount / duration) = round(2 / (1/60)) = 120 pps is WRONG; the
        // carried metadata (96) must win. Exercised through the pure density
        // resolver so it isolates the F5 rule from the conservative-bucket gate.
        let frameDuration = 1.0 / 60.0
        XCTAssertEqual(
            NLECompositionWaveformSynthesizer.resolvedOutputPointsPerSecondForTesting(
                explicitPointsPerSecond: 96, peakCount: 2, sourceDuration: frameDuration
            ),
            96, "carried source pps must override inference"
        )
        XCTAssertEqual(
            NLECompositionWaveformSynthesizer.resolvedOutputPointsPerSecondForTesting(
                explicitPointsPerSecond: nil, peakCount: 2, sourceDuration: frameDuration
            ),
            120, "legacy inference reproduces the documented ceil-rounding error"
        )
    }
}

/// Thread-safe latch for the off-main callback probe.
private final class MainThreadObservation: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var sawMainThread: Bool {
        lock.lock(); defer { lock.unlock() }
        return value
    }
    func markMainThread() {
        lock.lock(); value = true; lock.unlock()
    }
}
