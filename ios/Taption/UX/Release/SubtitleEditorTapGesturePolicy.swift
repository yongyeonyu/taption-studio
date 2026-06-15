import Foundation

enum SubtitleEditorTapTarget: Equatable, Sendable {
    case rowChrome
    case timeTag
    case subtitleText
}

enum SubtitleEditorTapIntent: Equatable, Sendable {
    case none
    case select
    case beginTextEditing
}

enum SubtitleEditorAccessoryIntent: Equatable, Sendable {
    case requestTimeTagEdit
    case beginTextEditing
}

enum SubtitleEditorTapGesturePolicy {
    static func intent(
        target: SubtitleEditorTapTarget,
        tapCount: Int,
        isGap: Bool,
        isTextEditing: Bool,
        hasActiveEditingSession: Bool
    ) -> SubtitleEditorTapIntent {
        guard !isTextEditing else { return .none }

        if tapCount == 1 {
            if hasActiveEditingSession,
               target == .rowChrome || target == .subtitleText {
                return .beginTextEditing
            }
            return .select
        }

        if tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            return .beginTextEditing
        }

        return .none
    }

    static func timeTagIntent(hasActiveEditingSession: Bool) -> SubtitleEditorAccessoryIntent {
        hasActiveEditingSession ? .beginTextEditing : .requestTimeTagEdit
    }
}
