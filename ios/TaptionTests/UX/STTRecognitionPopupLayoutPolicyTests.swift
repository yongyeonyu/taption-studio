import CoreGraphics
import Testing
@testable import Taption

struct STTRecognitionPopupLayoutPolicyTests {
    @Test func regularWidthExpandsForLocalizedModelRowsThenClampsToSafeViewport() {
        let expanded = STTRecognitionPopupLayoutPolicy.idealWidth(
            availableWidth: 1_024,
            isCompact: false,
            measuredTexts: ["A localized recognition model title that needs more room"]
        )
        #expect(expanded >= STTRecognitionPopupLayoutPolicy.regularMinimumWidth)
        #expect(expanded <= STTRecognitionPopupLayoutPolicy.regularMaximumWidth)

        let constrained = STTRecognitionPopupLayoutPolicy.idealWidth(
            availableWidth: 460,
            isCompact: false,
            measuredTexts: [String(repeating: "wide ", count: 80)]
        )
        #expect(constrained == 424)
    }

    @Test func compactWidthKeepsThePhoneSheetInsideItsSafeViewport() {
        #expect(
            STTRecognitionPopupLayoutPolicy.idealWidth(
                availableWidth: 390,
                isCompact: true,
                measuredTexts: [String(repeating: "wide ", count: 80)]
            ) == STTRecognitionPopupLayoutPolicy.compactPreferredWidth
        )
        #expect(
            STTRecognitionPopupLayoutPolicy.idealWidth(
                availableWidth: 280,
                isCompact: true,
                measuredTexts: []
            ) == 244
        )
    }

    @Test func heightFollowsContentUntilTheSafeViewportRequiresScrolling() {
        #expect(
            STTRecognitionPopupLayoutPolicy.idealHeight(
                availableHeight: 1_000,
                contentHeight: 328
            ) == 328
        )
        #expect(
            STTRecognitionPopupLayoutPolicy.idealHeight(
                availableHeight: 420,
                contentHeight: 900
            ) == 384
        )
        #expect(
            STTRecognitionPopupLayoutPolicy.isVerticallyConstrained(
                availableHeight: 420,
                contentHeight: 900
            )
        )
        #expect(
            !STTRecognitionPopupLayoutPolicy.isVerticallyConstrained(
                availableHeight: 1_000,
                contentHeight: 328
            )
        )
    }
}
