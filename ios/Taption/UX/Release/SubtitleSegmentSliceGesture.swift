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

nonisolated struct PlayheadHandleDragDetentResolution: Equatable, Sendable {
    /// Offset to feed `guideResolution`: follows the finger up to the target
    /// band's 50% midpoint, plateaus there for the detent band of extra finger
    /// travel, then resumes at (or beyond) the band's delete edge.
    let detentedOffsetY: CGFloat
    /// Finger travel past the 50% catch point (negative before the catch).
    /// nil when the drag direction has no usable band geometry — the raw
    /// offset then passes through untouched.
    let travelPastMidpoint: CGFloat?
}

nonisolated enum SubtitleSegmentSliceGesture {
    static let defaultSegmentHeight: CGFloat = 70
    static let playheadSliceSplitThreshold: CGFloat = 34
    // Delete requires a clearly deliberate pull well past the split detent so a
    // single continuous drag firmly stops at split (~50%) and never slides into
    // delete on its own (owner C1-1: "그냥 딱 걸려야 함").
    static let playheadSliceDeleteThreshold: CGFloat = 114
    static let playheadSliceSplitUpperProgress: CGFloat = 0.8
    /// Fixed upper bound (in points) of the split zone for the trackpad two-finger
    /// action, independent of the (larger) delete threshold so widening the delete
    /// travel doesn't also widen what still counts as a split.
    static let playheadSliceSplitUpperOffset: CGFloat = 54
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
    static let playheadSliceSplitDetentBand: CGFloat = 80

    /// Maps a raw drag offset to the offset used for ACTION resolution, applying
    /// the same split detent as the visual grip. Without this the action path
    /// (`recordTrackpadSliceGestureAction` → `trackpadAction`) resolved delete off
    /// the raw centroid travel while the grip only *looked* like it caught at the
    /// split — so a single continuous pull slid straight into delete
    /// (owner: "50%에서 멈추는게 그렇게 어렵냐"). Routing the action through the same
    /// plateau makes the catch real: within the detent band the action stays at
    /// split, and delete only registers once the drag clearly passes the band.
    static func detentedActionOffsetY(rawOffsetY: CGFloat) -> CGFloat {
        if rawOffsetY < 0 {
            let clamped = max(-playheadSliceDeleteThreshold, rawOffsetY)
            if clamped <= -playheadSliceSplitThreshold,
               clamped > -(playheadSliceSplitThreshold + playheadSliceSplitDetentBand) {
                return -playheadSliceSplitThreshold
            }
            return clamped
        } else if rawOffsetY > 0 {
            let clamped = min(playheadSliceDeleteThreshold, rawOffsetY)
            if clamped >= playheadSliceSplitThreshold,
               clamped < playheadSliceSplitThreshold + playheadSliceSplitDetentBand {
                return playheadSliceSplitThreshold
            }
            return clamped
        }
        return rawOffsetY
    }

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
            // Only detent on the finger's travel, not when a short segment's
            // maxOffsetY is what clamped the drag — otherwise a small segment whose
            // delete edge sits inside the band could never reach delete.
            let limitedBySegment = clamped < translationY
            if !limitedBySegment,
               clamped >= playheadSliceSplitThreshold,
               clamped < playheadSliceSplitThreshold + playheadSliceSplitDetentBand {
                return playheadSliceSplitThreshold
            }
            return clamped
        }
    }

    /// Geometric analog of `detentedActionOffsetY` for the playhead-HANDLE
    /// slice drag (owner queue (b) 2026-07-11: "플레이헤드 핸들을 아래로 내리면 50%
    /// 부분에서 멈추지 않는데 동일하게 멈추게 해줘"). The handle drag positions the
    /// knob geometrically inside the target band, so the catch sits at the
    /// band's 50% midpoint instead of a fixed travel: the knob follows the
    /// finger to the midpoint, holds there ("딱") for `detentBand` points of
    /// extra travel, and one further deliberate push resumes at the band's
    /// delete edge — mirroring the two-finger detent, whose plateau also ends
    /// exactly at the delete threshold (owner queue (c): "한번 더 밀면 지우는
    /// 동작"). Applies to both directions: downward = subtitle band, upward =
    /// clip band, same as `detentedActionOffsetY`.
    static func handleDragDetentResolution(
        rawOffsetY: CGFloat,
        restingY: CGFloat,
        bandTopY: CGFloat,
        bandBottomY: CGFloat,
        detentBand: CGFloat = playheadSliceSplitDetentBand
    ) -> PlayheadHandleDragDetentResolution {
        let topY = min(bandTopY, bandBottomY)
        let bottomY = max(bandTopY, bandBottomY)
        let midpointY = (topY + bottomY) / 2

        if rawOffsetY > 0 {
            // Downward drag into a band below the resting point (subtitle side).
            let midpointTravel = midpointY - restingY
            let deleteTravel = bottomY - restingY
            guard midpointTravel > 0, deleteTravel > midpointTravel else {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: rawOffsetY,
                    travelPastMidpoint: nil
                )
            }
            let travelPastMidpoint = rawOffsetY - midpointTravel
            if travelPastMidpoint < 0 {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: rawOffsetY,
                    travelPastMidpoint: travelPastMidpoint
                )
            }
            if travelPastMidpoint < detentBand {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: midpointTravel,
                    travelPastMidpoint: travelPastMidpoint
                )
            }
            return PlayheadHandleDragDetentResolution(
                detentedOffsetY: max(rawOffsetY, deleteTravel),
                travelPastMidpoint: travelPastMidpoint
            )
        }

        if rawOffsetY < 0 {
            // Upward drag into a band above the resting point (clip side).
            let midpointTravel = restingY - midpointY
            let deleteTravel = restingY - topY
            guard midpointTravel > 0, deleteTravel > midpointTravel else {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: rawOffsetY,
                    travelPastMidpoint: nil
                )
            }
            let travelPastMidpoint = -rawOffsetY - midpointTravel
            if travelPastMidpoint < 0 {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: rawOffsetY,
                    travelPastMidpoint: travelPastMidpoint
                )
            }
            if travelPastMidpoint < detentBand {
                return PlayheadHandleDragDetentResolution(
                    detentedOffsetY: -midpointTravel,
                    travelPastMidpoint: travelPastMidpoint
                )
            }
            return PlayheadHandleDragDetentResolution(
                detentedOffsetY: min(rawOffsetY, -deleteTravel),
                travelPastMidpoint: travelPastMidpoint
            )
        }

        return PlayheadHandleDragDetentResolution(
            detentedOffsetY: 0,
            travelPastMidpoint: nil
        )
    }

    static func trackpadAction(offsetY: CGFloat) -> PlayheadSliceGestureAction? {
        let splitUpperOffset = playheadSliceSplitUpperOffset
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
