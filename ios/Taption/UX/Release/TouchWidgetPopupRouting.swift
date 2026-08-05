enum TouchWidgetPopupInteractionState: Equatable, Sendable {
    case idle
    case subtitleSplitPresented
    case popupPresented

    var allowsTrackpadGestures: Bool {
        self != .popupPresented
    }

    var allowsSubtitleTrackGestures: Bool {
        self == .idle
    }

    /// The split popup owns a private playhead. Trackpad motion must update
    /// that draft only and must not pause playback-follow, zoom, or persist the
    /// canonical timeline viewport behind the popup.
    var routesTrackpadToIsolatedSubtitleSplit: Bool {
        self == .subtitleSplitPresented
    }

    var trackpadFrameDestination: TouchWidgetTrackpadFrameDestination {
        switch self {
        case .idle:
            return .canonicalPlayhead
        case .subtitleSplitPresented:
            return .subtitleSplitDivider
        case .popupPresented:
            return .none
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

    /// Stable snake_case name for `trackpad_gesture_route_resolved`.
    var diagnosticName: String {
        switch self {
        case .idle:
            return "idle"
        case .subtitleSplitPresented:
            return "subtitle_split_presented"
        case .popupPresented:
            return "popup_presented"
        }
    }
}

enum TouchWidgetTrackpadFrameDestination: Equatable, Sendable {
    case canonicalPlayhead
    case subtitleSplitDivider
    case none

    /// Stable snake_case name for `trackpad_gesture_route_resolved`.
    var diagnosticName: String {
        switch self {
        case .canonicalPlayhead:
            return "canonical_playhead"
        case .subtitleSplitDivider:
            return "subtitle_split_divider"
        case .none:
            return "none"
        }
    }
}

/// Which owner actually won one touch-widget gesture.
///
/// Owner 10-step items 7+8: "터치 위젯이 이상함" reports could not be told apart —
/// a pad drag that moved nothing, a pad drag that moved the 자막 분할 diamond and
/// a pad drag a popup swallowed all looked identical in the log. This is the
/// decision itself, recorded once per gesture rather than inferred from effects.
enum TouchWidgetTrackpadGestureRoute: String, Equatable, Sendable {
    case canonicalPlayhead = "canonical_playhead"
    case subtitleSplitDivider = "subtitle_split_divider"
    case subtitleSplitHandle = "subtitle_split_handle"
    /// The 자막 분할 dialog's own 취소/확인, claimed by a one-finger tap. Spelled
    /// apart from `subtitleSplitHandle` because a tap and a drag inside the same
    /// dialog reach different owners, and a row that named the handle for a tap
    /// would send the next triage to the wrong one.
    case subtitleSplitTapAction = "subtitle_split_tap_action"
    case homeRecentList = "home_recent_list"
    case suppressedByPopup = "suppressed_by_popup"

    /// The winner, in the same precedence the gesture handlers apply: a claimed
    /// split tap action, split handle or Home card returns before any frame
    /// destination is read, and a popup that owns the pad outranks both
    /// remaining destinations.
    static func resolve(
        destination: TouchWidgetTrackpadFrameDestination,
        claimsSubtitleSplitHandle: Bool,
        claimsHomeRecentList: Bool,
        claimsSubtitleSplitTapAction: Bool = false
    ) -> TouchWidgetTrackpadGestureRoute {
        if claimsSubtitleSplitTapAction { return .subtitleSplitTapAction }
        if claimsSubtitleSplitHandle { return .subtitleSplitHandle }
        if claimsHomeRecentList { return .homeRecentList }
        switch destination {
        case .canonicalPlayhead:
            return .canonicalPlayhead
        case .subtitleSplitDivider:
            return .subtitleSplitDivider
        case .none:
            return .suppressedByPopup
        }
    }
}
