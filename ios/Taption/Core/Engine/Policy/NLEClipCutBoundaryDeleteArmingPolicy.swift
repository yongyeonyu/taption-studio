import CoreGraphics
import Foundation

/// Owner build 663 live regression: every clip cut was silently merged back
/// 1.4–2.2 s later. The device log shows the pattern four times in a row —
/// `nle_clip_split(frame F)` followed by
/// `nle_clip_boundary_joined(source: playhead_slice_handle_clip_boundary_delete,
/// boundary_frame: F)` — with no timeline pan in between and the owner's real
/// pan starting only 0.2–0.7 s AFTER the join.
///
/// Root cause: a cut is created at the playhead frame, and the fixed-center
/// playhead therefore sits exactly on the new seam. The seam's ✕ merge control
/// is mounted at that same X (and the playhead handle's touch shape is carved
/// out for it), so the destructive "undo the cut" affordance lands under the
/// exact pixel the user always touches to grab the timeline.
///
/// Two independent defenses, both pure here:
/// 1. ``cancelsActivationForTranslation(dx:dy:)`` — the ✕ commits only on a
///    clear tap. A touch that develops into a drag cancels the activation.
/// 2. ``isDeleteArmed(seamFrame:lastCreatedSeamFrame:lastCreatedAt:now:)`` —
///    the boundary that was JUST created keeps its delete affordance disarmed
///    for a short grace window, so the gesture immediately following the cut
///    can never undo it.
///
/// Pure/nonisolated on purpose: no UIKit, no SwiftUI, no view model.
nonisolated enum NLEClipCutBoundaryDeleteArmingPolicy {
    /// How long a freshly created cut boundary keeps its ✕ merge control
    /// disarmed. Long enough to swallow the "grab the timeline right after the
    /// cut" touch, short enough that a deliberate second tap still merges.
    static let postCutGraceInterval: TimeInterval = 0.75

    /// Movement (points, from the touch-down point inside the control) past
    /// which the touch is classified as a drag and the merge is cancelled.
    /// Matches the usual iOS tap slop rather than the control's own 26 pt hit
    /// box, so a wobbly finger still merges but a pan intent never does.
    static let tapCancelTranslation: CGFloat = 10

    enum ActivationGesture: String, Sendable {
        case tap
        case dragCancelled = "drag_cancelled"
        case disarmedGrace = "disarmed_post_cut_grace"
        case unknown
    }

    /// True when the touch travelled far enough to be a drag rather than a tap.
    static func cancelsActivationForTranslation(dx: CGFloat, dy: CGFloat) -> Bool {
        guard dx.isFinite, dy.isFinite else { return false }
        return (dx * dx + dy * dy) > (tapCancelTranslation * tapCancelTranslation)
    }

    /// Magnitude variant of ``cancelsActivationForTranslation(dx:dy:)`` for
    /// callers that already track the peak travel distance.
    static func cancelsActivation(travel: CGFloat) -> Bool {
        guard travel.isFinite else { return false }
        return travel > tapCancelTranslation
    }

    /// Whether `seamFrame`'s ✕ merge control may commit right now.
    ///
    /// Only the boundary created by the last cut is affected: every other seam
    /// stays armed, so the control remains discoverable and usable everywhere
    /// else on the timeline.
    ///
    /// Fail-open by design (returns `true`) when there is no recorded cut, the
    /// recorded seam is a different boundary, or the clock is not usable: a
    /// missing precondition must never turn a working control into a dead one.
    static func isDeleteArmed(
        seamFrame: Int,
        lastCreatedSeamFrame: Int?,
        lastCreatedAt: TimeInterval?,
        now: TimeInterval
    ) -> Bool {
        guard let lastCreatedSeamFrame,
              let lastCreatedAt,
              lastCreatedSeamFrame == seamFrame,
              now.isFinite,
              lastCreatedAt.isFinite else {
            return true
        }
        let elapsed = now - lastCreatedAt
        guard elapsed >= 0 else { return true }
        return elapsed >= postCutGraceInterval
    }

    /// Remaining grace for `seamFrame`, or `nil` when it is already armed.
    static func remainingGrace(
        seamFrame: Int,
        lastCreatedSeamFrame: Int?,
        lastCreatedAt: TimeInterval?,
        now: TimeInterval
    ) -> TimeInterval? {
        guard !isDeleteArmed(
            seamFrame: seamFrame,
            lastCreatedSeamFrame: lastCreatedSeamFrame,
            lastCreatedAt: lastCreatedAt,
            now: now
        ), let lastCreatedAt else {
            return nil
        }
        return max(0, postCutGraceInterval - (now - lastCreatedAt))
    }

    /// Milliseconds between the last recorded cut and `now`, or `-1` when no
    /// cut has been recorded. Diagnostics only.
    static func millisecondsSinceCut(
        lastCreatedAt: TimeInterval?,
        now: TimeInterval
    ) -> Int {
        guard let lastCreatedAt, lastCreatedAt.isFinite, now.isFinite else {
            return -1
        }
        return Int(((now - lastCreatedAt) * 1_000).rounded())
    }
}
