/// UI-framework-free contract for app-owned Settings chrome.
///
/// Values preserve the shipping layout. Color is intentionally resolved by
/// the app from the active editor palette so changing themes updates every
/// conforming control without duplicating color policy in this package.
public struct TaptionSettingsComponentTokens: Equatable, Sendable {
    public struct Slider: Equatable, Sendable {
        public let controlWidth = 140.0
        public let valueBadgeWidth = 58.0
        public let valueBadgeHeight = 24.0
        public let stepButtonWidth = 32.0
        public let stepButtonHeight = 24.0
    }

    public struct Popup: Equatable, Sendable {
        public let menuWidth = 300.0
        public let standardCardWidth = 440.0
        public let compactCardWidth = 360.0
        public let minimumCardWidth = 280.0
        public let regularWidth = 720.0
        public let regularHeight = 640.0
        public let compactWidth = 390.0
        public let compactHeight = 638.0
        public let panelInset = 14.0
        public let constrainedPanelInset = 8.0
        public let stackSpacing = 8.0
        public let constrainedStackSpacing = 4.0
        public let headerHeight = 44.0
        public let footerHeight = 44.0
        public let minimumFlexibleContentHeight = 64.0
        public let footerRestingInset = 14.0
    }

    public struct Dropdown: Equatable, Sendable {
        public let compactVisibleHeight = 24.0
        public let standardVisibleHeight = 32.0
        public let horizontalPadding = 10.0
    }

    public let slider = Slider()
    public let popup = Popup()
    public let dropdown = Dropdown()

    public init() {}
}

public extension TaptionComponentDesignTokens {
    var settings: TaptionSettingsComponentTokens { .init() }
}
