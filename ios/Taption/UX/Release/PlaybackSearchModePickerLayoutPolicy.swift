import CoreGraphics

/// PLAYRT1129: where the fast/precise search buttons sit next to the transport
/// pill: on its collision-safe side (the same side as the fast-search guide),
/// stacked outward so nothing overlaps: pill, fast-search guide, buttons.
nonisolated enum PlaybackSearchModePickerLayoutPolicy {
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
}
