import CoreGraphics
import Foundation

/// Policy for the "초록콩" (green bean) — the fluorescent-green playhead split
/// circle on the slice-target band (fixed green for normal/selected states in
/// UX-2026-05-27-07; the same circle turns purple while moving, the "보라콩").
///
/// Current owner contract (2026-07-15): the bean rests at the common playhead
/// center regardless of clip/subtitle selection. The first target midpoint is
/// a strong 50% catch; a stationary 0.5-second hold promotes to the destructive
/// edge. A hard sweep cannot bypass the dwell. Reversing direction catches at
/// the common center for the same 0.5 seconds, and release there is a no-op.
nonisolated enum PlayheadSelectionBeanPhase: String, Equatable, Sendable {
    /// No slice drag in flight — the bean rests at the common playhead center.
    case resting
    /// Drag in flight but the knob has not reached the 50% catch point yet.
    case approaching
    /// The strong magnet holds the bean at the 50% midpoint.
    case magnetSnapped = "magnet_snapped"
    /// The 0.5-second catch dwell completed — release deletes/merges.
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
    /// Geometric catch band shared by the handle and two-finger surfaces. Time,
    /// not extra force, controls destructive promotion.
    static let magnetSnapWindow: CGFloat = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand

    /// Post-dwell travel represented by the resolved temporal offset.
    static let deletePushTravel: CGFloat = magnetSnapWindow

    /// Clip/subtitle selection no longer moves the bean into a different band.
    /// Direction alone chooses the edit while the bean starts on the common
    /// playhead center.
    static func restingCenterY(playheadCenterY: CGFloat) -> CGFloat {
        playheadCenterY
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
