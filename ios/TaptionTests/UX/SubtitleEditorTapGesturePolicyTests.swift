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
}
