import CoreGraphics

/// PLAYRT1129: which side of 1x the playback rate is on.
nonisolated enum PlaybackRateDirection: Equatable, Sendable {
    case faster
    case slower
}

/// PLAYRT1129: pure playback-rate rules for the transport's faster/slower
/// buttons and the trackpad slide that adjusts the rate while playing.
///
/// A button picks a band and its default step; tapping the active button
/// again returns to 1x. Sliding right raises the rate one step per
/// `pointsPerStep`, sliding left lowers it, and the rate never leaves the
/// band the button chose.
nonisolated enum PlaybackRatePolicy {
    static let normalRate: Float = 1
    static let fasterSteps: [Float] = [1.25, 1.5, 1.75, 2]
    static let slowerSteps: [Float] = [0.25, 0.5, 0.75]
    static let fasterDefault: Float = 1.5
    static let slowerDefault: Float = 0.5
    /// Horizontal trackpad travel for one rate step.
    static let pointsPerStep: CGFloat = 36

    static func steps(for direction: PlaybackRateDirection) -> [Float] {
        direction == .faster ? fasterSteps : slowerSteps
    }

    static func defaultRate(for direction: PlaybackRateDirection) -> Float {
        direction == .faster ? fasterDefault : slowerDefault
    }

    static func direction(of rate: Float) -> PlaybackRateDirection? {
        if rate > normalRate + 0.001 { return .faster }
        if rate < normalRate - 0.001 { return .slower }
        return nil
    }

    static func rateAfterTapping(
        _ direction: PlaybackRateDirection,
        current: Float
    ) -> Float {
        self.direction(of: current) == direction
            ? normalRate
            : defaultRate(for: direction)
    }

    /// The rate after a horizontal slide of `translation` points that began
    /// at `anchorRate`. At 1x there is no band, so the rate stays 1x.
    static func rate(
        afterSliding translation: CGFloat,
        from anchorRate: Float
    ) -> Float {
        guard let direction = direction(of: anchorRate) else { return normalRate }
        let band = steps(for: direction)
        let anchorIndex = nearestIndex(of: anchorRate, in: band)
        let stepDelta = Int((translation / pointsPerStep).rounded(.towardZero))
        let index = min(band.count - 1, max(0, anchorIndex + stepDelta))
        return band[index]
    }

    private static func nearestIndex(of rate: Float, in band: [Float]) -> Int {
        band.indices.min { abs(band[$0] - rate) < abs(band[$1] - rate) } ?? 0
    }
}

/// PLAYRT1129: where the faster/slower stack and the rate guide sit next to
/// the transport pill. Both go on the pill's collision-safe side (the same
/// side as the fast-search guide), stacked outward so nothing overlaps:
/// pill, fast-search guide (when shown), rate buttons, rate guide.
nonisolated enum PlaybackRateButtonLayoutPolicy {
    static let stackPadding: CGFloat = 4

    static func stackHeight(buttonSize: CGFloat, spacing: CGFloat) -> CGFloat {
        buttonSize * 2 + spacing + stackPadding * 2
    }

    private static func fastGuideExtent(_ isVisible: Bool) -> CGFloat {
        isVisible
            ? PlaybackShuttleGuideLayoutPolicy.guideHeight
                + PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
            : 0
    }

    /// Offset of the stack overlay aligned to the play button's top (above)
    /// or bottom (below) edge. `buttonInset` is the pill's inner padding
    /// between its edge and the button.
    static func stackOffset(
        isAbove: Bool,
        buttonSize: CGFloat,
        spacing: CGFloat,
        buttonInset: CGFloat,
        fastGuideVisible: Bool
    ) -> CGFloat {
        let distance = buttonInset
            + PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
            + fastGuideExtent(fastGuideVisible)
            + stackHeight(buttonSize: buttonSize, spacing: spacing)
        return isAbove ? -distance : distance
    }

    /// Global center Y of the stack for a Play button spanning
    /// `playButtonMinY...playButtonMaxY`, same geometry as `stackOffset`.
    static func stackCenterY(
        playButtonMinY: CGFloat,
        playButtonMaxY: CGFloat,
        isAbove: Bool,
        buttonSize: CGFloat,
        spacing: CGFloat,
        buttonInset: CGFloat,
        fastGuideVisible: Bool
    ) -> CGFloat {
        let half = stackHeight(buttonSize: buttonSize, spacing: spacing) / 2
        let offset = stackOffset(
            isAbove: isAbove,
            buttonSize: buttonSize,
            spacing: spacing,
            buttonInset: buttonInset,
            fastGuideVisible: fastGuideVisible
        )
        return isAbove
            ? playButtonMinY + offset + half
            : playButtonMaxY + offset - half
    }

    /// Offset of the rate guide overlay aligned to the pill's top or bottom
    /// edge, just beyond the button stack.
    static func guideOffset(
        isAbove: Bool,
        buttonSize: CGFloat,
        spacing: CGFloat,
        fastGuideVisible: Bool
    ) -> CGFloat {
        let margin = PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
        let distance = margin
            + fastGuideExtent(fastGuideVisible)
            + stackHeight(buttonSize: buttonSize, spacing: spacing)
            + margin
            + PlaybackShuttleGuideLayoutPolicy.guideHeight
        return isAbove ? -distance : distance
    }
}
