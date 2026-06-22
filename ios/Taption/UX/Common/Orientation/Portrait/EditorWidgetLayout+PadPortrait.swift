import CoreGraphics

extension EditorWidgetLayoutBuilder {
    nonisolated static func phonePortraitSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        makePhonePortraitLayout(for: size).specs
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

    nonisolated static func makePhonePortraitLayout(for size: CGSize) -> EditorPhonePortraitLayout {
        let bottomHeight = EditorBottomMenuLayoutMetrics.minimumPhoneHeight
        let videoHeight = max(210, size.height * 0.28)
        let waveformHeight = min(max(96, size.height * 0.12), 120)
        let segmentsHeight = min(max(150, size.height * 0.22), 230)
        return EditorPhonePortraitLayout(
            canvasSize: size,
            bottomHeight: bottomHeight,
            videoHeight: videoHeight,
            waveformHeight: waveformHeight,
            segmentsHeight: segmentsHeight
        )
    }
}
