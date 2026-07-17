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
        let usesPhoneLandscapeBudget = size.width < 1_000 && size.height < 500
        let bottomHeight = max(
            usesPhoneLandscapeBudget
                ? EditorBottomMenuLayoutMetrics.minimumPhoneHeight
                : EditorBottomMenuLayoutMetrics.minimumPadHeight,
            size.height * (usesPhoneLandscapeBudget ? 0.03 : 0.035)
        )
        let waveformHeight = usesPhoneLandscapeBudget
            ? max(36, size.height * 0.10)
            : size.height * 0.12
        // Keep the subtitle editor flush with its frame even when the top banner is visible.
        let topHorizontalInset: CGFloat = 0
        let topContentWidth = max(1, size.width - topHorizontalInset)
        let splitHandleReservedWidth = EditorLayoutSplitHandleMetrics.thickness
        let minimumVideoWidth = min(
            max(usesPhoneLandscapeBudget ? 180 : 280, topContentWidth * 0.28),
            max(1, topContentWidth - splitHandleReservedWidth - (usesPhoneLandscapeBudget ? 200 : 240))
        )
        let minimumSubtitleWidth = min(
            max(usesPhoneLandscapeBudget ? 200 : 320, topContentWidth * 0.30),
            max(1, topContentWidth - splitHandleReservedWidth - minimumVideoWidth)
        )
        let maximumSubtitleWidth = max(
            minimumSubtitleWidth,
            topContentWidth - splitHandleReservedWidth - minimumVideoWidth
        )
        let minimumSegmentsHeight = min(
            max(usesPhoneLandscapeBudget ? 96 : 220, size.height * 0.28),
            max(1, size.height - bottomHeight - waveformHeight)
        )
        let maximumTopHeight = max(1, size.height - bottomHeight - waveformHeight - minimumSegmentsHeight)
        let minimumTopHeight = min(
            max(usesPhoneLandscapeBudget ? 120 : 220, size.height * 0.30),
            maximumTopHeight
        )
        // Owner directive: the default layout parks the waveform track's
        // horizontal midline at exactly half the canvas height. The waveform
        // band stacks [ruler][track], so the track midline sits half the
        // ruler block below the band's own midY — solve
        // topHeight + waveformHeight/2 + rulerBlock/2 == height/2.
        let waveformRulerBlock = TimelineWaveformPlayheadMetrics.rulerHeight
            + TimelineWaveformPlayheadMetrics.rulerDividerHeight
        let waveformCenteredTopHeightFraction = Double(
            0.5 - (waveformHeight / 2 + waveformRulerBlock / 2) / max(1, size.height)
        )
        let defaultPreference = EditorWidgetLayoutPreference(
            subtitleWidthFraction: usesPhoneLandscapeBudget ? 0.52 : 0.60,
            topHeightFraction: waveformCenteredTopHeightFraction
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
