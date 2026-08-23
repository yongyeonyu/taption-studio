import CoreGraphics
import Foundation
import SwiftUI

nonisolated enum EditorLayoutSplitHandleMetrics {
    static let thickness: CGFloat = 2
    static let handleSize: CGFloat = 30
    /// The normal-mode video badge sits in the player, one physical pixel away
    /// from the visible ㄴ handle rather than from its much larger touch target.
    /// The handle's horizontal stroke is centered 2pt above the player bottom
    /// with a 4pt width, so the badge clears its top edge by exactly one pixel.
    static func videoBadgeInsets(displayScale: CGFloat) -> EdgeInsets {
        let onePhysicalPixel = 1 / max(1, displayScale)
        return EdgeInsets(
            top: 0,
            leading: 1 + onePhysicalPixel,
            bottom: 4 + onePhysicalPixel,
            trailing: 0
        )
    }
    /// Owner 2026-07-18 absolute center contract: the normal-mode "ㄴ" corner,
    /// subtitle split/scroll rail and fixed playhead tail all share the exact
    /// screen 50% X. `videoPlayerMinX` is one divider half-width to the right
    /// of that line and the visible L corner is local x=6, hence 1+6 = 7pt.
    static let cornerHandleOutwardShiftX: CGFloat = 7
    static let cornerHandleOutwardShiftY: CGFloat = 26
}

nonisolated enum EditorWaveformLayoutMetrics {
    static let subtitleSegmentsTopSpacing: CGFloat = 8
    static let subtitleTrackBottomSpacing: CGFloat = subtitleSegmentsTopSpacing
    static let landscapeKeyboardEditingSurfaceHeightScale: CGFloat = 0.9
    static let landscapeKeyboardEditingWaveformHeightScale: CGFloat = landscapeKeyboardEditingSurfaceHeightScale
    static let landscapeKeyboardEditingBottomMenuHeight: CGFloat = 1
}

nonisolated enum EditorTopChromePresentation {
    /// Owner: unified top menu-bar band height (regular width). Controls
    /// center vertically inside it and must not exceed it.
    static let topMenuBarHeight: CGFloat = 32
    static let compactTopMenuBarHeight: CGFloat = 34
    /// The speaker-filter pill is the visual reference for every control in
    /// the shared black top rail. Hit targets may remain larger, but visible
    /// chrome must use this height and share the rail's vertical center.
    static let controlVisualHeight: CGFloat = 22
    /// Visible edge-to-edge spacing for controls in the shared top rail.
    static let topRailVisibleGap: CGFloat = 10
    /// Search and close retain a 28pt layout target around their 22pt circle.
    static let roundControlVisualInset: CGFloat = 3
    static let roundControlFrameSpacing: CGFloat =
        topRailVisibleGap - (roundControlVisualInset * 2)
    static let roundControlTrailingInset: CGFloat =
        topRailVisibleGap - roundControlVisualInset
    static let dividerHeight: CGFloat = 1
    /// Adjacent editor widgets share one two-point divider band.
    static let interWidgetDividerThickness: CGFloat = 2
    static let controlsTopInsetRatio: CGFloat = 0.01

    static func controlsTopInset(forPanelHeight panelHeight: CGFloat) -> CGFloat {
        max(dividerHeight, max(0, panelHeight) * controlsTopInsetRatio)
    }

    static func menuRailVerticalOffset(topReservedHeight: CGFloat) -> CGFloat {
        -max(0, topReservedHeight)
    }
}

nonisolated enum EditorBottomMenuLayoutMetrics {
    static let verticalLift: CGFloat = 0
    static let minimumPadHeight: CGFloat = 44
    static let minimumPhoneHeight: CGFloat = 42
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
                x: videoPlayerMinX - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftX,
                y: videoPlayerMaxY - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftY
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

    /// GeometryReader content already begins inside the safe area. Adding
    /// `safeAreaTop` here reserved it a second time and left a blank strip
    /// above the editor widgets, so the paid (ad-free) editor reserves nothing.
    static func paidPublicReservedHeight(
        safeAreaTop: CGFloat,
        legacyBannerVisible: Bool,
        usesPhonePortraitTopCompaction: Bool
    ) -> CGFloat {
        0
    }
}
