import CoreGraphics
import Foundation

enum PlayheadVisualState: Sendable {
    case normal
    case selected
    case moving

    static let subtitleTrackRestingY = 8.0
    static let subtitleTrackMarkerDiameter = 14.0
    static let playheadHandleWidth = subtitleTrackMarkerDiameter * 0.8
    static let waveformHandleVisibleWidthScale = 0.90
    static let waveformHandleVisibleHeightScale = 0.81
    static let subtitleTrackHandleVisibleHeight = subtitleTrackRestingY + subtitleTrackMarkerDiameter / 2
    static let subtitleTrackHandleTouchTargetSize = 44.0
    static let subtitleTrackSliceKnobRevealThreshold = 6.0
    static let subtitleTrackDiamondCenterY = 25.0
    static let subtitleTrackDiamondSize = 18.0
    static let minimumDiamondClearance = 1.0

    static func resolve(isSelected: Bool) -> PlayheadVisualState {
        isSelected ? .selected : .normal
    }

    static var clearsSubtitleDiamondVisual: Bool {
        let playheadBottom = subtitleTrackHandleVisibleHeight
        let diamondTop = subtitleTrackDiamondCenterY - subtitleTrackDiamondSize / 2
        return playheadBottom + minimumDiamondClearance <= diamondTop
    }

    static func subtitleTrackHandleTopY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        let handleBottomY = restingY + dragOffsetY + CGFloat(subtitleTrackMarkerDiameter / 2)
        return handleBottomY - CGFloat(subtitleTrackHandleVisibleHeight)
    }

    static func subtitleTrackHandleCenterY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        subtitleTrackHandleTopY(restingY: restingY, dragOffsetY: dragOffsetY)
            + CGFloat(subtitleTrackHandleVisibleHeight / 2)
    }

    static func subtitleTrackHandleTouchTargetCenterY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        subtitleTrackHandleTopY(restingY: restingY, dragOffsetY: dragOffsetY)
            + CGFloat(max(subtitleTrackHandleTouchTargetSize, subtitleTrackHandleVisibleHeight) / 2)
    }

    static func subtitleTrackSliceKnobCenterY(segmentTopY: CGFloat) -> CGFloat {
        segmentTopY + CGFloat(subtitleTrackMarkerDiameter / 2)
    }

    var accentName: String {
        switch self {
        case .normal, .selected:
            return "fluorescent_green"
        case .moving:
            return "fluorescent_purple"
        }
    }
}

enum TimelineWaveformPlayheadMetrics {
    static let rulerHeight: CGFloat = 46
    static let rulerDividerHeight: CGFloat = 1

    static var waveformAreaTopY: CGFloat {
        rulerHeight + rulerDividerHeight
    }

    static func clampedLineEndY(canvasHeight: CGFloat, lineEndY: CGFloat?) -> CGFloat {
        max(1, min(canvasHeight, lineEndY ?? max(1, canvasHeight)))
    }

    static func waveformAreaHeight(canvasHeight: CGFloat, lineEndY: CGFloat?) -> CGFloat {
        let lineEnd = clampedLineEndY(canvasHeight: canvasHeight, lineEndY: lineEndY)
        return max(0, lineEnd - waveformAreaTopY)
    }

    static func waveformHandleHeight(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?
    ) -> CGFloat {
        waveformAreaHeight(canvasHeight: canvasHeight, lineEndY: lineEndY)
            * CGFloat(PlayheadVisualState.waveformHandleVisibleHeightScale)
    }

    static func waveformLineTopY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?
    ) -> CGFloat {
        let waveformLineHeight = waveformAreaHeight(canvasHeight: canvasHeight, lineEndY: lineEndY)
        let handleHeight = waveformHandleHeight(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY
        )
        let areaClearance = max(0, waveformLineHeight - handleHeight)
        return waveformAreaTopY + areaClearance / 2
    }

    static func waveformHandleTopY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?
    ) -> CGFloat {
        waveformLineTopY(canvasHeight: canvasHeight, lineEndY: lineEndY)
    }

    static func waveformHandleCenterY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?
    ) -> CGFloat {
        let handleTopY = waveformHandleTopY(canvasHeight: canvasHeight, lineEndY: lineEndY)
        return handleTopY + waveformHandleHeight(canvasHeight: canvasHeight, lineEndY: lineEndY) / 2
    }

    static func resolvedWaveformHandleCenterY(
        waveformWidgetHeight: CGFloat,
        lineEndY: CGFloat? = nil
    ) -> CGFloat {
        let safeHeight = max(1, waveformWidgetHeight)
        return waveformHandleCenterY(canvasHeight: safeHeight, lineEndY: lineEndY)
    }

    static func resolvedWaveformHandleHeight(
        waveformWidgetHeight: CGFloat,
        lineEndY: CGFloat? = nil
    ) -> CGFloat {
        let safeHeight = max(1, waveformWidgetHeight)
        return waveformHandleHeight(canvasHeight: safeHeight, lineEndY: lineEndY)
    }
}

struct TimelinePlayheadBridgeLayout: Equatable, Sendable {
    let topY: CGFloat
    let bottomY: CGFloat

    static func resolve(
        waveformFrame: CGRect,
        subtitleSegmentsFrame: CGRect,
        trackHeight: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> TimelinePlayheadBridgeLayout? {
        let safeTrackHeight = max(0, trackHeight)
        let safeSegmentBlockHeight = max(0, segmentBlockHeight)
        let segmentTopY = subtitleSegmentsFrame.minY + max(0, safeTrackHeight / 2 - safeSegmentBlockHeight / 2)
        let segmentBottomY = segmentTopY + safeSegmentBlockHeight
        let trackBottomY = subtitleSegmentsFrame.minY + safeTrackHeight
        // Keep the bridge inside the subtitle segment track and avoid any protrusion
        // past that upper edge while still touching the waveform boundary.
        let topY = max(waveformFrame.maxY, segmentTopY)
        // Keep the global bridge strictly inside the subtitle segment track.
        // It must never continue through the global canvas or into the trackpad.
        let bottomY = min(trackBottomY, segmentBottomY)
        guard bottomY > topY else { return nil }
        return TimelinePlayheadBridgeLayout(topY: topY, bottomY: bottomY)
    }
}
