import Foundation

nonisolated enum SubtitleEditorTapTarget: Equatable, Sendable {
    case rowChrome
    case timeTag
    case subtitleText
}

nonisolated enum SubtitleEditorTapIntent: Equatable, Sendable {
    case none
    case select
    case beginTextEditing
}

nonisolated enum SubtitleEditorAccessoryIntent: Equatable, Sendable {
    case requestTimeTagEdit
    case beginTextEditing
}

nonisolated enum SubtitleEditorTapGesturePolicy {
    /// Normal-mode taps are selection-only. Once a canonical editing session
    /// exists, subtitle-text and row-chrome taps may retarget its caret.
    ///
    /// A tap on another row is a RETARGET, never an end-and-restart — but only
    /// while the canonical editing session is alive. Residual keyboard or
    /// responder state is not authority to create a new editing session.
    static func intent(
        target: SubtitleEditorTapTarget,
        tapCount: Int,
        isGap: Bool,
        isTextEditing: Bool,
        hasActiveEditingSession: Bool
    ) -> SubtitleEditorTapIntent {
        guard !isTextEditing else { return .none }
        let retargetsEditing = hasActiveEditingSession && !isGap

        if tapCount == 1 {
            if retargetsEditing,
               target == .subtitleText || target == .rowChrome {
                return .beginTextEditing
            }
            return .select
        }

        if tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            return retargetsEditing ? .beginTextEditing : .select
        }

        return .none
    }

    static func timeTagIntent(hasActiveEditingSession: Bool) -> SubtitleEditorAccessoryIntent {
        hasActiveEditingSession ? .beginTextEditing : .requestTimeTagEdit
    }
}
