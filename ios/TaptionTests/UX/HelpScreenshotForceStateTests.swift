import Testing
@testable import Taption

/// Unit coverage for the DEX-171/173/176 Help-screenshot force-state seams'
/// pure decision logic. The seam *visuals* (purple playhead, pre-selected style
/// tab) are SwiftUI-only and covered by the automated capture flow, but the
/// flag-parsing + channel-gating decisions are unit-testable here.
struct HelpScreenshotForceStateTests {
    // MARK: - HelpScreenshotForceState.isEnabled

    @Test func isEnabledRequiresFlagValueOneAndChannelEligibility() {
        #expect(
            HelpScreenshotForceState.isEnabled(
                "AISS_FORCE_FINE_SCRUB_PLAYHEAD",
                environment: ["AISS_FORCE_FINE_SCRUB_PLAYHEAD": "1"],
                channelEligible: true
            )
        )
        // Wrong value is inert.
        #expect(
            !HelpScreenshotForceState.isEnabled(
                "AISS_FORCE_FINE_SCRUB_PLAYHEAD",
                environment: ["AISS_FORCE_FINE_SCRUB_PLAYHEAD": "0"],
                channelEligible: true
            )
        )
        // Missing flag is inert.
        #expect(
            !HelpScreenshotForceState.isEnabled(
                "AISS_FORCE_FINE_SCRUB_PLAYHEAD",
                environment: [:],
                channelEligible: true
            )
        )
    }

    @Test func isEnabledIsInertWhenChannelNotEligible() {
        // Release-inert guarantee: even with the flag set, a non-internal channel
        // never activates the seam.
        #expect(
            !HelpScreenshotForceState.isEnabled(
                "AISS_FORCE_FINE_SCRUB_PLAYHEAD",
                environment: ["AISS_FORCE_FINE_SCRUB_PLAYHEAD": "1"],
                channelEligible: false
            )
        )
    }

    // MARK: - HelpScreenshotForceState.value

    @Test func valueTrimsAndGatesOnChannel() {
        #expect(
            HelpScreenshotForceState.value(
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "  background \n"],
                channelEligible: true
            ) == "background"
        )
        #expect(
            HelpScreenshotForceState.value(
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": ""],
                channelEligible: true
            ) == nil
        )
        #expect(
            HelpScreenshotForceState.value(
                "AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB",
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "background"],
                channelEligible: false
            ) == nil
        )
    }

    // MARK: - SubtitleStylePopupView.forcedInitialStyleTab

    @Test func forcedInitialStyleTabMapsKnownTabs() {
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "background"],
                channelEligible: true
            ) == .background
        )
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "effect"],
                channelEligible: true
            ) == .effect
        )
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "export"],
                channelEligible: true
            ) == nil
        )
    }

    @Test func forcedInitialStyleTabIsNilForUnknownOrInertChannel() {
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "nonsense"],
                channelEligible: true
            ) == nil
        )
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: [:],
                channelEligible: true
            ) == nil
        )
        // Release-inert: valid value but non-internal channel -> no forced tab.
        #expect(
            SubtitleStylePopupView.forcedInitialStyleTab(
                environment: ["AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB": "background"],
                channelEligible: false
            ) == nil
        )
    }

    @Test func footerExportForceStateIsInternalOnly() {
        let environment = ["AISS_FORCE_SUBTITLE_STYLE_FOOTER_EXPORT": "1"]
        #expect(
            SubtitleStyleFooterExportPopupView.forcesPresentation(
                environment: environment,
                channelEligible: true
            )
        )
        #expect(
            !SubtitleStyleFooterExportPopupView.forcesPresentation(
                environment: environment,
                channelEligible: false
            )
        )
    }
}
