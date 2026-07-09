import Foundation
import Testing
@testable import Taption

/// item#4 — audio confirmation rescues real cut boundaries that the visual-only
/// `sameSceneVeto` would reject on a same-shot (talking-head) clip, by snapping a
/// vetoed boundary onto a nearby speech-region edge (a pause). A false positive
/// with no nearby speech edge stays rejected.
struct VideoCutBoundaryAudioConfirmationPolicyTests {
    @Test func confirmsVetoedBoundaryNearSpeechEdge() {
        let fps = 30.0
        let ranges = [WaveformSpeechRange(start: 1.0, end: 3.0)] // pause at 3.0s
        let edge = FrameClockSync.frame(for: 3.0, fps: fps, mode: .nearest)

        let result = VideoCutBoundaryAudioConfirmationPolicy.confirm(
            provisionalFrame: edge + 2, speechRanges: ranges, fps: fps, radiusFrames: 6
        )

        #expect(result.decision == .audioConfirmed)
        #expect(result.frame == edge) // snapped onto the pause
        #expect(result.snappedDistanceFrames == 2)
    }

    @Test func rejectsBoundaryFarFromAnySpeechEdge() {
        let fps = 30.0
        let ranges = [WaveformSpeechRange(start: 1.0, end: 3.0)]
        let edge = FrameClockSync.frame(for: 3.0, fps: fps, mode: .nearest)

        // A subtle-change false positive far from any pause stays rejected.
        let result = VideoCutBoundaryAudioConfirmationPolicy.confirm(
            provisionalFrame: edge + 40, speechRanges: ranges, fps: fps, radiusFrames: 6
        )

        #expect(result.decision == .rejected)
        #expect(result.frame == edge + 40)
    }

    @Test func snapsToNearestSpeechEdgeAmongMany() {
        let fps = 30.0
        let ranges = [
            WaveformSpeechRange(start: 1.0, end: 3.0),
            WaveformSpeechRange(start: 3.5, end: 5.0)
        ]
        let nextStart = FrameClockSync.frame(for: 3.5, fps: fps, mode: .nearest)

        let result = VideoCutBoundaryAudioConfirmationPolicy.confirm(
            provisionalFrame: nextStart - 3, speechRanges: ranges, fps: fps, radiusFrames: 6
        )

        #expect(result.decision == .audioConfirmed)
        #expect(result.frame == nextStart)
    }

    @Test func usesSourceFpsForNon30Clip() {
        let fps = 59.94
        let ranges = [WaveformSpeechRange(start: 2.0, end: 4.0)]
        let edge = FrameClockSync.frame(for: 4.0, fps: fps, mode: .nearest)

        let result = VideoCutBoundaryAudioConfirmationPolicy.confirm(
            provisionalFrame: edge + 3, speechRanges: ranges, fps: fps, radiusFrames: 8
        )

        #expect(result.decision == .audioConfirmed)
        #expect(result.frame == edge)
    }

    @Test func emptySpeechRangesRejects() {
        let result = VideoCutBoundaryAudioConfirmationPolicy.confirm(
            provisionalFrame: 100, speechRanges: [], fps: 30, radiusFrames: 6
        )
        #expect(result.decision == .rejected)
        #expect(result.frame == 100)
    }
}
