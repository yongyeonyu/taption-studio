import CoreGraphics

extension EditorWidgetLayoutBuilder {
    nonisolated static let phoneVisibleSubtitleRowCount = 3

    nonisolated static func phonePortraitSpecs(
        for size: CGSize,
        extraSubtitleRows: Int = 0,
        topBleed: CGFloat = 0,
        rowHeight: CGFloat = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
    ) -> [EditorWidgetSpec] {
        makePhonePortraitLayout(
            for: size,
            extraSubtitleRows: extraSubtitleRows,
            topBleed: topBleed,
            rowHeight: rowHeight
        ).specs
    }

    nonisolated static func padPortraitIntegratedSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        makePadPortraitIntegratedLayout(for: size).specs
    }

    nonisolated static func makePadPortraitIntegratedLayout(for size: CGSize) -> EditorPadPortraitIntegratedLayout {
        let bottomHeight = max(EditorBottomMenuLayoutMetrics.minimumPadHeight, size.height * 0.032)
        let topHeight = max(260, size.height * 0.34)
        let waveformHeight = min(max(72, size.height * 0.07), 104)
        let segmentsY = topHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        let segmentsHeight = max(220, size.height - bottomHeight - segmentsY)
        return EditorPadPortraitIntegratedLayout(
            canvasSize: size,
            topHeight: topHeight,
            subtitleWidth: size.width * 0.58,
            waveformHeight: waveformHeight,
            segmentsHeight: segmentsHeight,
            bottomHeight: bottomHeight
        )
    }

    /// Smallest VISIBLE preview (below the status-bar bleed) the handle may leave.
    nonisolated static let phoneMinimumVideoHeight: CGFloat = 120

    /// Most rows the handle can hand over before the visible preview would drop
    /// under `phoneMinimumVideoHeight`; the handle and the layout share it so
    /// the handle never has a dead zone.
    nonisolated static func phoneAffordableExtraRows(
        for size: CGSize,
        topBleed: CGFloat = 0,
        rowHeight: CGFloat = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
    ) -> Int {
        let bleed = max(0, topBleed)
        let visibleBase = max(160, (size.height - bleed) * 0.27)
        guard rowHeight > 0 else { return 0 }
        return max(0, Int((visibleBase - phoneMinimumVideoHeight) / rowHeight))
    }

    nonisolated static func makePhonePortraitLayout(
        for size: CGSize,
        extraSubtitleRows: Int = 0,
        topBleed: CGFloat = 0,
        rowHeight: CGFloat = SubtitleEditorPanelLayoutMetrics.singleLineRowHeight
    ) -> EditorPhonePortraitLayout {
        let bottomHeight = EditorBottomMenuLayoutMetrics.minimumPhoneHeight
        // IPHN019A1 stage 4: when the canvas also covers the top safe area (the
        // Dynamic Island strip), the preview takes exactly that extra height, so
        // every widget below keeps its screen position.
        let bleed = max(0, topBleed)
        let baseVideoHeight = max(160, (size.height - bleed) * 0.27) + bleed
        // The handle trades preview height for whole subtitle rows.
        let affordableRows = phoneAffordableExtraRows(
            for: size, topBleed: bleed, rowHeight: rowHeight
        )
        let extraRows = max(0, min(extraSubtitleRows, affordableRows))
        let videoHeight = baseVideoHeight - CGFloat(extraRows) * rowHeight
        // IPHN019A1 stage 4: the panel's top rail (filename row) lives inside
        // this height, so the rail is added on top of the three rows; before,
        // only about two rows were visible and the transport pill hid the rest.
        let subtitleEditorHeight = EditorTopChromePresentation.topMenuBarHeight
            + rowHeight * CGFloat(phoneVisibleSubtitleRowCount + extraRows)
        let waveformHeight = min(max(64, size.height * 0.105), 104)
        let availableSegmentsHeight = max(
            1,
            size.height
                - bottomHeight
                - videoHeight
                - subtitleEditorHeight
                - waveformHeight
                - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        )
        let segmentsHeight = availableSegmentsHeight
        return EditorPhonePortraitLayout(
            canvasSize: size,
            bottomHeight: bottomHeight,
            videoHeight: videoHeight,
            subtitleEditorHeight: subtitleEditorHeight,
            waveformHeight: waveformHeight,
            segmentsHeight: segmentsHeight
        )
    }
}
