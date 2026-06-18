import CoreGraphics
import Foundation

nonisolated enum EditorLayoutSplitHandleMetrics {
    static let thickness: CGFloat = 2
    static let verticalHandleLength: CGFloat = 92
    static let horizontalHandleLength: CGFloat = 92 * 0.7
}

nonisolated enum EditorWaveformLayoutMetrics {
    static let subtitleSegmentsTopSpacing: CGFloat = 8
    static let landscapeKeyboardEditingSurfaceHeightScale: CGFloat = 0.9
    static let landscapeKeyboardEditingWaveformHeightScale: CGFloat = landscapeKeyboardEditingSurfaceHeightScale
    static let landscapeKeyboardEditingBottomMenuHeight: CGFloat = 1
}

nonisolated enum EditorBottomMenuLayoutMetrics {
    static let verticalLift: CGFloat = 0
    static let minimumPadHeight: CGFloat = 44
    static let minimumPhoneHeight: CGFloat = 42
}

nonisolated enum EditorWidgetLayoutFrameMapper {
    static func canvasFrame(fromHostFrame frame: CGRect, topReservedHeight: CGFloat) -> CGRect {
        frame.offsetBy(dx: 0, dy: max(0, topReservedHeight))
    }
}

nonisolated enum EditorWidgetKind: String, CaseIterable, Identifiable {
    case subtitleEditor
    case videoPlayer
    case waveform
    case subtitleSegments
    case bottomMenu
    case keyboardEditBar

    var id: String { rawValue }
}

nonisolated struct EditorWidgetSpec: Identifiable, Equatable {
    let kind: EditorWidgetKind
    let frame: CGRect
    var opacity: CGFloat = 1
    var allowsHitTesting = true
    var accessibilityHidden = false

    var id: EditorWidgetKind { kind }
}

nonisolated struct EditorWidgetLayoutPreference: Codable, Equatable, Sendable {
    let subtitleWidthFraction: Double
    let topHeightFraction: Double

    init(subtitleWidthFraction: Double, topHeightFraction: Double) {
        self.subtitleWidthFraction = subtitleWidthFraction
        self.topHeightFraction = topHeightFraction
    }
}

nonisolated struct EditorPadLandscapeLayout: Equatable {
    let canvasSize: CGSize
    let hasTopBanner: Bool
    let topHorizontalInset: CGFloat
    let topContentWidth: CGFloat
    let bottomHeight: CGFloat
    let waveformHeight: CGFloat
    let subtitleWidth: CGFloat
    let topHeight: CGFloat
    let minSubtitleWidth: CGFloat
    let maxSubtitleWidth: CGFloat
    let minTopHeight: CGFloat
    let maxTopHeight: CGFloat

    var splitHandleReservedWidth: CGFloat {
        EditorLayoutSplitHandleMetrics.thickness
    }

    var videoWidth: CGFloat {
        max(1, topContentWidth - subtitleWidth - splitHandleReservedWidth)
    }

    var segmentsY: CGFloat {
        topHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
    }

    var segmentsHeight: CGFloat {
        max(1, canvasSize.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift - segmentsY)
    }

    var horizontalSplitX: CGFloat {
        topHorizontalInset + subtitleWidth + (splitHandleReservedWidth / 2)
    }

    var verticalSplitY: CGFloat {
        topHeight
    }

    var cornerHandleFrame: CGRect {
        let videoPlayerMinX = topHorizontalInset + subtitleWidth + splitHandleReservedWidth
        let videoPlayerMaxY = topHeight
        return CGRect(
            x: videoPlayerMinX,
            y: videoPlayerMaxY - 30,
            width: 30,
            height: 30
        )
    }

    func containsCornerHandleInteraction(at point: CGPoint) -> Bool {
        cornerHandleFrame.contains(point)
    }

    var preference: EditorWidgetLayoutPreference {
        EditorWidgetLayoutPreference(
            subtitleWidthFraction: Double(subtitleWidth / max(1, topContentWidth)),
            topHeightFraction: Double(topHeight / max(1, canvasSize.height))
        )
    }

    func preference(forHorizontalHandleCenterX handleCenterX: CGFloat) -> EditorWidgetLayoutPreference {
        let handleHalfWidth = splitHandleReservedWidth / 2
        let clampedX = min(
            max(handleCenterX, topHorizontalInset + minSubtitleWidth + handleHalfWidth),
            topHorizontalInset + maxSubtitleWidth + handleHalfWidth
        )
        return EditorWidgetLayoutPreference(
            subtitleWidthFraction: Double(
                (clampedX - topHorizontalInset - handleHalfWidth) / max(1, topContentWidth)
            ),
            topHeightFraction: preference.topHeightFraction
        )
    }

    func preference(forVerticalHandleCenterY handleCenterY: CGFloat) -> EditorWidgetLayoutPreference {
        let clampedY = min(max(handleCenterY, minTopHeight), maxTopHeight)
        return EditorWidgetLayoutPreference(
            subtitleWidthFraction: preference.subtitleWidthFraction,
            topHeightFraction: Double(clampedY / max(1, canvasSize.height))
        )
    }

    var specs: [EditorWidgetSpec] {
        [
            EditorWidgetSpec(
                kind: .subtitleEditor,
                frame: CGRect(x: topHorizontalInset, y: 0, width: subtitleWidth, height: topHeight)
            ),
            EditorWidgetSpec(
                kind: .videoPlayer,
                frame: CGRect(
                    x: topHorizontalInset + subtitleWidth + splitHandleReservedWidth,
                    y: 0,
                    width: videoWidth,
                    height: topHeight
                )
            ),
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: topHeight, width: canvasSize.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: canvasSize.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .bottomMenu,
                frame: CGRect(
                    x: 0,
                    y: canvasSize.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift,
                    width: canvasSize.width,
                    height: bottomHeight
                )
            )
        ]
    }
}

