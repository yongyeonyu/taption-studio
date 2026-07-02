import Testing
@testable import Taption

struct BottomMenuPresentationTests {
    @Test func selectedEnabledMenuUsesFluorescentPink() {
        #expect(BottomMenuItemPresentation.selectedTextHex == "#FF0AA8")
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func pressedEnabledMenuUsesSameSelectedFeedback() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: false,
                isPressed: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func disabledMenuStaysDimInsteadOfSelected() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: false,
                isSelected: true
            ) == BottomMenuItemPresentation.normalTextHex
        )
        #expect(BottomMenuItemPresentation.foregroundOpacity(isEnabled: false) == 0.30)
    }

    @Test func bottomMenuTextIsLoweredSlightly() {
        #expect(BottomMenuItemPresentation.loweredTextOffsetY == 2)
    }

    @Test func progressBarKeepsSmallRecognitionProgressVisible() {
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.textProgressSpacing == 2)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.12) == 0.22)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.62) == 0.62)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.7) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(.nan) == 0.22)
    }

    @Test func exitMenuUsesNeutralChromeInsteadOfDestructiveRole() {
        #expect(BottomMenuItemPresentation.exitChromePolicy == "neutral")
        #expect(BottomMenuItemPresentation.exitButtonRole == nil)
    }
}
