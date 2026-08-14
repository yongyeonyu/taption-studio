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

/// Keeps the 240 Hz canvas-adjust input seam allocation-free and prevents
/// publishing an identical settings value back through SwiftUI. The gesture
/// owner supplies its monotonic clock; this policy never schedules work.
nonisolated enum VideoCanvasAdjustmentPreviewPolicy {
    static let minimumPublicationInterval: TimeInterval = 1.0 / 240.0

    static func isPublicationDue(
        lastUptime: TimeInterval?,
        currentUptime: TimeInterval,
        force: Bool = false
    ) -> Bool {
        if force { return true }
        guard currentUptime.isFinite else { return false }
        guard let lastUptime, lastUptime.isFinite else { return true }
        guard currentUptime >= lastUptime else { return true }
        let deadline = lastUptime + minimumPublicationInterval
        guard deadline.isFinite else { return true }
        return currentUptime >= deadline
    }

    static func shouldPublish(
        previous: VideoCanvasDisplaySettings?,
        next: VideoCanvasDisplaySettings
    ) -> Bool {
        guard let previous else { return true }
        if next.resolutionPreset != previous.resolutionPreset
            || next.aspectRatioPreset != previous.aspectRatioPreset
            || next.fitMethod != previous.fitMethod
            || next.customWidth != previous.customWidth
            || next.customHeight != previous.customHeight
            || next.customAspectWidth != previous.customAspectWidth
            || next.customAspectHeight != previous.customAspectHeight {
            return true
        }
        if abs(next.linkedScale - previous.linkedScale) >= 0.01
            || abs(next.scaleX - previous.scaleX) >= 0.01
            || abs(next.scaleY - previous.scaleY) >= 0.01 {
            return true
        }
        return abs(next.positionX - previous.positionX) >= 0.1
            || abs(next.positionY - previous.positionY) >= 0.1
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
