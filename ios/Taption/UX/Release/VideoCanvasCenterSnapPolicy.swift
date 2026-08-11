import CoreGraphics

/// Which axes a canvas adjustment drag may move along.
nonisolated enum VideoCanvasAdjustmentDragAxis {
    case horizontal
    case vertical
    case both
    case none
}

/// Snaps each movable axis first to the container centre and then to the nearest
/// grid line. Centre flags stay separate so the caller only highlights a centre
/// guide when the content is actually centred.
nonisolated enum VideoCanvasCenterSnapPolicy {
    nonisolated struct HapticTarget: Equatable, Sendable {
        var horizontal: CGFloat?
        var vertical: CGFloat?
    }

    nonisolated struct Result: Equatable, Sendable {
        var position: CGPoint
        var snappedHorizontal: Bool
        var snappedVertical: Bool
        var gridSnappedHorizontal = false
        var gridSnappedVertical = false

        var snappedAny: Bool {
            snappedHorizontal || snappedVertical
                || gridSnappedHorizontal || gridSnappedVertical
        }

        /// Identifies the concrete centre/grid lines currently holding the
        /// gesture. Moving directly from one snapped line to another must emit
        /// a fresh detent even though `snappedAny` stays true throughout.
        var hapticTarget: HapticTarget? {
            guard snappedAny else { return nil }
            return HapticTarget(
                horizontal: snappedHorizontal || gridSnappedHorizontal
                    ? position.x
                    : nil,
                vertical: snappedVertical || gridSnappedVertical
                    ? position.y
                    : nil
            )
        }
    }

    nonisolated static let defaultSnapWidth: CGFloat = 8
    nonisolated static let defaultGridSpacing: CGFloat = 10
    nonisolated static let defaultGridSnapWidth: CGFloat = 2

    nonisolated static func snap(
        candidate: CGPoint,
        axis: VideoCanvasAdjustmentDragAxis,
        snapWidth: CGFloat = defaultSnapWidth,
        gridSpacing: CGFloat = defaultGridSpacing,
        gridSnapWidth: CGFloat = defaultGridSnapWidth
    ) -> Result {
        var position = candidate
        var snappedHorizontal = false
        var snappedVertical = false
        var gridSnappedHorizontal = false
        var gridSnappedVertical = false

        func snapCoordinate(_ value: CGFloat) -> (
            value: CGFloat,
            centered: Bool,
            gridded: Bool
        ) {
            if abs(value) <= max(0, snapWidth) {
                return (0, true, false)
            }
            guard gridSpacing.isFinite,
                  gridSpacing > 0,
                  gridSnapWidth.isFinite,
                  gridSnapWidth >= 0 else {
                return (value, false, false)
            }
            let gridValue = (value / gridSpacing).rounded() * gridSpacing
            if abs(value - gridValue) <= gridSnapWidth {
                return (gridValue, false, true)
            }
            return (value, false, false)
        }

        func snapHorizontal() {
            let result = snapCoordinate(candidate.x)
            position.x = result.value
            snappedHorizontal = result.centered
            gridSnappedHorizontal = result.gridded
        }

        func snapVertical() {
            let result = snapCoordinate(candidate.y)
            position.y = result.value
            snappedVertical = result.centered
            gridSnappedVertical = result.gridded
        }

        switch axis {
        case .horizontal:
            snapHorizontal()
        case .vertical:
            snapVertical()
        case .both:
            snapHorizontal()
            snapVertical()
        case .none:
            break
        }
        return Result(
            position: position,
            snappedHorizontal: snappedHorizontal,
            snappedVertical: snappedVertical,
            gridSnappedHorizontal: gridSnappedHorizontal,
            gridSnappedVertical: gridSnappedVertical
        )
    }
}
