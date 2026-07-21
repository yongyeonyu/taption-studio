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
        // Only the final sample instant may round to the exclusive end frame,
        // so at most one trailing gap point is expected for full coverage.
        XCTAssertLessThanOrEqual(result.gapPointCount, 1)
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

    func testSourceReuseFeatureGateDefaultsOff() {
        // Ships off until AISS_NLE_WAVEFORM_SOURCE_REUSE is explicitly enabled;
        // the 421 parallel-decode flag and serial fallback are untouched (C8).
        if getenv("AISS_NLE_WAVEFORM_SOURCE_REUSE") == nil {
            XCTAssertFalse(NLECompositionWaveformSynthesizer.isSourceReuseEnabled)
        }
    }
}
