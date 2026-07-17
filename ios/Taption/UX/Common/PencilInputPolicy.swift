import UIKit

/// Owner: while an Apple Pencil is in use, every non-Pencil touch on an editing
/// surface is a palm and must be ignored.
///
/// The load-bearing constraint: **iOS has no `UITouch.TouchType.palm`.** A
/// resting palm arrives as `.direct`, indistinguishable from a deliberate
/// finger — same type, same API surface, and `majorRadius` is too noisy to
/// separate a palm from a thumb. So palm rejection cannot be expressed as
/// "detect palm-shaped contacts"; the only reliable formulation is *"while the
/// Pencil is live, fingers stop editing"*. This type is the single place that
/// decides that, so every surface answers the question the same way.
///
/// Scope is deliberately editing-only. Chrome (buttons, menus, popups) keeps
/// accepting fingers: rejecting them there would make the app feel dead the
/// moment the user sets the Pencil down, and chrome taps are not what a palm
/// lands on.
nonisolated enum PencilInputPolicy {
    /// Programmatic kill switch (test/debug seam — no user-facing toggle is
    /// wired today). Off means the app behaves exactly as it did before this
    /// feature existed.
    nonisolated(unsafe) static var isEnabled = true

    /// How long after the last observed Pencil activity fingers stay
    /// suppressed. "Live" must outlast the gaps BETWEEN strokes — a palm stays
    /// down there — but it must also END: an earlier cut armed
    /// sticky-for-session, and one Pencil contact killed finger editing
    /// everywhere (timeline, trackpad, volume, 2/3-finger undo) until app
    /// relaunch. Pencil put away → fingers return after this window.
    /// Owner (07-18, conservative retune): 2s — long enough to cover
    /// stroke gaps, short enough that fingers come back fast. Palm gating
    /// also now applies ONLY to the segment editing canvases; navigation
    /// surfaces (trackpad, rows, volume, undo gestures) always accept
    /// fingers and merely feed `noteTouches` so the window stays fresh.
    static let armingWindowSeconds: TimeInterval = 2

    nonisolated(unsafe) private static var lastPencilActivityUptime: TimeInterval?

    /// Whether non-Pencil touches are currently being rejected on editing
    /// surfaces.
    static var isActive: Bool {
        guard isEnabled, let lastPencilActivityUptime else { return false }
        return ProcessInfo.processInfo.systemUptime - lastPencilActivityUptime
            < armingWindowSeconds
    }

    /// Arms/refreshes the policy from proximity rather than contact (hover on
    /// M2 iPad Pro and later — the palm physically lands before the tip, so
    /// contact-only arming is one contact too late for the opening stroke).
    /// Currently unwired at runtime; kept as the seam a future hover layer
    /// calls when it lands.
    static func notePencilProximity() {
        lastPencilActivityUptime = ProcessInfo.processInfo.systemUptime
    }

    /// Refreshes the policy on every observed Pencil touch. Safe to call from
    /// every `touchesBegan` — refreshing (not just first-arming) is what makes
    /// the window track the whole Pencil session instead of only its start.
    static func noteTouches(_ touches: Set<UITouch>) {
        if touches.contains(where: { $0.type == .pencil }) {
            lastPencilActivityUptime = ProcessInfo.processInfo.systemUptime
        }
    }

    /// The single predicate every editing surface asks.
    ///
    /// **Ask this at `touchesBegan` only.** `isActive` is not constant for the
    /// life of a gesture: a Pencil touch elsewhere can arm the policy while a
    /// finger is already down, flipping this from false to true mid-stroke. A
    /// surface that re-asks on moved/ended/cancelled will see a touch it
    /// already admitted become inadmissible, and will then skip the teardown
    /// that touch's own `touchesBegan` set up — stranding it in
    /// `activeTouches`, leaving `mode` un-reset and touch sessions stuck open
    /// forever. Decide once; afterwards let *tracked-ness* (the surface's own
    /// dictionaries) be the record of what was admitted. Gate the ACTION,
    /// never the CLEANUP.
    static func shouldIgnore(_ touch: UITouch) -> Bool {
        isActive && touch.type != .pencil
    }

    /// Gesture-recognizer delegate helper: notes the touch (so Pencil contact
    /// arms/refreshes the window even when this surface is touched first) and
    /// answers whether the recognizer should receive it. One call keeps every
    /// delegate's arming + gating identical.
    static func shouldReceive(_ touch: UITouch) -> Bool {
        noteTouches([touch])
        return !shouldIgnore(touch)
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

    /// Test seam. Arming decay is correct in production and ruinous in a test
    /// suite, where one test arming the policy would leak into the next.
    static func resetForTesting() {
        isEnabled = true
        lastPencilActivityUptime = nil
    }
}
