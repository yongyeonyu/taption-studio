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

    /// A deliberately simple, independently-written interval reference: for each
    /// output bucket it linearly finds the covering clip by center frame, maps
    /// the bucket's half-open timeline interval to a source peak interval by the
    /// clip's span ratio and media density, takes the MAX over that interval, and
    /// finally normalizes by the global max. It shares only the `FrameClockSync`
    /// clock with production (so both agree on frame↔time), never the synthesis
    /// reducer, so agreement is real evidence rather than a tautology.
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
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        var output = [Float](repeating: 0, count: pointCount)
        let lastFrame = totalFrames - 1
        for i in 0..<pointCount {
            let t0 = Double(i) / Double(outputPointsPerSecond)
            var t1 = Double(i + 1) / Double(outputPointsPerSecond)
            if t1 > duration { t1 = duration }
            let center = (t0 + t1) / 2
            var fc = FrameClockSync.frame(for: center, fps: normalizedFPS, mode: .nearest)
            if fc > lastFrame { fc = lastFrame }
            if fc < 0 { fc = 0 }
            guard let clip = videoClips.first(where: {
                fc >= $0.timelineStartFrame && fc < $0.timelineEndFrame
            }) else { continue }
            let peaks = sources(clip).waveform
            guard !peaks.isEmpty, clip.sourceMediaFrameCount > 0 else { continue }
            let ratio = Double(clip.sourceEndFrame - clip.sourceStartFrame)
                / Double(clip.timelineEndFrame - clip.timelineStartFrame)
            let clipStart = Double(clip.timelineStartFrame)
            let clipEnd = Double(clip.timelineEndFrame)
            var tlLo = t0 * normalizedFPS
            var tlHi = t1 * normalizedFPS
            if tlLo < clipStart { tlLo = clipStart }
            if tlHi > clipEnd { tlHi = clipEnd }
            if tlHi < tlLo { tlHi = tlLo }
            let scale = Double(peaks.count) / Double(clip.sourceMediaFrameCount)
            let srcLo = (Double(clip.sourceStartFrame) + (tlLo - clipStart) * ratio) * scale
            let srcHi = (Double(clip.sourceStartFrame) + (tlHi - clipStart) * ratio) * scale
            var lo = Int(srcLo.rounded(.down))
            var hi = Int(srcHi.rounded(.up))
            if lo < 0 { lo = 0 }
            if hi > peaks.count { hi = peaks.count }
            if hi <= lo { hi = min(peaks.count, lo + 1) }
            if lo >= peaks.count { lo = peaks.count - 1; hi = peaks.count }
            var maxValue: Float = 0
            var k = lo
            while k < hi {
                if peaks[k] > maxValue { maxValue = peaks[k] }
                k += 1
            }
            output[i] = min(1, max(0, maxValue))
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
        XCTAssertLessThanOrEqual(
            result.complexitySteps,
            points + clipCount + result.sourceSampleReads + 4
        )
        // Far below the quadratic product a per-point clip re-scan would cost.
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
