import Testing
@testable import Taption

@Suite("NLE Drag Skimming Policy Tests")
struct NLEDragSkimmingPolicyTests {
    @Test func movementAndSkimmingSurfacesDoNotUseVADSnapping() {
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .globalCanvasDrag))
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .widgetPlayheadDrag))
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .subtitleSegmentMove))
    }

    @Test func boundaryResizeKeepsVADSnappingContract() {
        #expect(NLEDragSkimmingPolicy.allowsVADSnapping(for: .subtitleBoundaryResize))
    }

    @Test func segmentMoveDropsSpeechRangesFromBoundaryDragCandidates() {
        let speechRanges = [WaveformSpeechRange(start: 1.0, end: 2.0)]

        #expect(NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
            behavior: .singleEdgeMove,
            speechRanges: speechRanges
        ).isEmpty)
        #expect(NLEDragSkimmingPolicy.speechRangesForBoundaryDrag(
            behavior: .singleEdge,
            speechRanges: speechRanges
        ) == speechRanges)
    }

    @Test func cutBoundaryCandidateKindsAreStable() {
        #expect(NLEDragSkimmingPolicy.cutBoundaryCandidateKind(isExactSidecarBoundary: true) == "cut_exact")
        #expect(NLEDragSkimmingPolicy.cutBoundaryCandidateKind(isExactSidecarBoundary: false) == "cut_detected")
    }
}
