import Foundation

/// Owner M: computes the frame move for a ripple start-time edit.
///
/// The selected segment moves as a whole — start and end shift by the same
/// (frame-quantised) delta so its length is preserved — and every following
/// segment then shifts by that same delta. This type owns only the pure frame
/// arithmetic; the view model applies it and drives the ripple + undo.
nonisolated enum SubtitleRippleTimingPolicy {
    nonisolated struct Move: Equatable, Sendable {
        var movedStartFrame: Int
        var movedEndFrame: Int
        var deltaFrames: Int
    }

    /// Returns the resolved move, or `nil` when the effective delta is zero
    /// (e.g. the requested start clamps back to the current start at frame 0).
    /// `requestedStartFrame` is clamped to `>= 0`; the delta is recomputed from
    /// the clamped value so the following-segment shift stays in lockstep.
    nonisolated static func move(
        currentStartFrame: Int,
        currentEndFrame: Int,
        requestedStartFrame: Int
    ) -> Move? {
        let clampedStartFrame = max(0, requestedStartFrame)
        let deltaFrames = clampedStartFrame - currentStartFrame
        guard deltaFrames != 0 else { return nil }
        // Length is preserved: movedEnd - movedStart == currentEnd - currentStart.
        return Move(
            movedStartFrame: clampedStartFrame,
            movedEndFrame: currentEndFrame + deltaFrames,
            deltaFrames: deltaFrames
        )
    }
}
