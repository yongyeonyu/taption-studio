import CoreGraphics
import TaptionThemeKit

nonisolated struct PrimaryEditorPopupLayout: Equatable, Sendable {
    let compact: Bool
    let preferredSize: CGSize
    let panelSize: CGSize
    let isViewportConstrained: Bool
    let panelInset: CGFloat
    let stackSpacing: CGFloat
    let headerHeight: CGFloat
    let footerControlHeight: CGFloat
    let minimumFlexibleContentHeight: CGFloat
    let footerRestingInset: CGFloat

    var footerSupplementalInset: CGFloat {
        max(0, footerRestingInset - panelInset)
    }

    func flexibleContentHeight(preferred: CGFloat) -> CGFloat {
        max(
            minimumFlexibleContentHeight,
            PopupViewportPolicy.flexibleContentHeight(
                preferred: preferred,
                preferredPanelHeight: preferredSize.height,
                resolvedPanelHeight: panelSize.height,
                minimum: minimumFlexibleContentHeight
            ) - (isViewportConstrained ? 32 : 0)
        )
    }
}

nonisolated struct SubtitleTimeEditPopupLayout: Equatable, Sendable {
    let compact: Bool
    let preferredSize: CGSize
    let panelSize: CGSize
    let panelInset: CGFloat
    let usesVerticalEditorRows: Bool
    let contentScrolls: Bool
}

nonisolated enum PopupViewportPolicy {
    private static let settings = TaptionDesignTokenCatalog.bundled.components.settings.popup
    /// Shared outer size for the four primary editor popups: Subtitle,
    /// Auto Caption, Settings and Chapters. Their inner content may scroll,
    /// but switching menus must not resize the modal frame on the same device.
    static let primaryEditorRegularSize = CGSize(
        width: CGFloat(settings.regularWidth),
        height: CGFloat(settings.regularHeight)
    )
    static let primaryEditorCompactSize = CGSize(
        width: CGFloat(settings.compactWidth),
        height: CGFloat(settings.compactHeight)
    )
    static let primaryEditorPanelInset = CGFloat(settings.panelInset)
    static let primaryEditorConstrainedPanelInset = CGFloat(settings.constrainedPanelInset)
    static let primaryEditorStackSpacing = CGFloat(settings.stackSpacing)
    static let primaryEditorConstrainedStackSpacing = CGFloat(settings.constrainedStackSpacing)
    static let primaryEditorHeaderHeight = CGFloat(settings.headerHeight)
    static let primaryEditorFooterControlHeight = CGFloat(settings.footerHeight)
    static let primaryEditorMinimumFlexibleContentHeight = CGFloat(settings.minimumFlexibleContentHeight)
    static let primaryEditorFooterRestingInset = CGFloat(settings.footerRestingInset)

    /// The time editor is intentionally content-fitted rather than sharing the
    /// large primary-editor card. Start, End, Duration and movement controls
    /// remain visible in the regular layout; narrower viewports stack the rows
    /// and let the content scroll inside the fixed popup.
    static let subtitleTimeEditRegularSize = CGSize(width: 520, height: 520)
    static let subtitleTimeEditCompactSize = CGSize(width: 390, height: 620)
    static let subtitleTimeEditPanelInset: CGFloat = 14
    static let subtitleTimeEditCompactPanelInset: CGFloat = 8

    static func primaryEditorPreferredSize(compact: Bool) -> CGSize {
        compact ? primaryEditorCompactSize : primaryEditorRegularSize
    }

    static func subtitleTimeEditPreferredSize(compact: Bool) -> CGSize {
        compact ? subtitleTimeEditCompactSize : subtitleTimeEditRegularSize
    }

    static func subtitleTimeEditLayout(
        compact: Bool,
        viewport: CGSize
    ) -> SubtitleTimeEditPopupLayout {
        let preferredSize = subtitleTimeEditPreferredSize(compact: compact)
        let panelSize = panelSize(
            preferred: preferredSize,
            viewport: viewport,
            minimum: CGSize(width: 280, height: 240)
        )
        return SubtitleTimeEditPopupLayout(
            compact: compact,
            preferredSize: preferredSize,
            panelSize: panelSize,
            panelInset: compact ? subtitleTimeEditCompactPanelInset : subtitleTimeEditPanelInset,
            usesVerticalEditorRows: compact || panelSize.width < subtitleTimeEditRegularSize.width,
            contentScrolls: panelSize.height < preferredSize.height
        )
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

    /// One measured layout contract for Settings and every surface that opens
    /// from it. Callers may own different content, but they cannot silently
    /// diverge on compact sizing, panel inset, stack density or fixed chrome.
    /// IPHNUX1107: on iPhone the primary popups rise as a full-width bottom
    /// sheet. The width is the viewport, and the height is the preferred
    /// height capped at this share of the viewport.
    static let phoneSheetMaximumHeightFraction: CGFloat = 0.88

    static func phoneSheetPanelSize(preferred: CGSize, viewport: CGSize) -> CGSize {
        CGSize(
            width: max(1, viewport.width),
            height: max(240, min(preferred.height, viewport.height * phoneSheetMaximumHeightFraction))
        )
    }

    static func primaryEditorLayout(
        compact: Bool,
        viewport: CGSize,
        phoneSheet: Bool = false
    ) -> PrimaryEditorPopupLayout {
        let preferredSize = primaryEditorPreferredSize(compact: compact)
        let panelSize = phoneSheet
            ? phoneSheetPanelSize(preferred: preferredSize, viewport: viewport)
            : primaryEditorPanelSize(compact: compact, viewport: viewport)
        let isViewportConstrained = panelSize.width < preferredSize.width
            || panelSize.height < preferredSize.height
        return PrimaryEditorPopupLayout(
            compact: compact,
            preferredSize: preferredSize,
            panelSize: panelSize,
            isViewportConstrained: isViewportConstrained,
            panelInset: isViewportConstrained
                ? primaryEditorConstrainedPanelInset
                : primaryEditorPanelInset,
            stackSpacing: isViewportConstrained
                ? primaryEditorConstrainedStackSpacing
                : primaryEditorStackSpacing,
            headerHeight: primaryEditorHeaderHeight,
            footerControlHeight: primaryEditorFooterControlHeight,
            minimumFlexibleContentHeight: primaryEditorMinimumFlexibleContentHeight,
            footerRestingInset: primaryEditorFooterRestingInset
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
