import CoreGraphics
import TaptionCoreEngine

/// App-local compatibility value for package-owned popup geometry.
nonisolated struct TouchWidgetPopupPlacementPolicy: Equatable, Sendable {
    static let keyboardGap =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.keyboardGap
    static let horizontalInset =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.horizontalInset
    static let verticalInset =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.verticalInset
    static let maximumContentWidth =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.maximumContentWidth
    static let splitContentWidthRatio =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.splitContentWidthRatio
    static let keyboardReducedContainerRatio =
        TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy.keyboardReducedContainerRatio

    let containerSize: CGSize
    let keyboardHeight: CGFloat
    private let packaged: TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy

    init(containerSize: CGSize, keyboardHeight: CGFloat) {
        self.containerSize = containerSize
        self.keyboardHeight = keyboardHeight
        packaged = TaptionCoreEngine.PackagedTouchWidgetPopupPlacementPolicy(
            containerSize: containerSize,
            keyboardHeight: keyboardHeight
        )
    }

    var treatsContainerAsAlreadyKeyboardReduced: Bool {
        packaged.treatsContainerAsAlreadyKeyboardReduced
    }

    var sanitizedKeyboardHeight: CGFloat {
        packaged.sanitizedKeyboardHeight
    }

    var availableRect: CGRect {
        packaged.availableRect
    }

    var contentMaxSize: CGSize {
        packaged.contentMaxSize
    }

    func contentMaxSize(for kind: String) -> CGSize {
        packaged.contentMaxSize(for: kind)
    }

    var isClampedByKeyboard: Bool {
        packaged.isClampedByKeyboard
    }

    func separatedFromKeyboard(contentFrame: CGRect) -> Bool {
        packaged.separatedFromKeyboard(contentFrame: contentFrame)
    }
}

/// App-local compatibility value that delegates geometry to the package while
/// keeping package imports out of every rendering file.
nonisolated struct TimelineTrackpadSurfaceLayout: Equatable, Sendable {
    static let specialAreaStrokeOpacity =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity
    static let toolButtonSize =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.toolButtonSize
    static let controlMargin =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlMargin
    static let toolButtonSpacing =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.toolButtonSpacing
    static let toolButtonCount =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.toolButtonCount
    static let controlColumnTopInset =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlColumnTopInset
    static let controlColumnTrailingInset =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlColumnTrailingInset
    static let controlColumnSpacing =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlColumnSpacing
    static let specialAreaBottomInset =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.specialAreaBottomInset
    static let specialAreaRowCount =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.specialAreaRowCount
    static let compactSpecialAreaHeight =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.compactSpecialAreaHeight
    static let minimumMainTrackpadWidth =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.minimumMainTrackpadWidth
    static let topPlaybackBorderBottomExtension =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.topPlaybackBorderBottomExtension
    static let topPlaybackTransportLiftExtension =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension
    static let phoneTopPlaybackTransportLaneHeight =
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.phoneTopPlaybackTransportLaneHeight

    static var controlColumnWidth: CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlColumnWidth
    }

    static var controlColumnOuterWidth: CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.controlColumnOuterWidth
    }

    static var compactControlColumnHeight: CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.compactControlColumnHeight
    }

    let totalSize: CGSize
    let mainTrackpadFrame: CGRect
    let mainTrackpadSize: CGSize
    let controlColumnFrame: CGRect
    let zoomToolbarFrame: CGRect
    let specialAreaFrame: CGRect
    let dividerFrame: CGRect

    init(totalSize: CGSize, stretchesSpecialArea: Bool = true) {
        let packaged = TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout(
            totalSize: totalSize,
            stretchesSpecialArea: stretchesSpecialArea
        )
        self.totalSize = packaged.totalSize
        mainTrackpadFrame = packaged.mainTrackpadFrame
        mainTrackpadSize = packaged.mainTrackpadSize
        controlColumnFrame = packaged.controlColumnFrame
        zoomToolbarFrame = packaged.zoomToolbarFrame
        specialAreaFrame = packaged.specialAreaFrame
        dividerFrame = packaged.dividerFrame
    }

    static func specialAreaHeight(
        for totalHeight: CGFloat,
        stretches: Bool = true
    ) -> CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.specialAreaHeight(
            for: totalHeight,
            stretches: stretches
        )
    }

    static func bottomBorderExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.bottomBorderExtension(
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
    }

    static func transportLiftExtension(
        isPlaybackWidgetAtTop: Bool
    ) -> CGFloat {
        TaptionCoreEngine.PackagedTimelineTrackpadSurfaceLayout.transportLiftExtension(
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
    }
}

nonisolated enum LandscapeEditingZoomWidgetMetrics {
    static let horizontalPadding =
        TaptionCoreEngine.PackagedLandscapeEditingZoomWidgetMetrics.horizontalPadding
    static let buttonSpacing =
        TaptionCoreEngine.PackagedLandscapeEditingZoomWidgetMetrics.buttonSpacing
    static let minimumButtonSize =
        TaptionCoreEngine.PackagedLandscapeEditingZoomWidgetMetrics.minimumButtonSize
    static let verticalInset =
        TaptionCoreEngine.PackagedLandscapeEditingZoomWidgetMetrics.verticalInset

    static func buttonSize(slotSize: CGSize) -> CGFloat {
        TaptionCoreEngine.PackagedLandscapeEditingZoomWidgetMetrics.buttonSize(
            slotSize: slotSize
        )
    }
}
