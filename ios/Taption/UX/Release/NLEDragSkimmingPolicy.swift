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
