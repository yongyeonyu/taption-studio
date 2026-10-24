import CoreGraphics

/// Width/height chain for the bottom-menu `프로젝트` popup (`ProjectBrowserView`
/// presented from `ContentView.projectBrowserOverlay`).
///
/// Owner (07-29, build 667): "빨간 원 부분이 잘리는데 잘리지 않게 오른쪽으로 더
/// 이동해줘. 그리고 전체 가로폭을 늘려도 된다. 썸네일 10장 + 왼쪽 오른쪽 마진 추가해".
///
/// The clipping itself was never an offset — see `ProjectCardFilmstripMetrics`
/// for the aspect-fill minimum-width leak that made the card's content wider
/// than the card and pushed it symmetrically past both edges. This type owns the
/// rest of the chain (screen → panel → list row → card body → filmstrip) so the
/// invariant "the card's content never demands more width than the panel gives
/// it" is computable, and therefore testable, without a device.
nonisolated enum ProjectBrowserPanelLayout {
    /// Free space kept between the panel and the container edge, per side. The
    /// panel is centred, so the panel can never reach the screen edge in either
    /// orientation.
    static let screenMargin: CGFloat = 16
    /// Owner (07-29): "전체 가로폭을 늘려도 된다" — was 0.62 of the container.
    /// The card carries a filename plus two absolute container paths, so the
    /// extra width goes straight into how much of each path survives truncation.
    static let widthFraction: CGFloat = 0.72
    static let minimumWidth: CGFloat = 360
    static let heightFraction: CGFloat = 0.76
    static let minimumHeight: CGFloat = 420
    /// Mirror of `ProjectBrowserView.body`'s `.padding(TaptionDesignMetrics.roomySpacing)`. A test pins the two
    /// together so the chain below cannot drift away from the view.
    static let panelPadding: CGFloat = 18

    static func panelWidth(containerWidth: CGFloat) -> CGFloat {
        let available = max(1, containerWidth - (screenMargin * 2))
        return min(available, max(minimumWidth, containerWidth * widthFraction))
    }

    static func panelHeight(containerHeight: CGFloat) -> CGFloat {
        let available = max(1, containerHeight - (screenMargin * 2))
        return min(available, max(minimumHeight, containerHeight * heightFraction))
    }

    /// Width the list hands one project row, after the panel's own padding and
    /// the row's outer margin.
    static func rowWidth(containerWidth: CGFloat) -> CGFloat {
        max(
            0,
            panelWidth(containerWidth: containerWidth)
                - (panelPadding * 2)
                - (ProjectBrowserCardMetrics.rowOuterHorizontalMargin * 2)
        )
    }

    /// Width inside the card's own padding — what the filmstrip and every text
    /// line actually get proposed.
    static func cardContentWidth(containerWidth: CGFloat) -> CGFloat {
        max(
            0,
            rowWidth(containerWidth: containerWidth)
                - (ProjectBrowserCardMetrics.cardHorizontalPadding * 2)
        )
    }

    /// Distance from the panel's leading edge to the card content's leading
    /// edge. Must stay strictly positive: this is the margin the owner saw eaten
    /// away in 667.
    static func cardContentLeadingInset(containerWidth: CGFloat) -> CGFloat {
        panelPadding
            + ProjectBrowserCardMetrics.rowOuterHorizontalMargin
            + ProjectBrowserCardMetrics.cardHorizontalPadding
    }

    /// Leading x of the card content in panel coordinates. Negative means the
    /// card is clipped on its left — the 667 defect.
    static func cardContentLeadingEdge(containerWidth: CGFloat) -> CGFloat {
        cardContentLeadingInset(containerWidth: containerWidth)
            - ProjectCardFilmstripMetrics.horizontalOverflowPerEdge(
                availableWidth: cardContentWidth(containerWidth: containerWidth),
                thumbnailWidth: ProjectCardFilmstripMetrics.flexibleThumbnailWidth(
                    availableWidth: cardContentWidth(containerWidth: containerWidth)
                )
            )
    }

    /// Leading x of the first thumbnail in panel coordinates.
    static func filmstripLeadingEdge(containerWidth: CGFloat) -> CGFloat {
        cardContentLeadingEdge(containerWidth: containerWidth)
            + ProjectCardFilmstripMetrics.horizontalMargin
    }

    /// Per-thumbnail width the shipping (flexible) strip resolves to.
    static func thumbnailWidth(containerWidth: CGFloat) -> CGFloat {
        ProjectCardFilmstripMetrics.flexibleThumbnailWidth(
            availableWidth: cardContentWidth(containerWidth: containerWidth)
        )
    }
}
