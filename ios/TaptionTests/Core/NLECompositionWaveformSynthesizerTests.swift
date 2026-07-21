import XCTest
import CoreGraphics
@testable import Taption

/// C4/C5/C8: source→timeline peak synthesis parity over cut / gap / trim /
/// reorder, different-source isolation, and the default-off feature gate.
final class NLECompositionWaveformSynthesizerTests: XCTestCase {

    private let fps = 60.0
    private let mediaFrames = 600
    /// Source peaks: first half quiet (0.25), second half loud (0.75); count
    /// equals the media frame count so source frame N maps to peak index N.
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
        instance: String = "instance_a"
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: 0,
            kind: .video,
            sourceURL: nil,
            displayName: id,
            timelineStartFrame: timeline.lowerBound,
            timelineEndFrame: timeline.upperBound,
            timelineStart: Double(timeline.lowerBound) / fps,
            timelineEnd: Double(timeline.upperBound) / fps,
            sourceFrameCount: source.count,
            sourceDuration: Double(source.count) / fps,
            sourceStartFrame: source.lowerBound,
            sourceEndFrame: source.upperBound,
            sourceMediaFrameCount: mediaFrames,
            sourceMediaDuration: Double(mediaFrames) / fps,
            fps: fps,
            sourceSize: CGSize(width: 100, height: 100),
            sourceInstanceID: instance
        )
    }

    private func synthesize(
        clips: [AISSProjectMappedClip],
        totalFrames: Int,
        peaks: (AISSProjectMappedClip) -> WaveformPeakResult?
    ) -> NLECompositionWaveformSynthesizer.Synthesis? {
        NLECompositionWaveformSynthesizer.synthesize(
            clips: clips,
            timelineFPS: fps,
            timelineTotalFrames: totalFrames,
            sourcePeaks: peaks
        )
    }

    private func value(_ synthesis: NLECompositionWaveformSynthesizer.Synthesis, atFraction f: Double) -> Float {
        let peaks = synthesis.waveform.waveform
        let index = min(peaks.count - 1, max(0, Int(f * Double(peaks.count))))
        return peaks[index]
    }

    func testSingleClipFullSourceCoversWholeTimeline() {
        let c = clip(id: "c0", timeline: 0..<600, source: 0..<600)
        let synthesis = synthesize(clips: [c], totalFrames: 600) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.reusedClipCount, 1)
        // Endpoint gap 0 (C3): the final sample instant is clamped back into the
        // last real frame, so a full-span clip has no artificial trailing gap.
        XCTAssertEqual(result.gapPointCount, 0)
        // Duration follows the timeline (10s), peaks ramp quiet -> loud.
        XCTAssertEqual(result.waveform.duration, 10, accuracy: 0.01)
        XCTAssertEqual(value(result, atFraction: 0.1), 0.25, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.9), 0.75, accuracy: 0.001)
    }

    func testTrimShiftsSourceStartWithoutRescaling() {
        // Timeline [0,300) reads source [300,600) -> entirely loud.
        let c = clip(id: "c0", timeline: 0..<300, source: 300..<600)
        let synthesis = synthesize(clips: [c], totalFrames: 300) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.waveform.duration, 5, accuracy: 0.01)
        XCTAssertEqual(value(result, atFraction: 0.05), 0.75, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.5), 0.75, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.95), 0.75, accuracy: 0.001)
    }

    func testCutAndGapSilencesTheGapAndMapsBothClips() {
        // c0 timeline[0,300)<-source[0,300) quiet; gap [300,600); c1
        // timeline[600,900)<-source[300,600) loud.
        let c0 = clip(id: "c0", timeline: 0..<300, source: 0..<300)
        let c1 = clip(id: "c1", timeline: 600..<900, source: 300..<600)
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 900) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.reusedClipCount, 2)
        XCTAssertGreaterThan(result.gapPointCount, 0)
        XCTAssertEqual(value(result, atFraction: 0.15), 0.25, accuracy: 0.001) // clip0 quiet
        XCTAssertEqual(value(result, atFraction: 0.5), 0.0, accuracy: 0.001)   // gap
        XCTAssertEqual(value(result, atFraction: 0.85), 0.75, accuracy: 0.001) // clip1 loud
    }

    func testReorderPlacesLaterSourceRangeFirst() {
        // c0 timeline[0,300)<-source[300,600) loud; c1 timeline[300,600)<-source[0,300) quiet.
        let c0 = clip(id: "c0", timeline: 0..<300, source: 300..<600)
        let c1 = clip(id: "c1", timeline: 300..<600, source: 0..<300)
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 600) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(value(result, atFraction: 0.1), 0.75, accuracy: 0.001) // early = late source
        XCTAssertEqual(value(result, atFraction: 0.9), 0.25, accuracy: 0.001) // late = early source
    }

    func testMissingSourcePeaksAbortsSynthesis() {
        let c0 = clip(id: "c0", timeline: 0..<300, source: 0..<300)
        let c1 = clip(id: "c1", timeline: 300..<600, source: 300..<600)
        // Provider is missing c1's source -> whole synthesis aborts (nil), so the
        // caller decodes rather than presenting an incomplete waveform.
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 600) { clip in
            clip.id == "c1" ? nil : sourcePeaks
        }
        XCTAssertNil(synthesis)
    }

    func testDifferentSourcesAreNotCrossReused() {
        // Each clip reads its OWN source; a wrong source is never substituted.
        let quietSource = WaveformPeakResult(
            waveform: Array(repeating: Float(0.20), count: mediaFrames),
            duration: Double(mediaFrames) / 60.0
        )
        let loudSource = WaveformPeakResult(
            waveform: Array(repeating: Float(0.90), count: mediaFrames),
            duration: Double(mediaFrames) / 60.0
        )
        let c0 = clip(id: "c0", timeline: 0..<300, source: 0..<300, instance: "inst_quiet")
        let c1 = clip(id: "c1", timeline: 300..<600, source: 0..<300, instance: "inst_loud")
        let synthesis = synthesize(clips: [c0, c1], totalFrames: 600) { clip in
            clip.id == "c0" ? quietSource : loudSource
        }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(value(result, atFraction: 0.1), 0.20, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.9), 0.90, accuracy: 0.001)
    }

    func testEmptyOrDegenerateInputsReturnNil() {
        XCTAssertNil(synthesize(clips: [], totalFrames: 600) { _ in sourcePeaks })
        let zeroSpan = clip(id: "c0", timeline: 0..<0, source: 0..<0)
        XCTAssertNil(synthesize(clips: [zeroSpan], totalFrames: 0) { _ in sourcePeaks })
    }

    // MARK: - C3 rational (ratio) mapping: fps / scaled-duration exactness

    func testScaled2xSpeedMapsFullSourceAcrossShorterTimeline() {
        // A 2× speed clip: the whole 600-frame source (10s @60) is placed on a
        // 300-frame (5s) timeline span. A raw 1:1 frame offset would read source
        // frame == timeline frame (still quiet at the tail); the rational ratio
        // maps timeline fraction f -> source frame f*600, so the quiet->loud
        // transition lands at timeline fraction 0.5, not 1.0.
        let c = clip(id: "c0", timeline: 0..<300, source: 0..<600)
        let synthesis = synthesize(clips: [c], totalFrames: 300) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.gapPointCount, 0)
        XCTAssertEqual(value(result, atFraction: 0.1), 0.25, accuracy: 0.001) // early = early source
        XCTAssertEqual(value(result, atFraction: 0.35), 0.25, accuracy: 0.001) // still first half of source
        XCTAssertEqual(value(result, atFraction: 0.65), 0.75, accuracy: 0.001) // past source midpoint
        XCTAssertEqual(value(result, atFraction: 0.9), 0.75, accuracy: 0.001)
    }

    func testScaledSlowMotionStretchesSourceAcrossLongerTimeline() {
        // 0.5× speed: the 600-frame source is stretched over a 1200-frame (20s)
        // timeline span. The transition (source frame 300) now lands at timeline
        // fraction 0.5 of the longer span.
        let c = clip(id: "c0", timeline: 0..<1200, source: 0..<600)
        let synthesis = synthesize(clips: [c], totalFrames: 1200) { _ in sourcePeaks }
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.waveform.duration, 20, accuracy: 0.01)
        XCTAssertEqual(value(result, atFraction: 0.25), 0.25, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.75), 0.75, accuracy: 0.001)
    }

    func testNonIntegerFPS60000Over1001MapsFullCoverageWithoutGap() {
        // 59.94 fps (60000/1001) must not degenerate the frame<->time round trip
        // or open an endpoint gap.
        let ndf = 60000.0 / 1001.0
        let c = clip(id: "c0", timeline: 0..<600, source: 0..<600)
        let synthesis = NLECompositionWaveformSynthesizer.synthesize(
            clips: [c],
            timelineFPS: ndf,
            timelineTotalFrames: 600,
            sourcePeaks: { _ in sourcePeaks }
        )
        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.reusedClipCount, 1)
        XCTAssertEqual(result.gapPointCount, 0)
        XCTAssertEqual(value(result, atFraction: 0.1), 0.25, accuracy: 0.001)
        XCTAssertEqual(value(result, atFraction: 0.9), 0.75, accuracy: 0.001)
    }

    // MARK: - C4 overlap fallback

    func testOverlappingClipsFallBackToDecode() {
        // Two video spans overlap on the timeline (300 < 400); a source resample
        // cannot reproduce a real two-source mix, so synthesis rejects and the
        // caller decodes the composition.
        let c0 = clip(id: "c0", timeline: 0..<400, source: 0..<400)
        let c1 = clip(id: "c1", timeline: 300..<600, source: 0..<300)
        let result = NLECompositionWaveformSynthesizer.synthesizeResult(
            clips: [c0, c1],
            timelineFPS: fps,
            timelineTotalFrames: 600,
            sourcePeaks: { _ in sourcePeaks }
        )
        XCTAssertEqual(result, .failure(.overlappingClips))
        XCTAssertNil(synthesize(clips: [c0, c1], totalFrames: 600) { _ in sourcePeaks })
    }

    // MARK: - C5 off-main + O(points + clips) bound at 30-min / 300 clips

    func testLargeCompositionStaysWithinPointsPlusClipsBoundOffMain() async {
        // 300 contiguous clips over a 30-minute (108000 frame @60) timeline.
        // Each clip reuses one small resident source peaks buffer.
        let clipCount = 300
        let framesPerClip = 360 // 108000 / 300 -> exactly 30 minutes @60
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
                    id: "clip_\(index)",
                    order: index,
                    kind: .video,
                    sourceURL: nil,
                    displayName: "clip_\(index)",
                    timelineStartFrame: index * framesPerClip,
                    timelineEndFrame: (index + 1) * framesPerClip,
                    timelineStart: Double(index * framesPerClip) / 60.0,
                    timelineEnd: Double((index + 1) * framesPerClip) / 60.0,
                    sourceFrameCount: framesPerClip,
                    sourceDuration: Double(framesPerClip) / 60.0,
                    sourceStartFrame: 0,
                    sourceEndFrame: framesPerClip,
                    sourceMediaFrameCount: framesPerClip,
                    sourceMediaDuration: Double(framesPerClip) / 60.0,
                    fps: 60,
                    sourceSize: CGSize(width: 100, height: 100),
                    sourceInstanceID: "shared_instance"
                )
            )
        }

        // Run synthesis OFF the main actor (C5); it is nonisolated and must not
        // touch the main actor.
        let synthesis = await Task.detached {
            NLECompositionWaveformSynthesizer.synthesize(
                clips: clips,
                timelineFPS: 60,
                timelineTotalFrames: totalFrames,
                sourcePeaks: { _ in smallSource }
            )
        }.value

        let result = try! XCTUnwrap(synthesis)
        XCTAssertEqual(result.reusedClipCount, clipCount)
        let points = result.waveform.waveform.count
        // O(points + clips): a small constant multiple, never points * clips.
        XCTAssertLessThanOrEqual(result.complexitySteps, points + clipCount + 4)
        // Sanity: the loose upper bound is far below the quadratic product.
        XCTAssertLessThan(result.complexitySteps, points * clipCount)
    }

    func testSourceReuseFeatureGateDefaultsOff() {
        // Ships off until AISS_NLE_WAVEFORM_SOURCE_REUSE is explicitly enabled;
        // the 421 parallel-decode flag and serial fallback are untouched (C8).
        if getenv("AISS_NLE_WAVEFORM_SOURCE_REUSE") == nil {
            XCTAssertFalse(NLECompositionWaveformSynthesizer.isSourceReuseEnabled)
        }
    }
}
