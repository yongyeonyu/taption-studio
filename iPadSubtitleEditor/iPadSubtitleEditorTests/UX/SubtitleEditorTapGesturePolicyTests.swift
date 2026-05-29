import Testing
@testable import iPadSubtitleEditor

struct SubtitleEditorTapGesturePolicyTests {
    @Test func singleTapOnSubtitleTextSelectsWithoutEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: false
        )

        #expect(intent == .select)
    }

    @Test func doubleTapOnSubtitleTextBeginsTextEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 2,
            isGap: false,
            isTextEditing: false
        )

        #expect(intent == .beginTextEditing)
    }

    @Test func singleTapOnTimeTagSelectsOnly() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .timeTag,
            tapCount: 1,
            isGap: false,
            isTextEditing: false
        )

        #expect(intent == .select)
    }

    @Test func doubleTapOnRowChromeDoesNotOpenTextEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .rowChrome,
            tapCount: 2,
            isGap: false,
            isTextEditing: false
        )

        #expect(intent == .none)
    }

    @Test func gapOrAlreadyEditingRowsIgnoreDisplayTapPolicy() {
        let gapIntent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 2,
            isGap: true,
            isTextEditing: false
        )
        let editingIntent = SubtitleEditorTapGesturePolicy.intent(
            target: .subtitleText,
            tapCount: 1,
            isGap: false,
            isTextEditing: true
        )

        #expect(gapIntent == .none)
        #expect(editingIntent == .none)
    }
}
