import Foundation

/// Owner-approved commercial-NLE UX candidate: segment context menu.
///
/// Pure decision logic for the editor-row context menu, extracted so the
/// dispatch is unit-testable without a SwiftUI View harness (per Dex review
/// F7 — the wiring previously had no focused coverage).
nonisolated enum SubtitleSegmentContextMenuPolicy {
    /// The frame at which "Split at playhead" should split `segment`.
    ///
    /// Splits at the playhead when it sits strictly inside the segment;
    /// otherwise falls back to the segment midpoint so the action always
    /// yields a valid two-way split. `endFrame` is treated as at least
    /// `startFrame + 2` so the midpoint is always interior.
    nonisolated static func splitFrame(
        startFrame: Int,
        endFrame: Int,
        playheadFrame: Int
    ) -> Int {
        let resolvedStart = min(startFrame, endFrame)
        let resolvedEnd = max(resolvedStart + 2, max(startFrame, endFrame))
        if playheadFrame > resolvedStart && playheadFrame < resolvedEnd {
            return playheadFrame
        }
        return (resolvedStart + resolvedEnd) / 2
    }
}
