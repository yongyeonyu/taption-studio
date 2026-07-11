import CoreGraphics
import Foundation

/// Policy for the "초록콩" (green bean) — the fluorescent-green playhead split
/// circle on the slice-target band (fixed green for normal/selected states in
/// UX-2026-05-27-07; the same circle turns purple while moving, the "보라콩").
///
/// Owner redesign (2026-07-11, KPD-145 queue (c)): "초록콩 재설계(선택 세그먼트/
/// 클립의 50% 위치+강자석 스냅+한 번 더 밀면 삭제)". Interpreted as:
///   1. The bean RESTS at the 50% midpoint of the selected slice-edit target's
///      band — the subtitle segment band for the subtitle edit target, the clip
///      (waveform) band for the clip edit target — instead of appearing only
///      mid-slice.
///   2. Dragging the playhead handle toward the bean snaps with a strong magnet
///      ("딱 강력 자석"): within `magnetSnapWindow` points of finger travel past
///      the 50% point the bean holds exactly at the midpoint
///      (`SubtitleSegmentSliceGesture.handleDragDetentResolution`).
///   3. One further deliberate push past the magnet window ("한번 더 밀면
///      지우는 동작") arms DELETE; releasing commits it through the existing
///      playhead-slice delete actions (subtitle delete / clip boundary delete),
///      keeping undo and automation logging standard.
nonisolated enum PlayheadSelectionBeanPhase: String, Equatable, Sendable {
    /// No slice drag in flight — the bean rests at the target's 50% midpoint.
    case resting
    /// Drag in flight but the knob has not reached the 50% catch point yet.
    case approaching
    /// The strong magnet holds the bean at the 50% midpoint.
    case magnetSnapped = "magnet_snapped"
    /// The drag pushed deliberately past the magnet — release deletes.
    case deleteArmed = "delete_armed"
}

/// Identity of the target the bean is anchored to, for diagnostics: which kind
/// of target and the temporal midpoint (in timeline frames) of the selected
/// segment/clip the bean acts on.
nonisolated struct PlayheadSelectionBeanAnchor: Equatable, Sendable {
    let targetKind: TimelineSliceEditTarget
    let midpointFrame: Int
}

nonisolated enum PlayheadSelectionBeanPolicy {
    /// Finger travel past the 50% point that the magnet absorbs before letting
    /// go. Same width as the two-finger split detent band so both slice
    /// surfaces share one "딱" feel (kept in lockstep by a unit test).
    static let magnetSnapWindow: CGFloat = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand

    /// Travel past the 50% point at which the push arms delete. Escaping the
    /// magnet IS the deliberate second push — mirrors `detentedActionOffsetY`,
    /// whose plateau ends exactly at the delete threshold.
    static let deletePushTravel: CGFloat = magnetSnapWindow

    /// The bean's resting center: the 50% midpoint of the selected slice-edit
    /// target's band.
    static func restingCenterY(
        editTarget: TimelineSliceEditTarget,
        clipTopY: CGFloat,
        clipBottomY: CGFloat,
        subtitleTopY: CGFloat,
        subtitleBottomY: CGFloat
    ) -> CGFloat {
        switch editTarget {
        case .clip:
            return (min(clipTopY, clipBottomY) + max(clipTopY, clipBottomY)) / 2
        case .subtitle:
            return (min(subtitleTopY, subtitleBottomY) + max(subtitleTopY, subtitleBottomY)) / 2
        }
    }

    /// Temporal 50% midpoint of the selected segment/clip, for diagnostics.
    static func midpointFrame(startFrame: Int, endFrame: Int) -> Int {
        let lower = min(startFrame, endFrame)
        let upper = max(startFrame, endFrame)
        return lower + (upper - lower) / 2
    }

    /// Pure state machine over the finger's travel past the 50% catch point
    /// (`PlayheadHandleDragDetentResolution.travelPastMidpoint`).
    static func phase(
        travelPastMidpoint: CGFloat?,
        isDragging: Bool
    ) -> PlayheadSelectionBeanPhase {
        guard isDragging, let travelPastMidpoint else { return .resting }
        if travelPastMidpoint < 0 { return .approaching }
        if travelPastMidpoint < deletePushTravel { return .magnetSnapped }
        return .deleteArmed
    }

    /// Transition-only logging contract (owner directive): a diagnostics row is
    /// emitted only when the phase actually changes and the change involves the
    /// magnet or the delete arm — never per drag tick, and never for
    /// resting↔approaching churn below the catch point.
    static func isLoggablePhaseTransition(
        from previousPhase: PlayheadSelectionBeanPhase,
        to nextPhase: PlayheadSelectionBeanPhase
    ) -> Bool {
        guard previousPhase != nextPhase else { return false }
        return previousPhase == .magnetSnapped
            || previousPhase == .deleteArmed
            || nextPhase == .magnetSnapped
            || nextPhase == .deleteArmed
    }
}
