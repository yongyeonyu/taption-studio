import CoreGraphics

/// Which axis an axis-locked canvas adjustment drag moves along (owner O3).
nonisolated enum VideoCanvasAdjustmentDragAxis {
    case horizontal
    case vertical
    case none
}

/// Owner O4: snaps an axis-locked canvas adjustment drag to the container
/// centre. The moved axis snaps to 0 (centred) when it lands within `snapWidth`
/// of centre; the result reports which axis engaged so the caller can draw the
/// yellow guideline and fire a haptic exactly once per engagement.
nonisolated enum VideoCanvasCenterSnapPolicy {
    nonisolated struct Result: Equatable, Sendable {
        var position: CGPoint
        var snappedHorizontal: Bool
        var snappedVertical: Bool

        var snappedAny: Bool { snappedHorizontal || snappedVertical }
    }

    nonisolated static let defaultSnapWidth: CGFloat = 8

    nonisolated static func snap(
        candidate: CGPoint,
        axis: VideoCanvasAdjustmentDragAxis,
        snapWidth: CGFloat = defaultSnapWidth
    ) -> Result {
        var position = candidate
        var snappedHorizontal = false
        var snappedVertical = false
        switch axis {
        case .horizontal:
            if abs(candidate.x) <= snapWidth {
                position.x = 0
                snappedHorizontal = true
            }
        case .vertical:
            if abs(candidate.y) <= snapWidth {
                position.y = 0
                snappedVertical = true
            }
        case .none:
            break
        }
        return Result(
            position: position,
            snappedHorizontal: snappedHorizontal,
            snappedVertical: snappedVertical
        )
    }
}
