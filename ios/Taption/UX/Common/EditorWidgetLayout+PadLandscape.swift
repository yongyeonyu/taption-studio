import CoreGraphics

extension EditorWidgetLayoutBuilder {
    nonisolated static func padLandscapeSpecs(for size: CGSize, hasTopBanner: Bool) -> [EditorWidgetSpec] {
        makePadLandscapeLayout(for: size, hasTopBanner: hasTopBanner, layoutPreference: nil).specs
    }

    nonisolated static func makePadLandscapeLayout(
        for size: CGSize,
        hasTopBanner: Bool,
        layoutPreference: EditorWidgetLayoutPreference?
    ) -> EditorPadLandscapeLayout {
        let bottomHeight = max(
            EditorBottomMenuLayoutMetrics.minimumPadHeight,
            size.height * 0.035
        )
        let waveformHeight = size.height * 0.12
        // Keep the subtitle editor flush with its frame even when the top banner is visible.
        let topHorizontalInset: CGFloat = 0
        let topContentWidth = max(1, size.width - topHorizontalInset)
        let splitHandleReservedWidth = EditorLayoutSplitHandleMetrics.thickness
        let minimumVideoWidth = min(
            max(280, topContentWidth * 0.28),
            max(1, topContentWidth - splitHandleReservedWidth - 240)
        )
        let minimumSubtitleWidth = min(
            max(320, topContentWidth * 0.30),
            max(1, topContentWidth - splitHandleReservedWidth - minimumVideoWidth)
        )
        let maximumSubtitleWidth = max(
            minimumSubtitleWidth,
            topContentWidth - splitHandleReservedWidth - minimumVideoWidth
        )
        let minimumSegmentsHeight = min(max(220, size.height * 0.28), max(1, size.height - bottomHeight - waveformHeight))
        let maximumTopHeight = max(1, size.height - bottomHeight - waveformHeight - minimumSegmentsHeight)
        let minimumTopHeight = min(max(220, size.height * 0.30), maximumTopHeight)
        let defaultPreference = EditorWidgetLayoutPreference(
            subtitleWidthFraction: 0.60,
            topHeightFraction: 0.43
        )
        let resolvedPreference = layoutPreference ?? defaultPreference
        let subtitleWidth = min(
            max(topContentWidth * CGFloat(resolvedPreference.subtitleWidthFraction), minimumSubtitleWidth),
            maximumSubtitleWidth
        )
        let topHeight = min(
            max(size.height * CGFloat(resolvedPreference.topHeightFraction), minimumTopHeight),
            maximumTopHeight
        )

        return EditorPadLandscapeLayout(
            canvasSize: size,
            hasTopBanner: hasTopBanner,
            topHorizontalInset: topHorizontalInset,
            topContentWidth: topContentWidth,
            bottomHeight: bottomHeight,
            waveformHeight: waveformHeight,
            subtitleWidth: subtitleWidth,
            topHeight: topHeight,
            minSubtitleWidth: minimumSubtitleWidth,
            maxSubtitleWidth: maximumSubtitleWidth,
            minTopHeight: minimumTopHeight,
            maxTopHeight: maximumTopHeight
        )
    }
}
