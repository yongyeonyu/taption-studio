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

/// Temporal latch layered on top of the geometric 50% detent. The first sweep
/// can never cross directly into the destructive stage: it stays caught at the
/// split for the dwell interval, and holding through the dwell WITHOUT lifting
/// escalates to the destructive (100%) stage automatically — the same result as
/// dragging the full travel (owner 2026-07-14: reduce the old 1.0 s latch to
/// 0.5 s and make a 0.5 s hold behave exactly like the 100% move; this
/// supersedes the earlier post-dwell fresh-movement re-engagement contract).
/// Pulling back above the catch still cancels at any time.
nonisolated struct PlayheadSliceTemporalDetentState: Equatable, Sendable {
    static let dwellDuration: TimeInterval = 0.5

    private(set) var direction = 0
    private(set) var caughtAt: TimeInterval?

    /// `splitOffsetY` is the catch point and `deleteOffsetY` the first offset
    /// past the caller's own detent plateau, BOTH in the caller's offset domain
    /// (fixed finger-travel for the two-finger surface, band geometry for the
    /// handle drag) so the escalated value is guaranteed to clear that caller's
    /// downstream geometric detent.
    mutating func resolve(
        rawOffsetY: CGFloat,
        splitOffsetY: CGFloat,
        deleteOffsetY: CGFloat,
        now: TimeInterval
    ) -> CGFloat {
        let sign = rawOffsetY == 0 ? 0 : (rawOffsetY > 0 ? 1 : -1)
        let splitTravel = abs(splitOffsetY)
        let rawTravel = abs(rawOffsetY)
        guard sign != 0, splitTravel > 0, rawTravel >= splitTravel else {
            reset()
            return rawOffsetY
        }
        if direction != sign {
            reset()
            direction = sign
            caughtAt = now
            return splitOffsetY
        }
        guard let caughtAt else {
            self.caughtAt = now
            return splitOffsetY
        }
        guard now - caughtAt >= Self.dwellDuration else {
            return splitOffsetY
        }
        // Held through the dwell without lifting: resolve as if the drag had
        // traveled the full 100%.
        return sign > 0
            ? max(rawOffsetY, deleteOffsetY)
            : min(rawOffsetY, deleteOffsetY)
    }

    mutating func reset() {
        direction = 0
        caughtAt = nil
    }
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
    /// the split detent in FINGER-TRAVEL points. Without this the action path
    /// (`recordTrackpadSliceGestureAction` → `trackpadAction`) resolved delete off
    /// the raw centroid travel while the grip only *looked* like it caught at the
    /// split — so a single continuous pull slid straight into delete
    /// (owner: "50%에서 멈추는게 그렇게 어렵냐"). Routing the action through the same
    /// plateau makes the catch real: within the detent band the action stays at
    /// split, and delete only registers once the drag clearly passes the band.
    ///
    /// This stays in finger-travel points on purpose: `trackpadAction`'s split
    /// zone is finger-travel-calibrated, so the split/delete BOUNDARIES (34pt
    /// split, 34+80=114pt delete) live here. The two-finger knob's VISUAL catch
    /// is moved to the band's geometric 50% midpoint downstream by
    /// `geometricTwoFingerVisualOffsetY`, which preserves these same phase
    /// boundaries — so what the user sees (caught at 50% → split; pushed past →
    /// delete) still matches what the release commits.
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

    /// Maps a slice-handle drag translation to the knob's vertical offset.
    ///
    /// Downward (into the subtitle band): the knob follows the finger and
    /// CATCHES at the band's 50% midpoint. `maxOffsetY` is the grip→midpoint
    /// travel the caller measures from the live geometry, so the clamp to
    /// `maxOffsetY` *is* the 50% catch (owner 2026-07-11: "정확히 ... 자막세그먼트
    /// 높이의 절반 지점에서 멈추게 해" — stop at the true 50% of the segment, not the
    /// old fixed 34pt threshold). Holding past the midpoint keeps the knob
    /// pinned there; this helper never renders past the midpoint (the subtitle
    /// delete edge is resolved geometrically by `guideResolution`, which clamps
    /// to the band bottom).
    ///
    /// Upward (into the clip band): the legacy fixed finger-travel detent is
    /// retained for the diagnostic grip helpers that call this with no clip
    /// geometry; the production clip catch is geometric via
    /// `geometricTwoFingerVisualOffsetY` (two-finger) and
    /// `handleDragDetentResolution` (handle drag).
    static func playheadSliceOffsetY(translationY: CGFloat, maxOffsetY: CGFloat) -> CGFloat {
        if translationY < 0 {
            let clamped = max(-playheadSliceDeleteThreshold, translationY)
            // Legacy finger-travel detent (clip side): hold at the split
            // threshold until the drag clearly passes it.
            if clamped <= -playheadSliceSplitThreshold,
               clamped > -(playheadSliceSplitThreshold + playheadSliceSplitDetentBand) {
                return -playheadSliceSplitThreshold
            }
            return clamped
        }
        // Downward: the clamp to the grip→midpoint travel IS the geometric 50%
        // catch, so there is no early fixed-threshold plateau anymore. A short
        // segment (small `maxOffsetY`) still catches exactly at its own midpoint.
        return min(maxOffsetY, max(0, translationY))
    }

    /// Remaps a two-finger slice offset that already carries the FINGER-TRAVEL
    /// detent (`detentedActionOffsetY`: it follows the finger up to the split
    /// threshold, plateaus there, then jumps to the delete threshold) onto the
    /// target band's geometry, so the two-finger knob CATCHES at the band's true
    /// 50% midpoint instead of the fixed split-travel point (owner 2026-07-11:
    /// "지금 한 35% 정도에서 멈추는데 정확히 ... 절반 지점에서 멈추게 해"). Only the knob's
    /// rendered position moves; the committed action keeps its finger-travel
    /// detent (`trackpadAction` is finger-travel-calibrated), and because this
    /// remap preserves the gesture PHASE — approach → caught-at-midpoint →
    /// delete-edge — the knob never disagrees with the action the release
    /// commits (the original C1-1 contract: split while caught, delete only once
    /// the pull passes the detent band). Downward (positive) targets the
    /// subtitle band, upward (negative) the clip band, mirroring
    /// `guideResolution`.
    static func geometricTwoFingerVisualOffsetY(
        fingerTravelDetentedOffsetY: CGFloat,
        restingY: CGFloat,
        clipTopY: CGFloat,
        clipBottomY: CGFloat,
        subtitleTopY: CGFloat,
        subtitleBottomY: CGFloat
    ) -> CGFloat {
        let offset = fingerTravelDetentedOffsetY
        if offset > 0 {
            let topY = min(subtitleTopY, subtitleBottomY)
            let bottomY = max(subtitleTopY, subtitleBottomY)
            return geometricSliceTravel(
                fingerTravel: offset,
                midpointTravel: (topY + bottomY) / 2 - restingY,
                deleteEdgeTravel: bottomY - restingY
            )
        }
        if offset < 0 {
            let topY = min(clipTopY, clipBottomY)
            let bottomY = max(clipTopY, clipBottomY)
            return -geometricSliceTravel(
                fingerTravel: -offset,
                midpointTravel: restingY - (topY + bottomY) / 2,
                deleteEdgeTravel: restingY - topY
            )
        }
        return 0
    }

    /// Piecewise-linear remap of a non-negative finger-travel-detented magnitude
    /// onto band geometry: `playheadSliceSplitThreshold` → `midpointTravel` (the
    /// 50% catch) and `playheadSliceDeleteThreshold` → `deleteEdgeTravel` (the
    /// band's far delete edge). Continuous and monotonic; degenerate geometry
    /// (band not below/above the resting point, or midpoint at/past the delete
    /// edge) passes the finger travel through unchanged.
    private static func geometricSliceTravel(
        fingerTravel: CGFloat,
        midpointTravel: CGFloat,
        deleteEdgeTravel: CGFloat
    ) -> CGFloat {
        let split = playheadSliceSplitThreshold
        let delete = playheadSliceDeleteThreshold
        guard midpointTravel > 0,
              deleteEdgeTravel > midpointTravel,
              split > 0,
              delete > split else {
            return fingerTravel
        }
        let clamped = min(max(0, fingerTravel), delete)
        if clamped <= split {
            return clamped / split * midpointTravel
        }
        let releaseProgress = (clamped - split) / (delete - split)
        return midpointTravel + releaseProgress * (deleteEdgeTravel - midpointTravel)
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
