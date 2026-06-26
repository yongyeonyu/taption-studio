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
