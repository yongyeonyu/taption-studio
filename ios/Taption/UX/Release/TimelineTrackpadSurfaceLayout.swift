import CoreGraphics

nonisolated struct TimelineTrackpadSurfaceLayout: Equatable {
    static let specialAreaStrokeOpacity: CGFloat = 0.88
    static let toolButtonSize: CGFloat = 28
    /// One shared visual gap owns button-to-button, toolbar-to-card, top,
    /// trailing and bottom spacing in the control rail.
    static let controlMargin: CGFloat = 5
    static let toolButtonSpacing: CGFloat = controlMargin
    static let toolButtonCount = 4
    static let controlColumnTopInset: CGFloat = controlMargin
    /// Owner: the zoom + special-control stack keeps the same margin from
    /// the trailing edge as it does from the top edge.
    static let controlColumnTrailingInset: CGFloat = controlColumnTopInset
    static let controlColumnSpacing: CGFloat = controlMargin
    static let specialAreaBottomInset: CGFloat = controlMargin
    static let specialAreaRowCount = 2
    static let compactSpecialAreaHeight: CGFloat = 112
    static let minimumMainTrackpadWidth: CGFloat = 72
    static let topPlaybackBorderBottomExtension: CGFloat = 10
    static let topPlaybackTransportLiftExtension: CGFloat = 10
    static let phoneTopPlaybackTransportLaneHeight: CGFloat = 64

    static var controlColumnWidth: CGFloat {
        // All four zoom tools share the 28pt box now (the fit button's old
        // 32.2pt one-off is gone with it).
        (CGFloat(toolButtonCount) * toolButtonSize)
            + (CGFloat(max(0, toolButtonCount - 1)) * toolButtonSpacing)
    }

    static var controlColumnOuterWidth: CGFloat {
        controlColumnWidth + controlColumnTrailingInset
    }

    static var compactControlColumnHeight: CGFloat {
        controlColumnTopInset
            + toolButtonSize
            + controlColumnSpacing
            + compactSpecialAreaHeight
            + specialAreaBottomInset
    }

    let totalSize: CGSize
    let mainTrackpadFrame: CGRect
    let mainTrackpadSize: CGSize
    let controlColumnFrame: CGRect
    let zoomToolbarFrame: CGRect
    let specialAreaFrame: CGRect
    let dividerFrame: CGRect

    init(totalSize: CGSize, stretchesSpecialArea: Bool = true) {
        let width = max(1, totalSize.width)
        let height = max(0, totalSize.height)
        let controlOuterWidth = min(Self.controlColumnOuterWidth, max(0, width - Self.minimumMainTrackpadWidth))
        let visibleControlWidth = max(
            0,
            controlOuterWidth - min(Self.controlColumnTrailingInset, controlOuterWidth)
        )
        let mainWidth = max(0, width - controlOuterWidth)
        let toolbarHeight = Self.toolButtonSize
        let specialAreaY = Self.controlColumnTopInset + toolbarHeight + Self.controlColumnSpacing
        let maxSpecialAreaHeight = max(0, height - specialAreaY)
        let specialAreaHeight = min(
            Self.specialAreaHeight(for: height, stretches: stretchesSpecialArea),
            maxSpecialAreaHeight
        )

        self.totalSize = CGSize(width: width, height: height)
        self.mainTrackpadFrame = CGRect(x: 0, y: 0, width: mainWidth, height: height)
        self.mainTrackpadSize = CGSize(width: mainWidth, height: height)
        self.controlColumnFrame = CGRect(x: mainWidth, y: 0, width: controlOuterWidth, height: height)
        self.zoomToolbarFrame = CGRect(
            x: mainWidth,
            y: Self.controlColumnTopInset,
            width: visibleControlWidth,
            height: toolbarHeight
        )
        self.specialAreaFrame = CGRect(
            x: mainWidth,
            y: specialAreaY,
            width: visibleControlWidth,
            height: specialAreaHeight
        )
        self.dividerFrame = .zero
    }

    static func specialAreaHeight(for totalHeight: CGFloat, stretches: Bool = true) -> CGFloat {
        let availableHeight = max(0, totalHeight - controlColumnTopInset - toolButtonSize - controlColumnSpacing - specialAreaBottomInset)
        return stretches ? availableHeight : min(compactSpecialAreaHeight, availableHeight)
    }

    static func bottomBorderExtension(isPlaybackWidgetAtTop: Bool) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackBorderBottomExtension : 0
    }

    static func transportLiftExtension(isPlaybackWidgetAtTop: Bool) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackTransportLiftExtension : 0
    }
}

/// Owner (07-29): "편집 모드 들어갔을 때 줌 위젯이 스페셜 위젯의 가로폭만큼 키워줘.
/// 지금은 작네."
///
/// In edit mode the zoom toolbar and the special (trackpad) widget share one
/// column: both landscape-editing frame slots span `controlMinX…50`
/// (`EditorFrameLayout.landscapeEditingPercentRects`), so their SLOT widths
/// are already a single shared token (`landscapeEditingControlRailWidth`).
/// The rendered zoom row, however, used to cap its buttons at 24pt and center
/// the leftover — visibly narrower than the special widget below it. This
/// policy sizes the four buttons from the slot itself so the rendered row
/// fills the special widget's full width; change the shared rail width and
/// both widgets move together.
nonisolated enum LandscapeEditingZoomWidgetMetrics {
    static let horizontalPadding: CGFloat = 2
    static let buttonSpacing: CGFloat = 3
    static let minimumButtonSize: CGFloat = 14
    static let verticalInset: CGFloat = 2

    /// Square button side that makes `toolButtonCount` buttons plus spacing
    /// span the full slot width, clamped by the slot height. When the height
    /// clamp wins, the buttons stay square and the row still distributes them
    /// across the full width (flexible cells in the view).
    static func buttonSize(slotSize: CGSize) -> CGFloat {
        let buttonCount = CGFloat(TimelineTrackpadSurfaceLayout.toolButtonCount)
        let widthDriven = (
            slotSize.width
                - horizontalPadding * 2
                - buttonSpacing * (buttonCount - 1)
        ) / buttonCount
        let heightDriven = slotSize.height - verticalInset * 2
        return max(minimumButtonSize, min(widthDriven, heightDriven))
    }
}

nonisolated enum TimelineSpecialControlColumnExtensionPolicy {
    static func bottomExtensionToKeyboardTop(
        isPortraitIntegratedEditMode: Bool,
        subtitleSegmentsFrame: CGRect?,
        bottomMenuFrame: CGRect?
    ) -> CGFloat {
        guard isPortraitIntegratedEditMode,
              let subtitleSegmentsFrame,
              let bottomMenuFrame else {
            return 0
        }
        return max(0, bottomMenuFrame.maxY - subtitleSegmentsFrame.maxY)
    }
}
