import CoreGraphics

nonisolated enum PopupViewportPolicy {
    static func panelSize(
        preferred: CGSize,
        viewport: CGSize,
        horizontalMargin: CGFloat = 24,
        verticalMargin: CGFloat = 24,
        minimum: CGSize = CGSize(width: 280, height: 240)
    ) -> CGSize {
        let availableWidth = max(1, viewport.width - max(0, horizontalMargin))
        let availableHeight = max(1, viewport.height - max(0, verticalMargin))
        return CGSize(
            width: min(preferred.width, max(minimum.width, availableWidth)),
            height: min(preferred.height, max(minimum.height, availableHeight))
        )
    }

    /// Bottom inset for a popup's fixed-height scrolling content.
    ///
    /// A scroll region that ends flush with the panel edge leaves its last row
    /// touching (or, when the footer is overlaid on the panel, hidden behind)
    /// the bottom menu. The inset is the overlaid footer band plus a resting
    /// margin, so scrolling to the end always exposes the final row completely.
    static func scrollContentBottomInset(
        overlaidFooterHeight: CGFloat,
        baseMargin: CGFloat = 12
    ) -> CGFloat {
        max(0, baseMargin) + max(0, overlaidFooterHeight)
    }

    static func flexibleContentHeight(
        preferred: CGFloat,
        preferredPanelHeight: CGFloat,
        resolvedPanelHeight: CGFloat,
        minimum: CGFloat
    ) -> CGFloat {
        max(
            max(1, minimum),
            preferred - max(0, preferredPanelHeight - resolvedPanelHeight)
        )
    }
}
