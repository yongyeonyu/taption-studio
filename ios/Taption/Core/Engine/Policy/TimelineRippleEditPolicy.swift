import Foundation

/// Owner-approved commercial-NLE UX candidate: ripple edit (delete-only).
///
/// Scope (owner decision "삭제시 리플만, 옵션 플래그"): when a real subtitle
/// is deleted, pull every following segment earlier by the deleted segment's
/// duration so the hole closes — the standard NLE ripple-delete. Segment
/// *move* ripple is intentionally out of scope (the existing move contract
/// has no push semantics). Boundary-drag push (`pushLeft`/`pushRight`) is
/// unchanged.
///
/// Landed dark behind a launch-frozen opt-in flag so the existing
/// simple-delete contract stays the default until the owner/manager verifies
/// the ripple feel. Set `AISS_TIMELINE_RIPPLE_ON_DELETE=1` to enable without
/// a rebuild. Clean-room reference to OpenCut's `lib/ripple` (compute/apply
/// the delete delta, shift following items) — no code imported.
nonisolated enum TimelineRippleEditPolicy {
    nonisolated static let defaultUsesRippleOnDelete = false

    /// Launch-resolved freeze (slice-0a convention): parsed once from the
    /// environment rather than on every delete.
    nonisolated static let usesRippleOnDelete: Bool = {
        guard let rawValue = getenv("AISS_TIMELINE_RIPPLE_ON_DELETE") else {
            return defaultUsesRippleOnDelete
        }
        switch String(cString: rawValue).lowercased() {
        case "0", "false", "no", "off":
            return false
        case "1", "true", "yes", "on":
            return true
        default:
            return defaultUsesRippleOnDelete
        }
    }()

    /// The (negative) time delta to shift segments after a deleted one so the
    /// gap closes. Returns nil when the span is degenerate (nothing to close).
    nonisolated static func deleteRippleDelta(
        deletedStart: TimeInterval,
        deletedEnd: TimeInterval
    ) -> TimeInterval? {
        let span = deletedEnd - deletedStart
        guard span.isFinite, span > 0.0001 else { return nil }
        return -span
    }
}
