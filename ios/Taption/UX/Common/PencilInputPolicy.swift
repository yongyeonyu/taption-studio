import UIKit

/// Owner: while an Apple Pencil is in use, every non-Pencil touch on an editing
/// surface is a palm and must be ignored.
///
/// The load-bearing constraint: **iOS has no `UITouch.TouchType.palm`.** A
/// resting palm arrives as `.direct`, indistinguishable from a deliberate
/// finger — same type, same API surface, and `majorRadius` is too noisy to
/// separate a palm from a thumb. So palm rejection cannot be expressed as
/// "detect palm-shaped contacts"; the only reliable formulation is *"once the
/// Pencil is live, fingers stop editing"*. This type is the single place that
/// decides that, so every surface answers the question the same way.
///
/// Scope is deliberately editing-only. Chrome (buttons, menus, popups) keeps
/// accepting fingers: rejecting them there would make the app feel dead the
/// moment the user sets the Pencil down, and chrome taps are not what a palm
/// lands on.
nonisolated enum PencilInputPolicy {
    /// User escape hatch (Settings → editor). Off means the app behaves exactly
    /// as it did before this feature existed.
    nonisolated(unsafe) static var isEnabled = true

    /// Sticky for the session once the Pencil proves it is present. Sticky
    /// matters: a palm stays down between strokes, so a policy that disarmed
    /// the moment the tip lifted would re-admit the palm in every gap.
    nonisolated(unsafe) private(set) static var hasSeenPencil = false

    /// Whether non-Pencil touches are currently being rejected on editing
    /// surfaces.
    static var isActive: Bool { isEnabled && hasSeenPencil }

    /// Arms the policy from proximity rather than contact.
    ///
    /// This is what makes the feature work at all on the first stroke: the palm
    /// physically lands *before* the Pencil tip does, so a policy armed by the
    /// first Pencil *touch* would always be one contact too late and let the
    /// opening palm through. Hover (M2 iPad Pro and later) arms us while the
    /// Pencil is still approaching. On hardware without hover we fall back to
    /// `noteTouches`, and only the very first palm-before-first-tip contact can
    /// slip past.
    static func notePencilProximity() {
        hasSeenPencil = true
    }

    /// Arms the policy when a real Pencil touch is observed. Safe to call from
    /// every `touchesBegan`; it is a no-op once armed.
    static func noteTouches(_ touches: Set<UITouch>) {
        guard !hasSeenPencil else { return }
        if touches.contains(where: { $0.type == .pencil }) {
            hasSeenPencil = true
        }
    }

    /// The single predicate every editing surface asks.
    ///
    /// **Ask this at `touchesBegan` only.** `isActive` is not constant for the
    /// life of a gesture: hover can arm the policy while a finger is already
    /// down, flipping this from false to true mid-stroke. A surface that
    /// re-asks on moved/ended/cancelled will see a touch it already admitted
    /// become inadmissible, and will then skip the teardown that touch's own
    /// `touchesBegan` set up — stranding it in `activeTouches`, leaving `mode`
    /// un-reset and touch sessions stuck open forever. Decide once; afterwards
    /// let *tracked-ness* (the surface's own dictionaries) be the record of
    /// what was admitted. Gate the ACTION, never the CLEANUP.
    static func shouldIgnore(_ touch: UITouch) -> Bool {
        isActive && touch.type != .pencil
    }

    /// Convenience for `touchesBegan`: the subset an editing surface should
    /// start tracking. Returns everything when the policy is dormant.
    ///
    /// Do not use this to decide what to tear down — see `shouldIgnore`.
    static func admissible(_ touches: Set<UITouch>) -> Set<UITouch> {
        guard isActive else { return touches }
        return touches.filter { $0.type == .pencil }
    }

    /// True when a touch set contains nothing an editing surface should begin
    /// acting on. For `touchesBegan` only, for the same reason as `shouldIgnore`.
    static func rejectsAll(_ touches: Set<UITouch>) -> Bool {
        guard isActive else { return false }
        return !touches.contains { $0.type == .pencil }
    }

    /// Test seam. The stickiness above is correct in production and ruinous in
    /// a test suite, where one test arming the policy would leak into the next.
    static func resetForTesting() {
        isEnabled = true
        hasSeenPencil = false
    }
}
