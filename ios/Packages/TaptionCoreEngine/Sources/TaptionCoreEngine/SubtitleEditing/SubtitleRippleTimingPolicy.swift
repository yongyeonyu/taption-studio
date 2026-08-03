/// Pure frame arithmetic for a ripple start-time edit.
///
/// The selected subtitle moves as a whole and preserves its frame length. The
/// returned delta is the exact value that callers apply to following rows.
public enum SubtitleRippleTimingPolicy {
    @frozen
    public struct Move: Equatable, Sendable {
        public let movedStartFrame: Int
        public let movedEndFrame: Int
        public let deltaFrames: Int

        public init(
            movedStartFrame: Int,
            movedEndFrame: Int,
            deltaFrames: Int
        ) {
            self.movedStartFrame = movedStartFrame
            self.movedEndFrame = movedEndFrame
            self.deltaFrames = deltaFrames
        }
    }

    /// Resolves a whole-segment move, or returns `nil` when clamping produces
    /// no effective frame delta.
    public static func move(
        currentStartFrame: Int,
        currentEndFrame: Int,
        requestedStartFrame: Int
    ) -> Move? {
        let clampedStartFrame = max(0, requestedStartFrame)
        let (deltaFrames, deltaOverflow) = clampedStartFrame
            .subtractingReportingOverflow(currentStartFrame)
        guard !deltaOverflow else { return nil }
        guard deltaFrames != 0 else { return nil }
        let (movedEndFrame, endOverflow) = currentEndFrame
            .addingReportingOverflow(deltaFrames)
        guard !endOverflow else { return nil }
        return Move(
            movedStartFrame: clampedStartFrame,
            movedEndFrame: movedEndFrame,
            deltaFrames: deltaFrames
        )
    }
}
