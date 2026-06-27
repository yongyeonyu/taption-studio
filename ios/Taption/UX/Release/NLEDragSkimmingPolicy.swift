import CoreGraphics
import Foundation

enum NLEDragSkimmingSurface: Sendable {
    case globalCanvasDrag
    case widgetPlayheadDrag
    case subtitleSegmentMove
    case subtitleBoundaryResize
}

enum NLEDragSkimmingPolicy {
    static func usesImmediateFramePreview(for surface: NLEDragSkimmingSurface) -> Bool {
        switch surface {
        case .globalCanvasDrag, .widgetPlayheadDrag, .subtitleSegmentMove, .subtitleBoundaryResize:
            return true
        }
    }

    static func allowsVADSnapping(for surface: NLEDragSkimmingSurface) -> Bool {
        switch surface {
        case .subtitleBoundaryResize:
            return true
        case .globalCanvasDrag, .widgetPlayheadDrag, .subtitleSegmentMove:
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
        case .globalCanvasDrag, .widgetPlayheadDrag, .subtitleSegmentMove, .subtitleBoundaryResize:
            return layout.frame(atViewportX: viewportX, totalFrames: totalFrames)
        }
    }

    static func globalCanvasOverviewFrame(
        atCanvasX canvasX: CGFloat,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        let safeWidth = max(1, canvasWidth)
        let fraction = max(0, min(1, Double(canvasX / safeWidth)))
        return FrameClockSync.clampedFrame(
            Int((Double(resolvedTotalFrames) * fraction).rounded()),
            totalFrames: resolvedTotalFrames
        )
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
