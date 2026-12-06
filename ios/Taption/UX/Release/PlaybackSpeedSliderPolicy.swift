import CoreGraphics

/// SPDSLD1205: pure rules of the playback speed slider that a one-second hold
/// on Play shows next to the transport.
///
/// The stops are evenly spaced from `minimumRate` to `maximumRate`. The right
/// end is always the fastest and the left end the slowest: the slider never
/// reads the trackpad direction setting or the layout direction.
nonisolated enum PlaybackSpeedSliderPolicy {
    static let normalRate: Float = 1
    /// One stop. Every rate is a whole multiple of it, so 1x is an exact stop.
    static let rateStep: Float = 0.1
    static let minimumStop = 1
    static let maximumStop = 40
    static let stopCount = maximumStop - minimumStop + 1
    static var minimumRate: Float { rate(atIndex: 0) }
    static var maximumRate: Float { rate(atIndex: stopCount - 1) }
    static var normalIndex: Int { index(of: normalRate) }

    static func rate(atIndex index: Int) -> Float {
        let clamped = min(stopCount - 1, max(0, index))
        return Float(minimumStop + clamped) / 10
    }

    /// Index of the stop nearest to `rate`.
    static func index(of rate: Float) -> Int {
        guard rate.isFinite else { return index(of: normalRate) }
        let stop = Int((rate / rateStep).rounded())
        return min(maximumStop, max(minimumStop, stop)) - minimumStop
    }

    /// The nearest stop inside the supported range.
    static func snapped(_ rate: Float) -> Float {
        self.rate(atIndex: index(of: rate))
    }

    /// The rate under a touch at `x` on a track `trackWidth` wide whose left
    /// edge is x = 0. Left of the track is the slowest stop, right of it the
    /// fastest.
    static func rate(atX x: CGFloat, trackWidth: CGFloat) -> Float {
        guard trackWidth > 0, x.isFinite else { return normalRate }
        let fraction = min(1, max(0, x / trackWidth))
        return rate(atIndex: Int((fraction * CGFloat(stopCount - 1)).rounded()))
    }

    /// Where the stop of `rate` sits on the track, measured from its left edge.
    static func x(of rate: Float, trackWidth: CGFloat) -> CGFloat {
        x(ofIndex: index(of: rate), trackWidth: trackWidth)
    }

    static func x(ofIndex index: Int, trackWidth: CGFloat) -> CGFloat {
        guard stopCount > 1 else { return trackWidth / 2 }
        return trackWidth * CGFloat(index) / CGFloat(stopCount - 1)
    }

    /// Whole rates get a taller, labelled tick.
    static func isMajorStop(_ index: Int) -> Bool {
        (minimumStop + index).isMultiple(of: 10)
    }

    static func label(for rate: Float) -> String {
        let tenths = minimumStop + index(of: rate)
        return "x\(tenths / 10).\(tenths % 10)"
    }
}

/// SPDSLD1205: where the speed slider sits. It goes on the transport pill's
/// collision-safe side (below it when the bottom menu is at the top), centred
/// under Play and kept inside the editor.
nonisolated enum PlaybackSpeedSliderLayoutPolicy {
    static let height: CGFloat = 64
    static let horizontalInset: CGFloat = 22
    static let screenMargin: CGFloat = 12
    /// Finger travel for one stop when the editor is wide enough.
    static let preferredPointsPerStop: CGFloat = 16

    static func width(availableWidth: CGFloat) -> CGFloat {
        let preferred = preferredPointsPerStop
            * CGFloat(PlaybackSpeedSliderPolicy.stopCount - 1)
            + horizontalInset * 2
        return max(horizontalInset * 2 + 1, min(preferred, availableWidth - screenMargin * 2))
    }

    static func trackWidth(sliderWidth: CGFloat) -> CGFloat {
        max(1, sliderWidth - horizontalInset * 2)
    }

    /// Centre X in the editor root: under Play, pushed inside the margins.
    static func centerX(
        playButtonMidX: CGFloat,
        sliderWidth: CGFloat,
        availableWidth: CGFloat
    ) -> CGFloat {
        let half = sliderWidth / 2
        let lower = screenMargin + half
        let upper = availableWidth - screenMargin - half
        guard lower <= upper else { return availableWidth / 2 }
        return min(upper, max(lower, playButtonMidX))
    }

    /// Centre Y for a Play button spanning `playButtonMinY...playButtonMaxY`.
    /// `buttonInset` is the pill's padding between its edge and the button;
    /// the fast-search guide, when shown, stays between the pill and the slider.
    static func centerY(
        playButtonMinY: CGFloat,
        playButtonMaxY: CGFloat,
        isAbove: Bool,
        buttonInset: CGFloat,
        fastGuideVisible: Bool
    ) -> CGFloat {
        let margin = PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
        let guide = fastGuideVisible
            ? PlaybackShuttleGuideLayoutPolicy.guideHeight + margin
            : 0
        let gap = buttonInset + margin + guide + height / 2
        return isAbove ? playButtonMinY - gap : playButtonMaxY + gap
    }
}
