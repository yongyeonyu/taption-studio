enum TouchWidgetPopupInteractionState: Equatable, Sendable {
    case idle
    case popupPresented

    var allowsTrackpadGestures: Bool {
        self == .idle
    }

    var allowsSubtitleTrackGestures: Bool {
        self == .idle
    }

    func trackpadAccessibilityValue(baseHint: String) -> String {
        switch self {
        case .idle:
            return baseHint
        case .popupPresented:
            return "\(baseHint). Editing popup active"
        }
    }
}
