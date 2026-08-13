import TaptionCoreEngine

enum TouchWidgetPopupInteractionState: Equatable, Sendable {
    case idle
    case subtitleSplitPresented
    case popupPresented

    private var packaged: TaptionCoreEngine.PackagedTouchWidgetPopupInteractionState {
        switch self {
        case .idle: return .idle
        case .subtitleSplitPresented: return .subtitleSplitPresented
        case .popupPresented: return .popupPresented
        }
    }

    var allowsTrackpadGestures: Bool {
        packaged.allowsTrackpadGestures
    }

    var allowsSubtitleTrackGestures: Bool {
        packaged.allowsSubtitleTrackGestures
    }

    var routesTrackpadToIsolatedSubtitleSplit: Bool {
        packaged.routesTrackpadToIsolatedSubtitleSplit
    }

    var trackpadFrameDestination: TouchWidgetTrackpadFrameDestination {
        switch packaged.trackpadFrameDestination {
        case .canonicalPlayhead: return .canonicalPlayhead
        case .subtitleSplitDivider: return .subtitleSplitDivider
        case .none: return .none
        }
    }

    func trackpadAccessibilityValue(baseHint: String) -> String {
        switch self {
        case .idle:
            return baseHint
        case .subtitleSplitPresented:
            return "\(baseHint). Subtitle split playhead active"
        case .popupPresented:
            return "\(baseHint). Editing popup active"
        }
    }

    var diagnosticName: String {
        packaged.diagnosticName
    }
}

enum TouchWidgetTrackpadFrameDestination: Equatable, Sendable {
    case canonicalPlayhead
    case subtitleSplitDivider
    case none

    fileprivate var packaged: TaptionCoreEngine.PackagedTouchWidgetTrackpadFrameDestination {
        switch self {
        case .canonicalPlayhead: return .canonicalPlayhead
        case .subtitleSplitDivider: return .subtitleSplitDivider
        case .none: return .none
        }
    }

    var diagnosticName: String {
        packaged.diagnosticName
    }
}

enum TouchWidgetTrackpadGestureRoute: String, Equatable, Sendable {
    case canonicalPlayhead = "canonical_playhead"
    case subtitleSplitDivider = "subtitle_split_divider"
    case subtitleSplitHandle = "subtitle_split_handle"
    case subtitleSplitTapAction = "subtitle_split_tap_action"
    case homeRecentList = "home_recent_list"
    case suppressedByPopup = "suppressed_by_popup"

    static func resolve(
        destination: TouchWidgetTrackpadFrameDestination,
        claimsSubtitleSplitHandle: Bool,
        claimsHomeRecentList: Bool,
        claimsSubtitleSplitTapAction: Bool = false
    ) -> TouchWidgetTrackpadGestureRoute {
        switch TaptionCoreEngine.PackagedTouchWidgetTrackpadGestureRoute.resolve(
            destination: destination.packaged,
            claimsSubtitleSplitHandle: claimsSubtitleSplitHandle,
            claimsHomeRecentList: claimsHomeRecentList,
            claimsSubtitleSplitTapAction: claimsSubtitleSplitTapAction
        ) {
        case .canonicalPlayhead: return .canonicalPlayhead
        case .subtitleSplitDivider: return .subtitleSplitDivider
        case .subtitleSplitHandle: return .subtitleSplitHandle
        case .subtitleSplitTapAction: return .subtitleSplitTapAction
        case .homeRecentList: return .homeRecentList
        case .suppressedByPopup: return .suppressedByPopup
        }
    }
}
