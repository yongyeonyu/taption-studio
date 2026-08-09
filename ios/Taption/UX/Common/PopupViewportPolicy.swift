import CoreGraphics

nonisolated enum PopupViewportPolicy {
    /// Shared outer size for the four primary editor popups: Subtitle,
    /// Auto Caption, Settings and Chapters. Their inner content may scroll,
    /// but switching menus must not resize the modal frame on the same device.
    static let primaryEditorRegularSize = CGSize(width: 720, height: 640)
    static let primaryEditorCompactSize = CGSize(width: 390, height: 638)

    static func primaryEditorPreferredSize(compact: Bool) -> CGSize {
        compact ? primaryEditorCompactSize : primaryEditorRegularSize
    }

    static func primaryEditorPanelSize(
        compact: Bool,
        viewport: CGSize
    ) -> CGSize {
        panelSize(
            preferred: primaryEditorPreferredSize(compact: compact),
            viewport: viewport
        )
    }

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

    /// Height a popup's scrolling section may occupy inside a fixed-height panel.
    ///
    /// `reservedHeight` is every fixed row, padding and stack gap that shares the
    /// panel column with the scroll region. A scroll region taller than the
    /// remainder pushes the surrounding stack past the panel frame; the panel
    /// clips that overflow, and the clipped band can never be reached, because
    /// the scroll viewport itself extends into it. A bottom inset cannot repair
    /// that — it only moves content inside a viewport that is already cut off.
    static func scrollViewportHeight(
        panelHeight: CGFloat,
        reservedHeight: CGFloat,
        minimum: CGFloat = 44
    ) -> CGFloat {
        max(max(0, minimum), panelHeight - max(0, reservedHeight))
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
