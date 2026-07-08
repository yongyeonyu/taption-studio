import CoreGraphics
import Foundation

nonisolated enum SubtitleSegmentBodyDragIntent: Equatable, Sendable {
    case none
    case move
}

nonisolated enum PlayheadSliceGestureAction: String, Equatable, Sendable {
    case clipSplit = "clip_split"
    case clipBoundaryDelete = "clip_boundary_delete"
    case subtitleSplit = "subtitle_split"
    case subtitleDelete = "subtitle_delete"

    var target: TimelineSliceEditTarget {
        switch self {
        case .clipSplit, .clipBoundaryDelete:
            return .clip
        case .subtitleSplit, .subtitleDelete:
            return .subtitle
        }
    }

    var isDelete: Bool {
        switch self {
        case .clipBoundaryDelete, .subtitleDelete:
            return true
        case .clipSplit, .subtitleSplit:
            return false
        }
    }
}

nonisolated struct PlayheadSliceGuideResolution: Equatable, Sendable {
    let action: PlayheadSliceGestureAction?
    let centerY: CGFloat
}

nonisolated enum SubtitleSegmentSliceGesture {
    static let defaultSegmentHeight: CGFloat = 70
    static let playheadSliceSplitThreshold: CGFloat = 34
    static let playheadSliceDeleteThreshold: CGFloat = 68

    static func intentForChanged(translation: CGSize) -> SubtitleSegmentBodyDragIntent {
        if isHorizontalMove(translation: translation) {
            return .move
        }
        return .none
    }

    static func isHorizontalMove(translation: CGSize) -> Bool {
        let dx = translation.width
        let dy = translation.height
        return abs(dx) >= 12 && abs(dx) > abs(dy) * 1.2
    }

    static func isCommittedPlayheadSlice(
        translation: CGSize,
        startY: CGFloat,
        currentY: CGFloat,
        segmentTopY: CGFloat
    ) -> Bool {
        let dx = translation.width
        let dy = translation.height
        guard dy >= playheadSliceSplitThreshold, dy > abs(dx) * 1.2 else {
            return false
        }
        return currentY >= segmentTopY
    }

    static func isCommittedPlayheadDeleteSlice(translation: CGSize) -> Bool {
        let dx = translation.width
        let dy = translation.height
        return dy <= -playheadSliceSplitThreshold && abs(dy) > abs(dx) * 1.2
    }

    static func playheadSliceOffsetY(translationY: CGFloat, maxOffsetY: CGFloat) -> CGFloat {
        if translationY < 0 {
            return max(-playheadSliceDeleteThreshold, translationY)
        } else {
            return min(maxOffsetY, translationY)
        }
    }

    static func trackpadAction(offsetY: CGFloat) -> PlayheadSliceGestureAction? {
        if offsetY <= -playheadSliceDeleteThreshold {
            return .clipBoundaryDelete
        }
        if offsetY <= -playheadSliceSplitThreshold {
            return .clipSplit
        }
        if offsetY >= playheadSliceDeleteThreshold {
            return .subtitleDelete
        }
        if offsetY >= playheadSliceSplitThreshold {
            return .subtitleSplit
        }
        return nil
    }

    static func guideResolution(
        restingY: CGFloat,
        dragOffsetY: CGFloat,
        clipTopY: CGFloat,
        clipBottomY: CGFloat,
        subtitleTopY: CGFloat,
        subtitleBottomY: CGFloat
    ) -> PlayheadSliceGuideResolution {
        let normalizedClipTopY = min(clipTopY, clipBottomY)
        let normalizedClipBottomY = max(clipTopY, clipBottomY)
        let normalizedSubtitleTopY = min(subtitleTopY, subtitleBottomY)
        let normalizedSubtitleBottomY = max(subtitleTopY, subtitleBottomY)

        if dragOffsetY < 0 {
            let centerY = max(normalizedClipTopY, restingY + dragOffsetY)
            let clipMidY = (normalizedClipTopY + normalizedClipBottomY) / 2
            let action: PlayheadSliceGestureAction?
            if centerY <= clipMidY {
                action = .clipBoundaryDelete
            } else if centerY <= normalizedClipBottomY {
                action = .clipSplit
            } else {
                action = nil
            }
            return PlayheadSliceGuideResolution(action: action, centerY: centerY)
        }

        if dragOffsetY > 0 {
            let centerY = min(normalizedSubtitleBottomY, restingY + dragOffsetY)
            let subtitleMidY = (normalizedSubtitleTopY + normalizedSubtitleBottomY) / 2
            let action: PlayheadSliceGestureAction?
            if centerY >= subtitleMidY {
                action = .subtitleDelete
            } else if centerY >= normalizedSubtitleTopY {
                action = .subtitleSplit
            } else {
                action = nil
            }
            return PlayheadSliceGuideResolution(action: action, centerY: centerY)
        }

        return PlayheadSliceGuideResolution(action: nil, centerY: restingY)
    }

    static func playheadSplitFrame(
        currentFrame: Int,
        segmentStartFrame: Int,
        segmentEndFrame: Int,
        minimumSideFrames: Int = 1
    ) -> Int? {
        let minimumFrames = max(1, minimumSideFrames)
        guard segmentEndFrame - segmentStartFrame >= minimumFrames * 2 else {
            return nil
        }
        let lowerBound = segmentStartFrame + minimumFrames
        let upperBound = segmentEndFrame - minimumFrames
        guard currentFrame >= lowerBound, currentFrame <= upperBound else {
            return nil
        }
        return currentFrame
    }

}
