import CoreGraphics
import Foundation
import TaptionCoreEngine

enum NLEDragSkimmingSurface: Sendable {
    case globalCanvasDrag
    case waveformDrag
    case widgetPlayheadDrag
    case subtitleSegmentMove
    case subtitleBoundaryResize
}

enum NLEDragSkimmingPolicy {
    static func allowsVADSnapping(for surface: NLEDragSkimmingSurface) -> Bool {
        switch surface {
        case .subtitleBoundaryResize:
            return true
        case .globalCanvasDrag, .waveformDrag, .widgetPlayheadDrag, .subtitleSegmentMove:
            return false
        }
    }

    static func frame(
        atViewportX viewportX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        surface: NLEDragSkimmingSurface
    ) -> Int {
        switch surface {
        case .globalCanvasDrag, .waveformDrag, .widgetPlayheadDrag, .subtitleSegmentMove, .subtitleBoundaryResize:
            return layout.frame(atViewportX: viewportX, totalFrames: totalFrames)
        }
    }

    static func globalCanvasOverviewFrame(
        atCanvasX canvasX: CGFloat,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        TimelineFrameXTransform(
            contentWidth: max(1, canvasWidth),
            totalFrames: totalFrames
        ).contentFrame(atContentX: canvasX)
    }

    static func widgetPlayheadFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int,
        sensitivity: CGFloat
    ) -> Int {
        TimelineTrackpadPanDirection.detailPlayheadFrame(
            anchorFrame: anchorFrame,
            viewportTranslationX: viewportTranslationX,
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            sensitivity: sensitivity
        )
    }

    static func translatedFrame(
        anchorFrame: Int,
        viewportTranslationX: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        dampedTouchWidth: CGFloat,
        sensitivity: CGFloat,
        surface: NLEDragSkimmingSurface
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        let anchorContentX = layout.contentX(
            frame: FrameClockSync.clampedFrame(anchorFrame, totalFrames: resolvedTotalFrames),
            totalFrames: resolvedTotalFrames
        )
        let fractionDelta = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: viewportTranslationX,
            touchWidth: dampedTouchWidth,
            sensitivity: sensitivity
        )
        let targetContentX = anchorContentX + (layout.contentWidth * fractionDelta)
        return frame(
            atViewportX: targetContentX + layout.contentOffsetX,
            layout: layout,
            totalFrames: resolvedTotalFrames,
            surface: surface
        )
    }

    /// The single one-finger navigation mapping used by the Touch Widget and
    /// every upper timeline navigation surface. Input remains in physical
    /// touch points until the shared direction/viewport conversion, so equal
    /// translations resolve through the same zoom damping and sensitivity.
    static func touchWidgetNavigationFrame(
        anchorFrame: Int,
        touchTranslationX: CGFloat,
        touchSurfaceWidth: CGFloat,
        layout: TimelineViewportLayout,
        totalFrames: Int,
        zoomScale: Double,
        isFitToView: Bool,
        horizontalSensitivityMultiplier: CGFloat,
        isInverted: Bool,
        surface: NLEDragSkimmingSurface
    ) -> Int {
        let viewportTranslationX = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: touchTranslationX,
            touchWidth: touchSurfaceWidth,
            viewportWidth: layout.viewportWidth,
            isInverted: isInverted
        )
        let dampenedScale = pow(
            max(zoomScale, TimelineZoomState.fitScale),
            0.75
        )
        let fitToViewSensitivityMultiplier = TimelineTrackpadPanDirection
            .navigationSensitivityMultiplier(isFitToView: isFitToView)
        let zoomSensitivityMultiplier =
            TouchWidgetTrackpadNavigationPolicy.zoomSensitivityMultiplier(
                currentScale: zoomScale,
                minimumScale: TimelineZoomState.fitScale,
                maximumScale: TimelineZoomState.maximumScale
            )
        return translatedFrame(
            anchorFrame: anchorFrame,
            viewportTranslationX: viewportTranslationX,
            layout: layout,
            totalFrames: totalFrames,
            dampedTouchWidth: layout.viewportWidth * dampenedScale,
            sensitivity:
                TouchWidgetTrackpadNavigationPolicy.globalCanvasPanSensitivity
                * horizontalSensitivityMultiplier
                * fitToViewSensitivityMultiplier
                * zoomSensitivityMultiplier,
            surface: surface
        )
    }

    static func speechRangesForBoundaryDrag(
        behavior: SubtitleBoundaryDragBehavior,
        speechRanges: [WaveformSpeechRange]
    ) -> [WaveformSpeechRange] {
        behavior == .singleEdgeMove ? [] : speechRanges
    }

    static func cutBoundaryCandidateKind(isExactSidecarBoundary: Bool) -> String {
        isExactSidecarBoundary ? "cut_exact" : "cut_detected"
    }
}
