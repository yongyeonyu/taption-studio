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

    @Test func upperNavigationSurfacesMatchTouchWidgetMappingAndDirection() {
        let totalFrames = 1_000
        let zoomState = TimelineZoomState(scale: TimelineZoomState.fitScale)
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 500,
            totalFrames: totalFrames,
            zoomState: zoomState
        )
        let resolvedFrames = [
            NLEDragSkimmingSurface.widgetPlayheadDrag,
            .waveformDrag,
            .globalCanvasDrag
        ].map { surface in
            NLEDragSkimmingPolicy.touchWidgetNavigationFrame(
                anchorFrame: 500,
                touchTranslationX: 100,
                touchSurfaceWidth: 1_000,
                layout: layout,
                totalFrames: totalFrames,
                zoomScale: zoomState.scale,
                isFitToView: zoomState.isFitToView,
                horizontalSensitivityMultiplier: 1,
                isInverted: true,
                surface: surface
            )
        }

        #expect(Set(resolvedFrames).count == 1)
        #expect(resolvedFrames[0] < 500)

        let nonInvertedFrame = NLEDragSkimmingPolicy.touchWidgetNavigationFrame(
            anchorFrame: 500,
            touchTranslationX: 100,
            touchSurfaceWidth: 1_000,
            layout: layout,
            totalFrames: totalFrames,
            zoomScale: zoomState.scale,
            isFitToView: zoomState.isFitToView,
            horizontalSensitivityMultiplier: 1,
            isInverted: false,
            surface: .waveformDrag
        )
        #expect(nonInvertedFrame > 500)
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

    @Test func sharedUpperNavigationMappingPreservesZoomParityAndClamps() {
        let totalFrames = 1_000
        let zoomState = TimelineZoomState(scale: 4)
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 500,
            totalFrames: totalFrames,
            zoomState: zoomState
        )
        func frame(
            anchor: Int = 500,
            translation: CGFloat = 180,
            surface: NLEDragSkimmingSurface
        ) -> Int {
            NLEDragSkimmingPolicy.touchWidgetNavigationFrame(
                anchorFrame: anchor,
                touchTranslationX: translation,
                touchSurfaceWidth: 1_000,
                layout: layout,
                totalFrames: totalFrames,
                zoomScale: zoomState.scale,
                isFitToView: zoomState.isFitToView,
                horizontalSensitivityMultiplier: 1.25,
                isInverted: false,
                surface: surface
            )
        }

        #expect(frame(surface: .widgetPlayheadDrag) == frame(surface: .waveformDrag))
        #expect(frame(surface: .widgetPlayheadDrag) == frame(surface: .globalCanvasDrag))
        #expect(frame(anchor: 999, translation: 100_000, surface: .waveformDrag) == 1_000)
        #expect(frame(anchor: 0, translation: -100_000, surface: .globalCanvasDrag) == 0)
    }
}
