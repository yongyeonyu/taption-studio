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
    static let playheadSliceSplitUpperProgress: CGFloat = 0.8
    private static let playheadSliceDeleteEdgeTolerance: CGFloat = 0.5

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

    /// Width of the "catch" band at the split point. Owner asked for a two-stage
    /// slice: the drag catches at the split (~50%) so a single continuous pull no
    /// longer slides straight into delete — the user must deliberately push past the
    /// detent to reach delete (~100%).
    static let playheadSliceSplitDetentBand: CGFloat = 16

    static func playheadSliceOffsetY(translationY: CGFloat, maxOffsetY: CGFloat) -> CGFloat {
        if translationY < 0 {
            let clamped = max(-playheadSliceDeleteThreshold, translationY)
            // Detent: hold at the split threshold until the drag clearly passes it.
            if clamped <= -playheadSliceSplitThreshold,
               clamped > -(playheadSliceSplitThreshold + playheadSliceSplitDetentBand) {
                return -playheadSliceSplitThreshold
            }
            return clamped
        } else {
            let clamped = min(maxOffsetY, translationY)
            if clamped >= playheadSliceSplitThreshold,
               clamped < playheadSliceSplitThreshold + playheadSliceSplitDetentBand {
                return playheadSliceSplitThreshold
            }
            return clamped
        }
    }

    static func trackpadAction(offsetY: CGFloat) -> PlayheadSliceGestureAction? {
        let splitUpperOffset = playheadSliceDeleteThreshold * playheadSliceSplitUpperProgress
        if offsetY <= -playheadSliceDeleteThreshold {
            return .clipBoundaryDelete
        }
        if offsetY <= -playheadSliceSplitThreshold, abs(offsetY) <= splitUpperOffset {
            return .clipSplit
        }
        if offsetY >= playheadSliceDeleteThreshold {
            return .subtitleDelete
        }
        if offsetY >= playheadSliceSplitThreshold, offsetY <= splitUpperOffset {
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
            let clipHeight = max(1, normalizedClipBottomY - normalizedClipTopY)
            let clipProgress = (normalizedClipBottomY - centerY) / clipHeight
            let action: PlayheadSliceGestureAction?
            if centerY <= normalizedClipTopY + playheadSliceDeleteEdgeTolerance {
                action = .clipBoundaryDelete
            } else if clipProgress >= 0, clipProgress <= playheadSliceSplitUpperProgress {
                action = .clipSplit
            } else {
                action = nil
            }
            return PlayheadSliceGuideResolution(action: action, centerY: centerY)
        }

        if dragOffsetY > 0 {
            let centerY = min(normalizedSubtitleBottomY, restingY + dragOffsetY)
            let subtitleHeight = max(1, normalizedSubtitleBottomY - normalizedSubtitleTopY)
            let subtitleProgress = (centerY - normalizedSubtitleTopY) / subtitleHeight
            let action: PlayheadSliceGestureAction?
            if centerY >= normalizedSubtitleBottomY - playheadSliceDeleteEdgeTolerance {
                action = .subtitleDelete
            } else if subtitleProgress >= 0, subtitleProgress <= playheadSliceSplitUpperProgress {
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
