import Testing
@testable import iPadSubtitleEditor

@Suite("Touch widget popup routing")
struct TouchWidgetPopupRoutingTests {
    @Test func popupStateBlocksTrackpadGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsTrackpadGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsTrackpadGestures)
    }

    @Test func popupStateAlsoBlocksSubtitleTrackGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsSubtitleTrackGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsSubtitleTrackGestures)
    }

    @Test func popupStateAddsAccessibleTrackpadReason() {
        let value = TouchWidgetPopupInteractionState.popupPresented
            .trackpadAccessibilityValue(baseHint: AppUIStrings.timelineTrackpadHint)

        #expect(value.contains(AppUIStrings.timelineTrackpadHint))
        #expect(value.contains("Editing popup active"))
    }
}
