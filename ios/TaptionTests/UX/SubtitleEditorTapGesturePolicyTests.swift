import Testing
@testable import Taption

struct SubtitleEditorTapGesturePolicyTests {
    @Test func singleTapOnSubtitleTextBeginsEditingFromNormalMode() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .beginTextEditing)
    }

    @Test func doubleTapOnSubtitleTextAlsoBeginsEditingFromNormalMode() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 2,
            isGap: false,
            isTextEditing: false,
            hasActiveEditingSession: false
        )

        #expect(intent == .beginTextEditing)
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

    @Test func normalModeTapTargetTableKeepsChromeAndTimeTagOutOfTextEditing() {
        #expect(
            SubtitleEditorTapGesturePolicy.intent(
                target: .subtitleText,
                tapCount: 1,
                isGap: false,
                isTextEditing: false,
                hasActiveEditingSession: false
            ) == .beginTextEditing
        )
        #expect(
            SubtitleEditorTapGesturePolicy.intent(
                target: .rowChrome,
                tapCount: 1,
                isGap: true,
                isTextEditing: false,
                hasActiveEditingSession: false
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
                hasActiveEditingSession: false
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
