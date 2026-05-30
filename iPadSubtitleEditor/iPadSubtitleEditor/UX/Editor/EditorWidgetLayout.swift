import CoreGraphics
import Foundation

enum EditorLayoutSplitHandleMetrics {
    static let thickness: CGFloat = 12
    static let verticalHandleLength: CGFloat = 92
    static let horizontalHandleLength: CGFloat = 92 * 0.7
}

enum EditorWaveformLayoutMetrics {
    static let subtitleSegmentsTopSpacing: CGFloat = 8
}

enum EditorBottomMenuLayoutMetrics {
    static let verticalLift: CGFloat = 12
}

enum EditorWidgetKind: String, CaseIterable, Identifiable {
    case subtitleEditor
    case videoPlayer
    case waveform
    case subtitleSegments
    case bottomMenu
    case keyboardEditBar

    var id: String { rawValue }
}

struct EditorWidgetSpec: Identifiable, Equatable {
    let kind: EditorWidgetKind
    let frame: CGRect
    var opacity: CGFloat = 1
    var allowsHitTesting = true
    var accessibilityHidden = false

    var id: EditorWidgetKind { kind }
}

struct EditorWidgetLayoutPreference: Codable, Equatable, Sendable {
    let subtitleWidthFraction: Double
    let topHeightFraction: Double

    init(subtitleWidthFraction: Double, topHeightFraction: Double) {
        self.subtitleWidthFraction = subtitleWidthFraction
        self.topHeightFraction = topHeightFraction
    }
}

struct EditorPadLandscapeLayout: Equatable {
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

    var horizontalHandleCenter: CGPoint {
        CGPoint(x: horizontalSplitX, y: topHeight / 2)
    }

    var verticalHandleCenter: CGPoint {
        CGPoint(
            x: topHorizontalInset + subtitleWidth + splitHandleReservedWidth + videoWidth - (EditorLayoutSplitHandleMetrics.horizontalHandleLength / 2),
            y: verticalSplitY
        )
    }

    var horizontalHandleFrame: CGRect {
        return CGRect(
            x: horizontalHandleCenter.x - (EditorLayoutSplitHandleMetrics.thickness / 2),
            y: horizontalHandleCenter.y - (EditorLayoutSplitHandleMetrics.verticalHandleLength / 2),
            width: EditorLayoutSplitHandleMetrics.thickness,
            height: EditorLayoutSplitHandleMetrics.verticalHandleLength
        )
    }

    var verticalHandleFrame: CGRect {
        CGRect(
            x: verticalHandleCenter.x - (EditorLayoutSplitHandleMetrics.horizontalHandleLength / 2),
            y: verticalHandleCenter.y - (EditorLayoutSplitHandleMetrics.thickness / 2),
            width: EditorLayoutSplitHandleMetrics.horizontalHandleLength,
            height: EditorLayoutSplitHandleMetrics.thickness
        )
    }

    func containsHorizontalHandleInteraction(at point: CGPoint) -> Bool {
        horizontalHandleFrame.contains(point)
    }

    func containsVerticalHandleInteraction(at point: CGPoint) -> Bool {
        verticalHandleFrame.contains(point)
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

enum EditorWidgetLayoutMode: Equatable {
    case padLandscape
    case phonePortrait
    case keyboardFocused
}

enum EditorKeyboardFocusContext: Equatable {
    case none
    case subtitleEditor
    case timeline
}

enum EditorTopBannerLayout {
    static let minimumLargeAdaptiveHeight: CGFloat = 64
    static let maximumLargeAdaptiveHeight: CGFloat = 90
    static let preferredHeightRatio: CGFloat = 0.09

    static func reservedHeight(for size: CGSize) -> CGFloat {
        min(
            maximumLargeAdaptiveHeight,
            max(minimumLargeAdaptiveHeight, size.height * preferredHeightRatio)
        )
    }
}

enum EditorWidgetLayoutBuilder {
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
        return mode(for: canvas, keyboardFocus: .none) == .padLandscape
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

    private static func padLandscapeSpecs(for size: CGSize, hasTopBanner: Bool) -> [EditorWidgetSpec] {
        makePadLandscapeLayout(for: size, hasTopBanner: hasTopBanner, layoutPreference: nil).specs
    }

    private static func makePadLandscapeLayout(
        for size: CGSize,
        hasTopBanner: Bool,
        layoutPreference: EditorWidgetLayoutPreference?
    ) -> EditorPadLandscapeLayout {
        let bottomHeight = max(35, size.height * 0.035)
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
            subtitleWidthFraction: hasTopBanner ? 0.55 : 0.56,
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
        let bottomHeight: CGFloat = 35
        let videoHeight = max(210, size.height * 0.28)
        let waveformHeight = min(max(96, size.height * 0.12), 120)
        let segmentsHeight = min(max(150, size.height * 0.22), 230)
        let segmentsY = videoHeight + waveformHeight + EditorWaveformLayoutMetrics.subtitleSegmentsTopSpacing
        let editorY = segmentsY + segmentsHeight
        let editorHeight = max(1, size.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift - editorY)

        return [
            EditorWidgetSpec(
                kind: .videoPlayer,
                frame: CGRect(x: 0, y: 0, width: size.width, height: videoHeight)
            ),
            EditorWidgetSpec(
                kind: .waveform,
                frame: CGRect(x: 0, y: videoHeight, width: size.width, height: waveformHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleSegments,
                frame: CGRect(x: 0, y: segmentsY, width: size.width, height: segmentsHeight)
            ),
            EditorWidgetSpec(
                kind: .subtitleEditor,
                frame: CGRect(x: 0, y: editorY, width: size.width, height: editorHeight)
            ),
            EditorWidgetSpec(
                kind: .bottomMenu,
                frame: CGRect(
                    x: 0,
                    y: size.height - bottomHeight - EditorBottomMenuLayoutMetrics.verticalLift,
                    width: size.width,
                    height: bottomHeight
                )
            )
        ]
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
}
