import Foundation

/// WAVJMP1129: decides whether the clip body's Button action may run its
/// select-and-seek-to-clip-start route.
///
/// The clip body is a `Button` with a high-priority tap and a simultaneous
/// body pan. A short tap is consumed by the tap gesture, so the Button action
/// fires on its own only for an accessibility activation, or when a drag that
/// moved the timeline is released inside the clip. In the second case the
/// action used to seek to the clip's first frame, so releasing a drag over the
/// first clip threw the playhead back to 0.
nonisolated enum NLEClipBodyButtonActionPolicy {
    /// How long after a body pan ends its release still counts as that pan.
    static let panReleaseWindow: TimeInterval = 0.5

    static func runsClipStartSeek(
        isBodyPanActive: Bool,
        lastBodyPanEndedAt: TimeInterval?,
        now: TimeInterval
    ) -> Bool {
        if isBodyPanActive { return false }
        guard let lastBodyPanEndedAt else { return true }
        let elapsed = now - lastBodyPanEndedAt
        return elapsed < 0 || elapsed > panReleaseWindow
    }
}
