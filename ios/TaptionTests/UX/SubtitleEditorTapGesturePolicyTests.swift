import Testing
@testable import Taption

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

    @Test func doubleTapOnRowChromeBeginsTextEditing() {
        let intent = SubtitleEditorTapGesturePolicy.intent(
            target: .rowChrome,
            tapCount: 2,
            isGap: false,
            isTextEditing: false
        )

        #expect(intent == .beginTextEditing)
    }

    @Test func gapRowsCanAlsoEnterTextEditingWhileEditingRowsStillIgnoreTaps() {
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

        #expect(gapIntent == .beginTextEditing)
        #expect(editingIntent == .none)
    }
}
