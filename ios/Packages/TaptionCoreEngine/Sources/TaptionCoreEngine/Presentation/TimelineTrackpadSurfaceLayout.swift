import CoreGraphics

public struct PackagedTimelineTrackpadSurfaceLayout: Equatable, Sendable {
    public static let specialAreaStrokeOpacity: CGFloat = 0.88
    public static let toolButtonSize: CGFloat = 28
    public static let controlMargin: CGFloat = 5
    public static let toolButtonSpacing: CGFloat = controlMargin
    public static let toolButtonCount = 4
    public static let controlColumnTopInset: CGFloat = controlMargin
    public static let controlColumnTrailingInset: CGFloat = controlColumnTopInset
    public static let controlColumnSpacing: CGFloat = controlMargin
    public static let specialAreaBottomInset: CGFloat = controlMargin
    public static let specialAreaRowCount = 3
    public static let compactSpecialAreaHeight: CGFloat = 168
    public static let minimumMainTrackpadWidth: CGFloat = 72
    public static let topPlaybackBorderBottomExtension: CGFloat = 10
    public static let topPlaybackTransportLiftExtension: CGFloat = 10
    public static let phoneTopPlaybackTransportLaneHeight: CGFloat = 64

    public static var controlColumnWidth: CGFloat {
        (CGFloat(toolButtonCount) * toolButtonSize)
            + (CGFloat(max(0, toolButtonCount - 1)) * toolButtonSpacing)
    }

    public static var controlColumnOuterWidth: CGFloat {
        controlColumnWidth + controlColumnTrailingInset
    }

    public static var compactControlColumnHeight: CGFloat {
        controlColumnTopInset
            + toolButtonSize
            + controlColumnSpacing
            + compactSpecialAreaHeight
            + specialAreaBottomInset
    }

    public let totalSize: CGSize
    public let mainTrackpadFrame: CGRect
    public let mainTrackpadSize: CGSize
    public let controlColumnFrame: CGRect
    public let zoomToolbarFrame: CGRect
    public let specialAreaFrame: CGRect
    public let dividerFrame: CGRect

    public init(totalSize: CGSize, stretchesSpecialArea: Bool = true) {
        let width = max(1, totalSize.width)
        let height = max(0, totalSize.height)
        let controlOuterWidth = min(
            Self.controlColumnOuterWidth,
            max(0, width - Self.minimumMainTrackpadWidth)
        )
        let visibleControlWidth = max(
            0,
            controlOuterWidth - min(Self.controlColumnTrailingInset, controlOuterWidth)
        )
        let mainWidth = max(0, width - controlOuterWidth)
        let specialAreaY = Self.controlColumnTopInset
            + Self.toolButtonSize
            + Self.controlColumnSpacing
        let maxSpecialAreaHeight = max(0, height - specialAreaY)
        let specialAreaHeight = min(
            Self.specialAreaHeight(
                for: height,
                stretches: stretchesSpecialArea
            ),
            maxSpecialAreaHeight
        )

        self.totalSize = CGSize(width: width, height: height)
        mainTrackpadFrame = CGRect(x: 0, y: 0, width: mainWidth, height: height)
        mainTrackpadSize = CGSize(width: mainWidth, height: height)
        controlColumnFrame = CGRect(
            x: mainWidth,
            y: 0,
            width: controlOuterWidth,
            height: height
        )
        zoomToolbarFrame = CGRect(
            x: mainWidth,
            y: Self.controlColumnTopInset,
            width: visibleControlWidth,
            height: Self.toolButtonSize
        )
        specialAreaFrame = CGRect(
            x: mainWidth,
            y: specialAreaY,
            width: visibleControlWidth,
            height: specialAreaHeight
        )
        dividerFrame = .zero
    }

    public static func specialAreaHeight(
        for totalHeight: CGFloat,
        stretches: Bool = true
    ) -> CGFloat {
        let availableHeight = max(
            0,
            totalHeight - controlColumnTopInset - toolButtonSize
                - controlColumnSpacing - specialAreaBottomInset
        )
        return stretches
            ? availableHeight
            : min(compactSpecialAreaHeight, availableHeight)
    }

    public static func bottomBorderExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackBorderBottomExtension : 0
    }

    public static func transportLiftExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        isPlaybackWidgetAtTop ? topPlaybackTransportLiftExtension : 0
    }
}

public enum PackagedLandscapeEditingZoomWidgetMetrics {
    public static let horizontalPadding: CGFloat = 2
    public static let buttonSpacing: CGFloat = 3
    public static let minimumButtonSize: CGFloat = 14
    public static let verticalInset: CGFloat = 2

    public static func buttonSize(slotSize: CGSize) -> CGFloat {
        let buttonCount = CGFloat(PackagedTimelineTrackpadSurfaceLayout.toolButtonCount)
        let widthDriven = (
            slotSize.width
                - horizontalPadding * 2
                - buttonSpacing * (buttonCount - 1)
        ) / buttonCount
        let heightDriven = slotSize.height - verticalInset * 2
        return max(minimumButtonSize, min(widthDriven, heightDriven))
    }
}
