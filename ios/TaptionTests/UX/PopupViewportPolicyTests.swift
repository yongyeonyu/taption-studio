import CoreGraphics
import Testing
@testable import Taption

struct PopupViewportPolicyTests {
    @Test func preservesPreferredPanelOnLargeViewport() {
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 620, height: 724),
                viewport: CGSize(width: 1_366, height: 1_024)
            ) == CGSize(width: 620, height: 724)
        )
    }

    @Test func clampsPanelInsidePhonePortraitAndLandscapeMargins() {
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 390, height: 638),
                viewport: CGSize(width: 393, height: 852)
            ) == CGSize(width: 369, height: 638)
        )
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 390, height: 638),
                viewport: CGSize(width: 852, height: 393)
            ) == CGSize(width: 390, height: 369)
        )
    }

    @Test func reducesScrollableContentByThePanelHeightDeficit() {
        #expect(
            PopupViewportPolicy.flexibleContentHeight(
                preferred: 326,
                preferredPanelHeight: 638,
                resolvedPanelHeight: 369,
                minimum: 64
            ) == 64
        )
        #expect(
            PopupViewportPolicy.flexibleContentHeight(
                preferred: 366,
                preferredPanelHeight: 520,
                resolvedPanelHeight: 369,
                minimum: 96
            ) == 215
        )
    }
}
