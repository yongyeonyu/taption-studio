import CoreGraphics
import Foundation
import TaptionCoreEngine

nonisolated enum VideoCanvasAdjustmentDragAxis {
    case horizontal
    case vertical
    case both
    case none

    fileprivate var packaged: TaptionCoreEngine.PackagedVideoCanvasAdjustmentDragAxis {
        switch self {
        case .horizontal: .horizontal
        case .vertical: .vertical
        case .both: .both
        case .none: .none
        }
    }
}

/// Keeps the canvas-adjust input seam allocation-free while publishing every
/// distinct delivered input sample. The gesture owner never schedules or
/// rate-limits primary preview visibility.
nonisolated enum VideoCanvasAdjustmentPreviewPolicy {
    static func shouldPublish(
        previous: VideoCanvasDisplaySettings?,
        next: VideoCanvasDisplaySettings
    ) -> Bool {
        previous != next
    }
}

/// App-local DTO seam over the reusable package snap calculation.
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

    static let defaultSnapWidth =
        TaptionCoreEngine.PackagedVideoCanvasCenterSnapPolicy.defaultSnapWidth
    static let defaultGridSpacing =
        TaptionCoreEngine.PackagedVideoCanvasCenterSnapPolicy.defaultGridSpacing
    static let defaultGridSnapWidth =
        TaptionCoreEngine.PackagedVideoCanvasCenterSnapPolicy.defaultGridSnapWidth

    static func snap(
        candidate: CGPoint,
        axis: VideoCanvasAdjustmentDragAxis,
        snapWidth: CGFloat = defaultSnapWidth,
        gridSpacing: CGFloat = defaultGridSpacing,
        gridSnapWidth: CGFloat = defaultGridSnapWidth
    ) -> Result {
        let packaged = TaptionCoreEngine.PackagedVideoCanvasCenterSnapPolicy.snap(
            candidate: candidate,
            axis: axis.packaged,
            snapWidth: snapWidth,
            gridSpacing: gridSpacing,
            gridSnapWidth: gridSnapWidth
        )
        return Result(
            position: packaged.position,
            snappedHorizontal: packaged.snappedHorizontal,
            snappedVertical: packaged.snappedVertical,
            gridSnappedHorizontal: packaged.gridSnappedHorizontal,
            gridSnappedVertical: packaged.gridSnappedVertical
        )
    }
}
