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