nonisolated struct EditorPhonePortraitLayout: Equatable {
    let canvasSize: CGSize
    let bottomHeight: CGFloat
    let videoHeight: CGFloat
    let waveformHeight: CGFloat
    let segmentsHeight: CGFloat

    var segmentsY: CGFloat {
        videoHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
    }

    var editorY: CGFloat {
        segmentsY + segmentsHeight
    }

    var editorHeight: CGFloat {
        max(
            1,
            canvasSize.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift - editorY
        )
    }

    var specs: [EditorWidgetSpec] {
        [
            EditorWidgetSpec(
                kind: .videoPlayer,
                frame: CGRect(x: 0, y: 0, width: canvasSize.width, height: videoHeight)
            ),
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: videoHeight, width: canvasSize.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: canvasSize.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleEditor,
                frame: CGRect(x: 0, y: editorY, width: canvasSize.width, height: editorHeight)
            ),
            EditorWidgetSpec(
                kind: .bottomMenu,
                frame: CGRect(
                    x: 0,
                    y: canvasSize.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift,
                    width: canvasSize.width,
                    height: bottomHeight
                )
            )
        ]
    }
}

nonisolated struct EditorPadPortraitIntegratedLayout: Equatable {
    let canvasSize: CGSize
    let topHeight: CGFloat
    let subtitleWidth: CGFloat
    let waveformHeight: CGFloat
    let segmentsHeight: CGFloat
    let bottomHeight: CGFloat

    var segmentsY: CGFloat {
        topHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
    }

    var specs: [EditorWidgetSpec] {
        [
            EditorWidgetSpec(
                kind: .subtitleEditor,
                frame: CGRect(x: 0, y: 0, width: subtitleWidth, height: topHeight)
            ),
            EditorWidgetSpec(
                kind: .videoPlayer,
                frame: CGRect(x: subtitleWidth + EditorLayoutSplitHandleMetrics.thickness, y: 0, width: videoWidth, height: topHeight)
            ),
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: topHeight, width: canvasSize.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: canvasSize.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .bottomMenu,
                frame: CGRect(
                    x: 0,
                    y: canvasSize.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift,
                    width: canvasSize.width,
                    height: bottomHeight
                )
            )
        ]
    }

    private var videoWidth: CGFloat {
        max(1, canvasSize.width - subtitleWidth - EditorLayoutSplitHandleMetrics.thickness)
    }
}

nonisolated enum EditorWidgetLayoutMode: Equatable {
    case padLandscape
    case padPortraitIntegrated
    case phonePortrait
    case keyboardFocused
}

nonisolated enum EditorKeyboardFocusContext: Equatable {
    case none
    case subtitleEditor
    case timeline
}

nonisolated enum EditorTopBannerLayout {
    static let minimumLargeAdaptiveHeight: CGFloat = 64
    static let maximumLargeAdaptiveHeight: CGFloat = 90
    static let preferredHeightRatio: CGFloat = 0.09
    static let verticalPadding: CGFloat = 6

    static func contentHeight(for size: CGSize) -> CGFloat {
        min(
            maximumLargeAdaptiveHeight,
            max(minimumLargeAdaptiveHeight, size.height * preferredHeightRatio)
        )
    }

    static func reservedHeight(for size: CGSize) -> CGFloat {
        contentHeight(for: size) + verticalPadding * 2
    }
}

