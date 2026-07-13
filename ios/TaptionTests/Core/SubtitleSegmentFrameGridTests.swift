import Testing
@testable import Taption

/// Acceptance tests for the frame-native retiming seam introduced for the
/// frame-grid write-back-leak fix
/// (docs/planning_queue/write_back_framegrid_patch_draft.md). These cover the
/// pure model overload `SubtitleSegment.updatingTiming(startFrame:endFrame:fps:)`
/// that `addSubtitleRow`, the manual timing editor and the NLEMulticlip ripple
/// paths now commit through. ContentViewModel-level flow assertions live with
/// the editor/NLE UI test suites.
struct SubtitleSegmentFrameGridTests {
    private func makeSegment(
        index: Int = 1,
        start: TimeInterval = 5.0,
        end: TimeInterval = 6.0,
        text: String = "x"
    ) -> SubtitleSegment {
        SubtitleSegment(index: index, start: start, end: end, text: text)
    }

    @Test func frameNativeTimingLandsExactlyOnGrid() {
        let fps = 30.0
        let result = makeSegment().updatingTiming(startFrame: 30, endFrame: 45, fps: fps)
        // Stored seconds are exact multiples of the frame period.
        #expect(result.start == Double(30) / fps)
        #expect(result.end == Double(45) / fps)
        // Round-tripping through FrameClockSync returns the same frames.
        #expect(FrameClockSync.frame(for: result.start, fps: fps, mode: .nearest) == 30)
        #expect(FrameClockSync.frame(for: result.end, fps: fps, mode: .nearest) == 45)
    }

    @Test func frameNativeTimingEnforcesMinimumOneFrame() {
        let fps = 30.0
        // Equal start/end frames -> at least one frame of duration.
        let degenerate = makeSegment().updatingTiming(startFrame: 90, endFrame: 90, fps: fps)
        #expect(degenerate.start == Double(90) / fps)
        #expect(degenerate.end == Double(91) / fps)
        // Subtracting two independently represented frame-grid seconds is not
        // bit-exact in binary floating point. Prove the model contract in the
        // authoritative frame domain instead of comparing the seconds delta.
        #expect(
            FrameClockSync.frame(for: degenerate.end, fps: fps, mode: .nearest)
                - FrameClockSync.frame(for: degenerate.start, fps: fps, mode: .nearest) == 1
        )
        // Inverted input is clamped to start + 1 frame.
        let inverted = makeSegment().updatingTiming(startFrame: 100, endFrame: 40, fps: fps)
        #expect(inverted.start == Double(100) / fps)
        #expect(inverted.end == Double(101) / fps)
    }

    @Test func frameNativeTimingClampsNegativeFramesAndInvalidFPS() {
        // Negative start frame clamps to 0.
        let clamped = makeSegment().updatingTiming(startFrame: -5, endFrame: 10, fps: 30)
        #expect(clamped.start == 0)
        #expect(clamped.end == Double(10) / 30.0)
        // Non-positive / non-finite fps falls back to 30.
        let zeroFPS = makeSegment().updatingTiming(startFrame: 30, endFrame: 60, fps: 0)
        #expect(zeroFPS.start == 1.0)
        #expect(zeroFPS.end == 2.0)
        let nanFPS = makeSegment().updatingTiming(startFrame: 30, endFrame: 60, fps: .nan)
        #expect(nanFPS.start == 1.0)
        #expect(nanFPS.end == 2.0)
    }

    @Test func frameNativeTimingPreservesIdentityAndPayload() {
        let original = SubtitleSegment(index: 7, start: 5.0, end: 6.0, text: "hello")
        let retimed = original.updatingTiming(startFrame: 30, endFrame: 60, fps: 30)
        #expect(retimed.id == original.id)
        #expect(retimed.index == original.index)
        #expect(retimed.text == original.text)
        #expect(retimed.isGap == original.isGap)
    }

    @Test func repeatedFrameDomainRippleDoesNotDrift() {
        // Mirrors the NLEMulticlip ripple: snap to frames, subtract a whole-frame
        // count, commit through the frame seam. Shifting left then right by the
        // same frame count for many passes must return to the exact original,
        // with every intermediate value on-grid.
        let fps = 30.0
        let original = SubtitleSegment(index: 1, start: 10.0, end: 11.0, text: "x") // frames 300 / 330
        var segment = original
        let removedFrames = 6
        for _ in 0..<50 {
            var startFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
            var endFrame = max(startFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
            segment = segment.updatingTiming(startFrame: startFrame, endFrame: endFrame, fps: fps)
            #expect(segment.start == Double(FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)) / fps)

            startFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) + removedFrames)
            endFrame = max(startFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) + removedFrames)
            segment = segment.updatingTiming(startFrame: startFrame, endFrame: endFrame, fps: fps)
        }
        #expect(segment.start == original.start)
        #expect(segment.end == original.end)
    }
}
