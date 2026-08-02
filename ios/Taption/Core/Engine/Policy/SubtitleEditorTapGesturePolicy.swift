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
    /// Subtitle-text taps enter editing from normal mode and retarget an active
    /// session. Row chrome remains selection-only outside editing; once a
    /// session exists it may retarget the caret to that row as well.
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
        let resumesEditing = hasActiveEditingSession

        if tapCount == 1 {
            if !isGap,
               target == .subtitleText
                    || (resumesEditing && target == .rowChrome) {
                return .beginTextEditing
            }
            return .select
        }

        if tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            let beginsEditing = !isGap
                && (target == .subtitleText || resumesEditing)
            return beginsEditing ? .beginTextEditing : .select
        }

        return .none
    }

    static func timeTagIntent(hasActiveEditingSession: Bool) -> SubtitleEditorAccessoryIntent {
        hasActiveEditingSession ? .beginTextEditing : .requestTimeTagEdit
    }
}