nonisolated enum EditorWidgetLayoutBuilder {
    static func availableSize(for size: CGSize, topReservedHeight: CGFloat = 0) -> CGSize {
        CGSize(
            width: max(1, size.width),
            height: max(1, size.height - max(0, topReservedHeight))
        )
    }

    static func mode(for size: CGSize, keyboardFocused: Bool) -> EditorWidgetLayoutMode {
        mode(for: size, keyboardFocus: keyboardFocused ? .timeline : .none)
    }

    static func mode(for size: CGSize, keyboardFocus: EditorKeyboardFocusContext) -> EditorWidgetLayoutMode {
        if keyboardFocus == .timeline {
            return .keyboardFocused
        }
        if size.width >= 700, size.height > size.width {
            return .padPortraitIntegrated
        }
        if size.width < 700, size.height > size.width {
            return .phonePortrait
        }
        return .padLandscape
    }

    static func layoutFocusContextForEditorCanvas(
        keyboardFocus: EditorKeyboardFocusContext,
        size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorKeyboardFocusContext {
        guard keyboardFocus == .timeline else {
            return keyboardFocus
        }
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        let baseMode = mode(for: canvas, keyboardFocus: .none)
        return baseMode == .padLandscape || baseMode == .padPortraitIntegrated
            ? .none
            : keyboardFocus
    }

    static func specs(for size: CGSize, keyboardFocused: Bool) -> [EditorWidgetSpec] {
        specs(for: size, keyboardFocus: keyboardFocused ? .timeline : .none)
    }

    static func specs(
        for size: CGSize,
        keyboardFocus: EditorKeyboardFocusContext,
        topReservedHeight: CGFloat = 0,
        layoutPreference: EditorWidgetLayoutPreference? = nil
    ) -> [EditorWidgetSpec] {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        switch mode(for: canvas, keyboardFocus: keyboardFocus) {
        case .padLandscape:
            return padLandscapeLayout(
                for: size,
                topReservedHeight: topReservedHeight,
                layoutPreference: layoutPreference
            )?.specs ?? padLandscapeSpecs(for: canvas, hasTopBanner: topReservedHeight > 0)
        case .padPortraitIntegrated:
            return padPortraitIntegratedSpecs(for: canvas)
        case .phonePortrait:
            return phonePortraitSpecs(for: canvas)
        case .keyboardFocused:
            return keyboardFocusedSpecs(for: canvas)
        }
    }

    static func padLandscapeLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0,
        layoutPreference: EditorWidgetLayoutPreference? = nil
    ) -> EditorPadLandscapeLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .padLandscape else {
            return nil
        }
        return makePadLandscapeLayout(
            for: canvas,
            hasTopBanner: topReservedHeight > 0,
            layoutPreference: layoutPreference
        )
    }

    static func phonePortraitLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorPhonePortraitLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .phonePortrait else {
            return nil
        }
        return makePhonePortraitLayout(for: canvas)
    }

    static func padPortraitIntegratedLayout(
        for size: CGSize,
        topReservedHeight: CGFloat = 0
    ) -> EditorPadPortraitIntegratedLayout? {
        let canvas = availableSize(for: size, topReservedHeight: topReservedHeight)
        guard mode(for: canvas, keyboardFocus: .none) == .padPortraitIntegrated else {
            return nil
        }
        return makePadPortraitIntegratedLayout(for: canvas)
    }

    private static func padLandscapeSpecs(for size: CGSize, hasTopBanner: Bool) -> [EditorWidgetSpec] {
        makePadLandscapeLayout(for: size, hasTopBanner: hasTopBanner, layoutPreference: nil).specs
    }

    private static func makePadLandscapeLayout(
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

    private static func phonePortraitSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        makePhonePortraitLayout(for: size).specs
    }

    private static func padPortraitIntegratedSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        makePadPortraitIntegratedLayout(for: size).specs
    }

    private static func makePadPortraitIntegratedLayout(for size: CGSize) -> EditorPadPortraitIntegratedLayout {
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

    private static func makePhonePortraitLayout(for size: CGSize) -> EditorPhonePortraitLayout {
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

    private static func keyboardFocusedSpecs(for size: CGSize) -> [EditorWidgetSpec] {
        let editBarHeight: CGFloat = 54
        let waveformHeight = min(max(102, size.height * 0.16), 136)
        let segmentsY = waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        let segmentsHeight = max(1, size.height - editBarHeight - segmentsY)

        return [
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: 0, width: size.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: size.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .keyboardEditBar,
                frame: CGRect(x: 0, y: size.height - editBarHeight, width: size.width, height: editBarHeight)
            )
        ]
    }

    static func keyboardEditingFrames(
        containerHeight: CGFloat,
        keyboardHeight: CGFloat,
        topReservedHeight: CGFloat,
        liftedSegmentsFrame: CGRect,
        subtitleEditorFrame: CGRect,
        videoPlayerFrame: CGRect,
        waveformFrame: CGRect,
        bottomMenuFrame: CGRect,
        usesLandscapeEditingDensity: Bool = false
    ) -> [EditorWidgetKind: CGRect] {
        if containerHeight > bottomMenuFrame.width,
           keyboardHeight > 80 {
            let visibleBottom = max(topReservedHeight + 1, containerHeight - keyboardHeight)
            let availableHeight = max(1, visibleBottom - topReservedHeight)
            let bottomHeight = min(bottomMenuFrame.height, max(36, availableHeight * 0.06))
            let waveformHeight = waveformFrame.height
            let minimumSegmentsHeight: CGFloat = 130
            let preferredTopHeight = max(180, availableHeight * 0.45)
            let maximumTopHeight = max(
                1,
                visibleBottom
                    - topReservedHeight
                    - bottomHeight
                    - waveformHeight
                    - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
                    - minimumSegmentsHeight
            )
            let topHeight = min(max(1, preferredTopHeight), maximumTopHeight)
            let segmentsY = topReservedHeight + topHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
            let segmentsHeight = max(1, visibleBottom - bottomHeight - segmentsY)
            return [
                .subtitleEditor: CGRect(
                    x: subtitleEditorFrame.minX,
                    y: topReservedHeight,
                    width: subtitleEditorFrame.width,
                    height: topHeight
                ),
                .videoPlayer: CGRect(
                    x: videoPlayerFrame.minX,
                    y: topReservedHeight,
                    width: videoPlayerFrame.width,
                    height: topHeight
                ),
                .waveform: CGRect(
                    x: waveformFrame.minX,
                    y: topReservedHeight + topHeight,
                    width: waveformFrame.width,
                    height: waveformHeight
                ),
                .subtitleSegments: CGRect(
                    x: liftedSegmentsFrame.minX,
                    y: segmentsY,
                    width: liftedSegmentsFrame.width,
                    height: segmentsHeight
                ),
                .bottomMenu: CGRect(
                    x: bottomMenuFrame.minX,
                    y: visibleBottom - bottomHeight,
                    width: bottomMenuFrame.width,
                    height: bottomHeight
                )
            ]
        }

        let availableTopHeight = max(
            2,
            liftedSegmentsFrame.minY
                - EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
                - topReservedHeight
        )
        let waveformHeight = waveformFrame.height
            * (usesLandscapeEditingDensity ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingWaveformHeightScale : 1)
        let minimumTopPanelHeight: CGFloat = usesLandscapeEditingDensity ? 44 : 1
        let topPanelHeight = max(minimumTopPanelHeight, availableTopHeight - waveformHeight)
        let topPanelY = topReservedHeight
        let waveformY = topPanelY + topPanelHeight
        let visibleBottom = max(topReservedHeight + 1, containerHeight - max(0, keyboardHeight))
        let bottomHeight = usesLandscapeEditingDensity
            ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingBottomMenuHeight
            : min(bottomMenuFrame.height, max(36, visibleBottom - topReservedHeight))
        let bottomMenuY = max(topReservedHeight, visibleBottom - bottomHeight)
        let subtitleSegmentsY = min(
            liftedSegmentsFrame.minY,
            max(topReservedHeight, bottomMenuY - 1)
        )
        let subtitleSegmentsBaseHeight = max(
            1,
            min(liftedSegmentsFrame.height, bottomMenuY - subtitleSegmentsY)
        )
        let subtitleSegmentsHeight = max(
            1,
            subtitleSegmentsBaseHeight
                * (usesLandscapeEditingDensity ? EditorWaveformLayoutMetrics.landscapeKeyboardEditingSurfaceHeightScale : 1)
        )

        return [
            .subtitleEditor: CGRect(
                x: subtitleEditorFrame.minX,
                y: topPanelY,
                width: subtitleEditorFrame.width,
                height: topPanelHeight
            ),
            .videoPlayer: CGRect(
                x: videoPlayerFrame.minX,
                y: topPanelY,
                width: videoPlayerFrame.width,
                height: topPanelHeight
            ),
            .waveform: CGRect(
                x: waveformFrame.minX,
                y: waveformY,
                width: waveformFrame.width,
                height: waveformHeight
            ),
            .subtitleSegments: CGRect(
                x: liftedSegmentsFrame.minX,
                y: subtitleSegmentsY,
                width: liftedSegmentsFrame.width,
                height: subtitleSegmentsHeight
            ),
            .bottomMenu: CGRect(
                x: bottomMenuFrame.minX,
                y: bottomMenuY,
                width: bottomMenuFrame.width,
                height: bottomHeight
            )
        ]
    }
}
