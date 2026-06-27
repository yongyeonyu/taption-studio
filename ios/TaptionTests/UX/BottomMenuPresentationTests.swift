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

    @Test func exitMenuUsesNeutralChromeInsteadOfDestructiveRole() {
        #expect(BottomMenuItemPresentation.exitChromePolicy == "neutral")
        #expect(BottomMenuItemPresentation.exitButtonRole == nil)
    }
}
