import CoreGraphics

extension EditorWidgetLayoutBuilder {
    // ui357-B1: 16:9 fallback for an unloaded / invalid source aspect ratio.
    nonisolated static let padLandscapeDefaultVideoAspectRatio: CGFloat = 16.0 / 9.0

    nonisolated static func resolvedPadLandscapeVideoAspectRatio(
        _ sourceAspectRatio: CGFloat?
    ) -> CGFloat {
        guard let sourceAspectRatio,
              sourceAspectRatio.isFinite,
              sourceAspectRatio > 0 else {
            return padLandscapeDefaultVideoAspectRatio
        }
        return sourceAspectRatio
    }

    nonisolated static func padLandscapeSpecs(for size: CGSize, hasTopBanner: Bool) -> [EditorWidgetSpec] {
        makePadLandscapeLayout(for: size, hasTopBanner: hasTopBanner, layoutPreference: nil).specs
    }

    nonisolated static func makePadLandscapeLayout(
        for size: CGSize,
        hasTopBanner: Bool,
        layoutPreference: EditorWidgetLayoutPreference?,
        sourceAspectRatio: CGFloat? = nil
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
        let waveformRulerBlock = TimelineWaveformPlayheadMetrics.rulerHeight
            + TimelineWaveformPlayheadMetrics.rulerDividerHeight
        let phoneWaveformCenteredTopHeightFraction = Double(
            0.5 - (waveformHeight / 2 + waveformRulerBlock / 2) / max(1, size.height)
        )
        // Owner 2026-07-18: normal-mode default is an exact 50% split. The
        // subtitle scroll rail, fixed-center playhead/tail and ㄴ handle all
        // share this center X. The player height then follows the loaded source
        // aspect so the half-width video fills without outer margins or a black
        // letterbox (16:9 fallback while unloaded).
        let resolvedVideoAspectRatio = resolvedPadLandscapeVideoAspectRatio(sourceAspectRatio)
        let centeredSubtitleWidth = max(
            1,
            (topContentWidth - splitHandleReservedWidth) / 2
        )
        let centeredVideoWidth = max(
            1,
            topContentWidth - splitHandleReservedWidth - centeredSubtitleWidth
        )
        let aspectMatchedTopHeight = centeredVideoWidth / resolvedVideoAspectRatio + 12
        let defaultTopHeight = min(
            max(aspectMatchedTopHeight, minimumTopHeight),
            maximumTopHeight
        )
        let heightMatchedSubtitleFraction = Double(
            centeredSubtitleWidth / max(1, topContentWidth)
        )
        let defaultPreference = EditorWidgetLayoutPreference(
            subtitleWidthFraction: usesPhoneLandscapeBudget ? 0.52 : heightMatchedSubtitleFraction,
            topHeightFraction: usesPhoneLandscapeBudget
                ? phoneWaveformCenteredTopHeightFraction
                : Double(defaultTopHeight / max(1, size.height))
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
