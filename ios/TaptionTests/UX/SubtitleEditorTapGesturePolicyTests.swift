import Testing
@testable import Taption

struct SubtitleEditorTapGesturePolicyTests {
    @Test func singleTapOnSubtitleTextSelectsWithoutEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .select)
    }

    @Test func doubleTapOutsideASessionSelectsOnly() {
        // Owner (07-18, KEYBOARD_INPUT_SCENES.md): editing is entered only
        // via the pencil button / F2 — the old double-tap entry is retired.
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 2,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .select)
    }

    @Test func singleTapOnTimeTagSelectsOnly() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .timeTag,
            tapCount: 1,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .select)
    }

    @Test func doubleTapOnRowChromeOutsideASessionSelectsOnly() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .rowChrome,
            tapCount: 2,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .select)
    }

    @Test func doubleTapDuringASessionRetargetsEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .rowChrome,
            tapCount: 2,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: true
        )

        #expect(intent == .beginTextEditing)
    }

    @Test func gapDoubleTapsSelectAndActiveTextEditingIgnoresTaps() {
        let gapIntent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 2,
            isGap: true,
            isTextEditing: false,
            hasActiveEditingSession: false
        )
        let editingIntent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: true,
            hasActiveEditingSession: true
        )

        #expect(gapIntent == .select)
        #expect(editingIntent == .none)
    }

    @Test func singleTapOnSubtitleTextTransfersEditingWhenAnotherSessionIsActive() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: true
        )

        #expect(intent == .beginTextEditing)
    }

    @Test func singleTapOnGapRowChromeSelectsWhenAnotherSessionIsActive() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .rowChrome,
            tapCount: 1,
            isGap: true,
            isTextEditing: false,
            hasActiveEditingSession: true
        )

        #expect(intent == .select)
    }

    @Test func timeTagAccessoryRequestsTimingEditWhenNoEditingSessionExists() {
        let intent = SubtitleEditorTapGesturePolicy.timeTagIntent(
            hasActiveEditingSession: false
        )

        #expect(intent == .requestTimeTagEdit)
    }

    @Test func timeTagAccessoryTransfersEditingWhenAnotherSessionIsActive() {
        let intent = SubtitleEditorTapGesturePolicy.timeTagIntent(
            hasActiveEditingSession: true
        )

        #expect(intent == .beginTextEditing)
    }

    /// Owner (2026-07-29): "탭한 행으로 커서가 옮긴다". After a non-terminal
    /// exit the software keyboard stays up through the edit-exit retention
    /// hold while the canonical session is already nil. A row tap must still
    /// retarget the caret instead of degrading to selection-only, otherwise
    /// contract 1's retained keyboard is a dead keyboard.
    @Test func rowTapRetargetsEditingWhileTheEditExitKeyboardHoldKeepsTheKeyboardUp() {
        for target in [SubtitleEditorTapTarget.rowChrome, .subtitleText] {
            for tapCount in [1, 2] {
                #expect(
                    SubtitleEditorTapGesturePolicy.intent(
                        target: target,
                        tapCount: tapCount,
                        isGap: false,
                        isTextEditing: false,
                        hasActiveEditingSession: false,
                        hasRetainedSoftwareKeyboardFromEditing: true
                    ) == .beginTextEditing
                )
            }
        }
    }

    /// Reverse direction — the retained-keyboard term must not turn every tap
    /// into an edit. Without the hold a row tap still only selects (pencil/F2
    /// remains the sole editing entry), and a gap row still selects even while
    /// the hold is active because gaps carry no editable text.
    @Test func retainedKeyboardTermDoesNotTurnPlainTapsOrGapTapsIntoEditing() {
        #expect(
            SubtitleEditorTapGesturePolicy.intent(
                target: .subtitleText,
                tapCount: 1,
                isGap: false,
                isTextEditing: false,
                hasActiveEditingSession: false,
                hasRetainedSoftwareKeyboardFromEditing: false
            ) == .select
        )
        #expect(
            SubtitleEditorTapGesturePolicy.intent(
                target: .rowChrome,
                tapCount: 1,
                isGap: true,
                isTextEditing: false,
                hasActiveEditingSession: false,
                hasRetainedSoftwareKeyboardFromEditing: true
            ) == .select
        )
        // The time tag is a separate control: it opens the timing editor in a
        // retained-keyboard, session-less state exactly as in normal mode.
        #expect(
            SubtitleEditorTapGesturePolicy.timeTagIntent(
                hasActiveEditingSession: false
            ) == .requestTimeTagEdit
        )
        // A row already owning the caret still consumes its own taps.
        #expect(
            SubtitleEditorTapGesturePolicy.intent(
                target: .subtitleText,
                tapCount: 1,
                isGap: false,
                isTextEditing: true,
                hasActiveEditingSession: false,
                hasRetainedSoftwareKeyboardFromEditing: true
            ) == .none
        )
    }

    /// The retarget must reuse the keyboard-preserving transfer handoff, not a
    /// bare focus request — otherwise the incoming row starts while the hold is
    /// still flagged as a post-exit residue.
    @Test func retainedKeyboardResumePreservesTheKeyboardAcrossTheTransfer() {
        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: false,
                controllerRoutesSpecialNavigationToTextEditing: false,
                hasRetainedSoftwareKeyboardFromEditing: true
            )
        )
        // Reverse: a first entry with no keyboard anywhere still uses the
        // blur shield only.
        #expect(
            !KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: false,
                controllerRoutesSpecialNavigationToTextEditing: false,
                hasRetainedSoftwareKeyboardFromEditing: false
            )
        )
        // Unchanged: a live row-to-row transfer preserves as before.
        #expect(
            KeyboardNavigationOverlayPolicy.shouldPreserveKeyboardForTextEditingTransfer(
                hasCurrentEditingTarget: true,
                controllerRoutesSpecialNavigationToTextEditing: false,
                hasRetainedSoftwareKeyboardFromEditing: false
            )
        )
    }
}
