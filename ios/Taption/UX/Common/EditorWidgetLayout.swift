import CoreGraphics
import Foundation

nonisolated enum EditorLayoutSplitHandleMetrics {
    static let thickness: CGFloat = 2
    static let handleSize: CGFloat = 30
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
        return EditorLayoutLHandleTouchTarget.normalFrame(
            at: CGPoint(
                x: videoPlayerMinX,
                y: videoPlayerMaxY - EditorLayoutSplitHandleMetrics.handleSize
            )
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

    func preferenceForHorizontalWidthDrag(
        startSubtitleWidth: CGFloat,
        translationX: CGFloat
    ) -> EditorWidgetLayoutPreference {
        let targetWidth = startSubtitleWidth + translationX
        let clampedWidth = min(max(targetWidth, minSubtitleWidth), maxSubtitleWidth)
        return EditorWidgetLayoutPreference(
            subtitleWidthFraction: Double(clampedWidth / max(1, topContentWidth)),
            topHeightFraction: preference.topHeightFraction
        )
    }

    func preferenceForCornerHandleDrag(
        startSubtitleWidth: CGFloat,
        startTopHeight: CGFloat,
        translation: CGSize
    ) -> EditorWidgetLayoutPreference {
        let targetWidth = startSubtitleWidth + translation.width
        let targetHeight = startTopHeight + translation.height
        let clampedWidth = min(max(targetWidth, minSubtitleWidth), maxSubtitleWidth)
        let clampedHeight = min(max(targetHeight, minTopHeight), maxTopHeight)
        return EditorWidgetLayoutPreference(
            subtitleWidthFraction: Double(clampedWidth / max(1, topContentWidth)),
            topHeightFraction: Double(clampedHeight / max(1, canvasSize.height))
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
    let subtitleEditorHeight: CGFloat
    let waveformHeight: CGFloat
    let segmentsHeight: CGFloat

    var editorY: CGFloat {
        videoHeight
    }

    var editorHeight: CGFloat {
        subtitleEditorHeight
    }

    var waveformY: CGFloat {
        editorY + editorHeight
    }

    var segmentsY: CGFloat {
        waveformY + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
    }

    var specs: [EditorWidgetSpec] {
        [
            EditorWidgetSpec(
                kind: .videoPlayer,
                frame: CGRect(x: 0, y: 0, width: canvasSize.width, height: videoHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleEditor,
                frame: CGRect(x: 0, y: editorY, width: canvasSize.width, height: editorHeight)
            ),
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: waveformY, width: canvasSize.width, height: waveformHeight)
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

    static func paidPublicReservedHeight(
        safeAreaTop: CGFloat,
        legacyBannerVisible: Bool
    ) -> CGFloat {
        max(0, safeAreaTop)
    }

    static func paidPublicReservedHeight(
        safeAreaTop: CGFloat,
        legacyBannerVisible: Bool,
        usesPhonePortraitTopCompaction: Bool
    ) -> CGFloat {
        if usesPhonePortraitTopCompaction {
            return 0
        }
        return paidPublicReservedHeight(
            safeAreaTop: safeAreaTop,
            legacyBannerVisible: legacyBannerVisible
        )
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
}
