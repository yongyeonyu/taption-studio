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
    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): outside an editing session a
    /// row tap SELECTS — never edits, never summons a keyboard. Editing is
    /// entered only via the pencil transport button / hardware F2. Inside an
    /// active session a single tap retargets the session to the tapped row
    /// (continuous editing); the old double-tap entry from normal mode is
    /// retired along with the trackpad double-tap.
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
               !isGap,
               target == .rowChrome || target == .subtitleText {
                return .beginTextEditing
            }
            return .select
        }

        if tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            return hasActiveEditingSession && !isGap ? .beginTextEditing : .select
        }

        return .none
    }

    static func timeTagIntent(hasActiveEditingSession: Bool) -> SubtitleEditorAccessoryIntent {
        hasActiveEditingSession ? .beginTextEditing : .requestTimeTagEdit
    }
}
