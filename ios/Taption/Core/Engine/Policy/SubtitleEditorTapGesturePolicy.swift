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
    ///
    /// Owner (2026-07-29, 계약 1 후속): "탭한 행으로 커서가 옮긴다". A tap on
    /// another row is a RETARGET, never an end-and-restart — the caret moves to
    /// the tapped row while the software keyboard stays up. That already held
    /// while a canonical session was live; it now also holds while the
    /// edit-exit retention hold keeps the keyboard up with no session
    /// (`EditorTextInputNavigationController.isEditExitKeyboardRetentionHoldActive`).
    /// Without that second term, contract 1's retained keyboard reaches a dead
    /// state: the keyboard is on screen but every row tap only selects.
    ///
    /// `hasRetainedSoftwareKeyboardFromEditing` must be the edit-exit hold
    /// specifically, not `isKeyboardRetentionActive` — transient marker/search
    /// keyboards in `internalPlayback` must keep selecting.
    static func intent(
        target: SubtitleEditorTapTarget,
        tapCount: Int,
        isGap: Bool,
        isTextEditing: Bool,
        hasActiveEditingSession: Bool,
        hasRetainedSoftwareKeyboardFromEditing: Bool = false
    ) -> SubtitleEditorTapIntent {
        guard !isTextEditing else { return .none }
        let resumesEditing =
            hasActiveEditingSession || hasRetainedSoftwareKeyboardFromEditing

        if tapCount == 1 {
            if resumesEditing,
               !isGap,
               target == .rowChrome || target == .subtitleText {
                return .beginTextEditing
            }
            return .select
        }

        if tapCount >= 2 && (target == .rowChrome || target == .subtitleText) {
            return resumesEditing && !isGap ? .beginTextEditing : .select
        }

        return .none
    }

    static func timeTagIntent(hasActiveEditingSession: Bool) -> SubtitleEditorAccessoryIntent {
        hasActiveEditingSession ? .beginTextEditing : .requestTimeTagEdit
    }
}
