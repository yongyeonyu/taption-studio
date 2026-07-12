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
