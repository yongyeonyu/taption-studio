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
    static let playPauseIconSize: CGFloat = 16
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

nonisolated struct TrackpadZoomToolGlyphRGB: Equatable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
}

enum TrackpadZoomToolGlyphColorPolicy {
    enum Tool: Equatable, Sendable {
        case zoomIn
        case zoomOut
        case oneFrameScale
        case fitTimeline
    }

    static let fluorescentRed = TrackpadZoomToolGlyphRGB(
        red: 1.0,
        green: 0.04,
        blue: 0.18
    )

    static func glyphRGB(for tool: Tool) -> TrackpadZoomToolGlyphRGB? {
        tool == .oneFrameScale ? fluorescentRed : nil
    }
}
