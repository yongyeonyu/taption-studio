import Testing
@testable import Taption

struct SubtitleBoundarySnappingTests {
    @Test func weakerMagnetStrengthReducesBoundarySnapDistance() {
        let candidates = [
            SubtitleBoundarySnapCandidate(frame: 56, segmentID: nil, kind: "subtitle")
        ]

        let defaultSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: 0
        )
        let weakSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: -5
        )
        let strongSnap = SubtitleBoundarySnapping.snapFrame(
            requestedFrame: 50,
            candidates: candidates,
            fps: 30,
            minimumFrame: 0,
            maximumFrame: 100,
            magnetSnappingStrengthStep: 5
        )

        #expect(defaultSnap == 56)
        #expect(weakSnap == 50)
        #expect(strongSnap == 56)
    }

    @Test func displayedMinusTenEquivalentKeepsThresholdAtOneFrameFloor() {
        let threshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: 30,
            magnetSnappingStrengthStep: -15
        )

        #expect(threshold >= 1)
        #expect(threshold <= SubtitleBoundarySnapping.snapThresholdFrames(fps: 30, magnetSnappingStrengthStep: -5))
    }

    @Test func playheadSnapThresholdScalesAcrossStrengthSteps() {
        let weak = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: -5
        )
        let baseline = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: 0
        )
        let strong = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: 30,
            timelineIsExpanded: true,
            totalFrames: 300,
            magnetSnappingStrengthStep: 5
        )

        #expect(weak < baseline)
        #expect(baseline < strong)
        #expect(weak >= 1)
    }
}
