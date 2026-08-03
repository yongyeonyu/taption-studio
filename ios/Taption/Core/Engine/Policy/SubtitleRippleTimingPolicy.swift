import TaptionCoreEngine

/// Owner M: computes the frame move for a ripple start-time edit.
///
/// The selected segment moves as a whole — start and end shift by the same
/// (frame-quantised) delta so its length is preserved — and every following
/// segment then shifts by that same delta. This type owns only the pure frame
/// arithmetic; the view model applies it and drives the ripple + undo.
nonisolated enum SubtitleRippleTimingPolicy {
    nonisolated struct Move: Equatable, Sendable {
        let movedStartFrame: Int
        let movedEndFrame: Int
        let deltaFrames: Int

        fileprivate init(_ packageValue: TaptionCoreEngine.SubtitleRippleTimingPolicy.Move) {
            movedStartFrame = packageValue.movedStartFrame
            movedEndFrame = packageValue.movedEndFrame
            deltaFrames = packageValue.deltaFrames
        }

        init(movedStartFrame: Int, movedEndFrame: Int, deltaFrames: Int) {
            self.movedStartFrame = movedStartFrame
            self.movedEndFrame = movedEndFrame
            self.deltaFrames = deltaFrames
        }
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
        TaptionCoreEngine.SubtitleRippleTimingPolicy.move(
            currentStartFrame: currentStartFrame,
            currentEndFrame: currentEndFrame,
            requestedStartFrame: requestedStartFrame
        ).map(Move.init)
    }
}
