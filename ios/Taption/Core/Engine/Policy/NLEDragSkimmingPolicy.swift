import CoreGraphics
import Foundation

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

    /// A waveform drag moves the timeline content with the finger. Positive
    /// finger travel therefore resolves to an earlier project frame beneath
    /// the fixed playhead. This route deliberately has no direction-setting
    /// input: waveform travel is always physical and direct.
    static func waveformFrameDelta(
        fingerTranslationX: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
            dragPointsX: fingerTranslationX,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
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
