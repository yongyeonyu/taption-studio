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
        let segmentBottomY = subtitleSegmentsFrame.minY + safeTrackHeight / 2 + safeSegmentBlockHeight / 2
        let trackBottomY = subtitleSegmentsFrame.minY + safeTrackHeight
        let topY = waveformFrame.maxY - 1
        // Keep the global bridge strictly inside the subtitle segment track.
        // It must never continue through the global canvas or into the trackpad.
        let bottomY = min(trackBottomY, segmentBottomY)
        guard bottomY > topY else { return nil }
        return TimelinePlayheadBridgeLayout(topY: topY, bottomY: bottomY)
    }
}
