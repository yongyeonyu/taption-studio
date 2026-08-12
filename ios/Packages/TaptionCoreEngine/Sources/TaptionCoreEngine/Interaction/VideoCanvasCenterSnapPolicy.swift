import CoreGraphics

public enum PackagedVideoCanvasAdjustmentDragAxis: Sendable {
    case horizontal
    case vertical
    case both
    case none
}

/// UI-free centre and grid snap calculation for video-canvas adjustment.
public enum PackagedVideoCanvasCenterSnapPolicy {
    public struct HapticTarget: Equatable, Sendable {
        public var horizontal: CGFloat?
        public var vertical: CGFloat?

        public init(horizontal: CGFloat?, vertical: CGFloat?) {
            self.horizontal = horizontal
            self.vertical = vertical
        }
    }

    public struct Result: Equatable, Sendable {
        public var position: CGPoint
        public var snappedHorizontal: Bool
        public var snappedVertical: Bool
        public var gridSnappedHorizontal: Bool
        public var gridSnappedVertical: Bool

        public init(
            position: CGPoint,
            snappedHorizontal: Bool,
            snappedVertical: Bool,
            gridSnappedHorizontal: Bool = false,
            gridSnappedVertical: Bool = false
        ) {
            self.position = position
            self.snappedHorizontal = snappedHorizontal
            self.snappedVertical = snappedVertical
            self.gridSnappedHorizontal = gridSnappedHorizontal
            self.gridSnappedVertical = gridSnappedVertical
        }

        public var snappedAny: Bool {
            snappedHorizontal || snappedVertical
                || gridSnappedHorizontal || gridSnappedVertical
        }

        public var hapticTarget: HapticTarget? {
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

    public static let defaultSnapWidth: CGFloat = 8
    public static let defaultGridSpacing: CGFloat = 10
    public static let defaultGridSnapWidth: CGFloat = 2

    public static func snap(
        candidate: CGPoint,
        axis: PackagedVideoCanvasAdjustmentDragAxis,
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
