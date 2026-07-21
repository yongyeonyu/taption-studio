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
        WaveformPeakResult(
            waveform: (0..<mediaFrames).map { $0 < mediaFrames / 2 ? Float(0.25) : Float(0.75) },
            duration: Double(mediaFrames) / 60.0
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

    /// Independent brute-force interval oracle (F4). For each output bucket it
    /// scans **every** clip (an obvious `O(points × clips)` double loop — the
    /// opposite of production's single monotonic cursor), computes the half-open
    /// timeline intersection of the bucket with each clip, and — for every clip
    /// that genuinely overlaps — maps that sub-interval to a half-open source-peak
    /// interval and takes its max. The bucket value is the max across all
    /// contributing clips (uncovered timeline contributes 0). A zero-width
    /// intersection is never read. It deliberately does NOT copy the center-frame
    /// selection/clamp production used to use — a bucket straddling a cut / gap
    /// therefore aggregates *both* neighbours here, so the oracle catches a
    /// boundary drop instead of blessing it. It shares only `FrameClockSync` /
    /// `waveformPointCount` (frame↔time + point count) with production.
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
        var output = [Float](repeating: 0, count: pointCount)
        let totalFramesDouble = Double(totalFrames)
        for i in 0..<pointCount {
            let t0 = Double(i) / Double(outputPointsPerSecond)
            var t1 = Double(i + 1) / Double(outputPointsPerSecond)
            if t1 > duration { t1 = duration }
            var tlLo = t0 * normalizedFPS
            var tlHi = t1 * normalizedFPS
            if tlLo < 0 { tlLo = 0 }
            if tlHi > totalFramesDouble { tlHi = totalFramesDouble }
            guard tlHi > tlLo else { continue }

            var maxValue: Float = 0
            var covered = false
            for clip in videoClips {  // brute force: scan every clip, no cursor
                let peaks = sources(clip).waveform
                guard !peaks.isEmpty, clip.sourceMediaFrameCount > 0 else { continue }
                let clipStart = Double(clip.timelineStartFrame)
                let clipEnd = Double(clip.timelineEndFrame)
                let interLo = max(tlLo, clipStart)
                let interHi = min(tlHi, clipEnd)
                guard interHi > interLo else { continue }
                let ratio = Double(clip.sourceEndFrame - clip.sourceStartFrame)
                    / Double(clip.timelineEndFrame - clip.timelineStartFrame)
                let scale = Double(peaks.count) / Double(clip.sourceMediaFrameCount)
                // Snap near-integer edges to whole peaks (shared numerical
                // convention with production, like the FrameClockSync clock), so a
                // float hair below an exact boundary does not read an extra peak.
                func snap(_ x: Double) -> Double {
                    let n = x.rounded()
                    return abs(x - n) <= 0.000_001 ? n : x
                }
                let srcLo = snap((Double(clip.sourceStartFrame) + (interLo - clipStart) * ratio) * scale)
                let srcHi = snap((Double(clip.sourceStartFrame) + (interHi - clipStart) * ratio) * scale)
                var lo = Int(srcLo.rounded(.down))
                var hi = Int(srcHi.rounded(.up))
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

    func testFPSAndSpeedRatioVariantsMatchOracle() {
        // 2x speed-up (source 600 over timeline 300)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<300, source: 0..<600)], totalFrames: 300) { _ in self.sourcePeaks }
        // 0.5x slow-motion (source 600 over timeline 1200)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<1200, source: 0..<600)], totalFrames: 1200) { _ in self.sourcePeaks }
        // 30 -> 60 fps ratio (source span half the timeline span)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<600, source: 0..<300)], totalFrames: 600) { _ in self.sourcePeaks }
        // 60 -> 30 fps ratio (source span double the timeline span)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<300, source: 0..<600)], totalFrames: 300) { _ in self.sourcePeaks }
        // 59.94 (60000/1001) non-integer timeline fps
        assertMatchesOracle([clip(id: "c0", timeline: 0..<600, source: 0..<600)], totalFrames: 600, fps: 60000.0 / 1001.0) { _ in self.sourcePeaks }
        // 29.97 -> 59.94 (30000/1001 timeline with a 0.5 span ratio)
        assertMatchesOracle([clip(id: "c0", timeline: 0..<600, source: 0..<300)], totalFrames: 600, fps: 30000.0 / 1001.0) { _ in self.sourcePeaks }
    }

    func testSpeedUpAndSpeedDownClipsInOneCompositionMatchOracle() {
        // reverse ratio in one composition: c0 sped up (source 600 -> timeline
        // 200), c1 slowed down (source 200 -> timeline 400). Both directions.
        let c0 = clip(id: "c0", timeline: 0..<200, source: 0..<600)
        let c1 = clip(id: "c1", timeline: 200..<600, source: 0..<200)
        assertMatchesOracle([c0, c1], totalFrames: 600) { _ in self.sourcePeaks }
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
            duration: Double(mediaFrames) / 60.0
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
            duration: Double(mediaFrames) / 60.0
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
            duration: Double(seconds)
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
        let quiet = WaveformPeakResult(waveform: Array(repeating: Float(0.20), count: mediaFrames), duration: 10)
        let loud = WaveformPeakResult(waveform: Array(repeating: Float(0.90), count: mediaFrames), duration: 10)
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
            duration: Double(framesPerClip) / 60.0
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

    // MARK: - F3/F4 boundary sweep: straddling buckets aggregate every clip

    /// A shared source (`pointsPerSecond` 40 → 1.5-frame buckets over a 60 fps
    /// timeline) whose only loud sample sits in clip A's edge, while the bucket
    /// CENTER lands in clip B. The old nearest-center selection would report clip
    /// B's quiet value and DROP clip A's louder edge; the interval sweep must
    /// aggregate both and keep the loud edge. Also proves oracle agreement.
    func testBucketStraddlingCutAggregatesBothAdjacentClipsNotJustCenter() {
        // 10-peak source: index 4 loud (clip A's last frame), everything else quiet.
        let shared = WaveformPeakResult(
            waveform: (0..<10).map { $0 == 4 ? Float(0.9) : Float(0.1) },
            duration: 10.0 / 40.0,
            pointsPerSecond: 40
        )
        let c0 = clip(id: "c0", timeline: 0..<5, source: 0..<5, mediaFrames: 10)
        let c1 = clip(id: "c1", timeline: 5..<10, source: 5..<10, mediaFrames: 10)
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 10) { _ in shared }!
        XCTAssertEqual(synthesis.outputPointsPerSecond, 40, "carried source density drives output pps")
        // Bucket 3 covers timeline frames [4.5, 6.0): center frame 5 -> clip B, but
        // clip A's [4.5,5) holds the loud peak (index 4). Sweep keeps the loud edge.
        XCTAssertGreaterThan(
            synthesis.waveform.waveform[3], 0.5,
            "straddling bucket must aggregate clip A's louder edge, not point-sample clip B's center"
        )
        assertMatchesOracle([c0, c1], totalFrames: 10) { _ in shared }
    }

    /// Two impulses — one on the previous clip's trailing edge, one on the next
    /// clip's leading edge — that both fall inside a single straddling bucket must
    /// both be captured (the bucket max reflects both source intervals).
    func testPreviousAndNextClipImpulsesInOneBucketAreBothCaptured() {
        // Loud at index 4 (clip A trailing edge) AND index 5 (clip B leading edge).
        let shared = WaveformPeakResult(
            waveform: (0..<10).map { ($0 == 4 || $0 == 5) ? Float(1.0) : Float(0.0) },
            duration: 10.0 / 40.0,
            pointsPerSecond: 40
        )
        let c0 = clip(id: "c0", timeline: 0..<5, source: 0..<5, mediaFrames: 10)
        let c1 = clip(id: "c1", timeline: 5..<10, source: 5..<10, mediaFrames: 10)
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 10) { _ in shared }!
        // Bucket 3 = [4.5,6.0) intersects clip A [4.5,5)->peak 4 and clip B
        // [5,6)->peak 5; both impulses land in the same bucket.
        XCTAssertEqual(synthesis.waveform.waveform[3], 1.0, accuracy: 0.0001)
        assertMatchesOracle([c0, c1], totalFrames: 10) { _ in shared }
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

    func testUnalignedFractionalSpeedBoundaryFlagsConservativeAndMatchesOracle() {
        // A 1.5× time speed-up maps each output bucket onto 1.5 source peaks, so
        // odd buckets straddle a fractional source-peak boundary — genuinely
        // unaligned. (Integer speeds and equal-pps no-speed clips stay 1:1
        // aligned, which is why the 96pps single-clip case is exact.) The
        // synthesizer must (a) still match the independent oracle and (b) flag the
        // fractional-edge buckets conservative rather than claim exact parity.
        let mediaFrames = 600
        let source = WaveformPeakResult(
            waveform: (0..<mediaFrames).map { Float(($0 % 7)) / 7.0 },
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
        let synthesis = synthesize(clips: [c], totalFrames: totalFrames, fps: 60) { _ in source }!
        XCTAssertEqual(synthesis.outputPointsPerSecond, 60)
        XCTAssertGreaterThan(
            synthesis.conservativeBucketCount, 0,
            "fractional-speed edges must be flagged conservative, not exact"
        )
        assertMatchesOracle([c], totalFrames: totalFrames, fps: 60) { _ in source }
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
        // carried metadata (96) must win.
        let frameDuration = 1.0 / 60.0
        let withMetadata = WaveformPeakResult(
            waveform: [0.5, 0.5], duration: frameDuration, pointsPerSecond: 96
        )
        let c = clip(id: "c0", timeline: 0..<1, source: 0..<1, mediaFrames: 1)
        let synthesis = synthesize(clips: [c], totalFrames: 1) { _ in withMetadata }!
        XCTAssertEqual(synthesis.outputPointsPerSecond, 96, "carried source pps must override inference")

        // Legacy source with no carried density falls back to the (here wrong-ish)
        // inference, documenting exactly why the metadata is required.
        let legacy = WaveformPeakResult(waveform: [0.5, 0.5], duration: frameDuration)
        let legacySynthesis = synthesize(clips: [c], totalFrames: 1) { _ in legacy }!
        XCTAssertEqual(legacySynthesis.outputPointsPerSecond, 120, "legacy inference reproduces the documented error")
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
