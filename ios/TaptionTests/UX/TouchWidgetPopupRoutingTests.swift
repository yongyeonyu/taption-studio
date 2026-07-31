import Testing
@testable import Taption

@Suite("Touch widget popup routing")
struct TouchWidgetPopupRoutingTests {
    @Test func popupStateBlocksTrackpadGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsTrackpadGestures)
        #expect(TouchWidgetPopupInteractionState.subtitleSplitPresented.allowsTrackpadGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsTrackpadGestures)
    }

    @Test func popupStateAlsoBlocksSubtitleTrackGestures() {
        #expect(TouchWidgetPopupInteractionState.idle.allowsSubtitleTrackGestures)
        #expect(!TouchWidgetPopupInteractionState.subtitleSplitPresented.allowsSubtitleTrackGestures)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.allowsSubtitleTrackGestures)
    }

    @Test func onlySplitPopupRoutesTrackpadToAnIsolatedPlayhead() {
        #expect(!TouchWidgetPopupInteractionState.idle.routesTrackpadToIsolatedSubtitleSplit)
        #expect(TouchWidgetPopupInteractionState.subtitleSplitPresented.routesTrackpadToIsolatedSubtitleSplit)
        #expect(!TouchWidgetPopupInteractionState.popupPresented.routesTrackpadToIsolatedSubtitleSplit)
    }

    @Test func frameDestinationNeverFallsBackToCanonicalWhileSplitPopupIsPresented() {
        #expect(TouchWidgetPopupInteractionState.idle.trackpadFrameDestination == .canonicalPlayhead)
        #expect(
            TouchWidgetPopupInteractionState.subtitleSplitPresented.trackpadFrameDestination
                == .subtitleSplitDivider
        )
        #expect(TouchWidgetPopupInteractionState.popupPresented.trackpadFrameDestination == .none)
    }

    @Test func popupStateAddsAccessibleTrackpadReason() {
        let value = TouchWidgetPopupInteractionState.popupPresented
            .trackpadAccessibilityValue(baseHint: AppUIStrings.timelineTrackpadHint)

        #expect(value.contains(AppUIStrings.timelineTrackpadHint))
        #expect(value.contains("Editing popup active"))
    }

    @Test func splitPopupExplainsItsLiveTrackpadRoute() {
        let value = TouchWidgetPopupInteractionState.subtitleSplitPresented
            .trackpadAccessibilityValue(baseHint: AppUIStrings.timelineTrackpadHint)

        #expect(value.contains(AppUIStrings.timelineTrackpadHint))
        #expect(value.contains("Subtitle split playhead active"))
    }
}
