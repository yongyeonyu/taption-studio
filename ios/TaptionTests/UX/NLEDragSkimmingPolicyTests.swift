import Testing
import CoreGraphics
@testable import Taption

@Suite("NLE Drag Skimming Policy Tests")
struct NLEDragSkimmingPolicyTests {
    @Test func movementAndSkimmingSurfacesDoNotUseVADSnapping() {
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .globalCanvasDrag))
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .waveformDrag))
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .widgetPlayheadDrag))
        #expect(!NLEDragSkimmingPolicy.allowsVADSnapping(for: .subtitleSegmentMove))
    }

    @Test func waveformFingerAndContentTravelUseTheSamePhysicalDirection() {
        #expect(NLEDragSkimmingPolicy.waveformFrameDelta(
            fingerTranslationX: 120,
            contentWidth: 1_200,
            totalFrames: 600
        ) == -60)
        #expect(NLEDragSkimmingPolicy.waveformFrameDelta(
            fingerTranslationX: -120,
            contentWidth: 1_200,
            totalFrames: 600
        ) == 60)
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

    @Test func globalCanvasOverviewFrameUsesSharedOverviewMapping() {
        #expect(NLEDragSkimmingPolicy.globalCanvasOverviewFrame(
            atCanvasX: 240,
            canvasWidth: 480,
            totalFrames: 240
        ) == 120)
        #expect(NLEDragSkimmingPolicy.globalCanvasOverviewFrame(
            atCanvasX: -50,
            canvasWidth: 480,
            totalFrames: 240
        ) == 0)
        #expect(NLEDragSkimmingPolicy.globalCanvasOverviewFrame(
            atCanvasX: 700,
            canvasWidth: 480,
            totalFrames: 240
        ) == 240)
    }

    @Test func translatedTrackpadFrameUsesLayoutReverseLookupWithoutChangingSensitivity() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_000,
            displayScale: 2
        )
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 500,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            displayScale: 2,
            frameXCache: cache
        )

        let frame = NLEDragSkimmingPolicy.translatedFrame(
            anchorFrame: 500,
            viewportTranslationX: 100,
            layout: layout,
            totalFrames: 1_000,
            dampedTouchWidth: 400,
            sensitivity: 0.25,
            surface: .widgetPlayheadDrag
        )

        #expect(frame == 563)
    }
}
