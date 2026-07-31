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
}

enum TouchWidgetTrackpadFrameDestination: Equatable, Sendable {
    case canonicalPlayhead
    case subtitleSplitDivider
    case none
}
