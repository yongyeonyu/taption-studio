import CoreGraphics
import Testing
@testable import Taption

struct VideoPlayerPanelViewportPolicyTests {
    @Test func liftedMenuRailLetsVideoStartAtWidgetBaselineAndExpandLeftFor16By9() {
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: CGSize(width: 720, height: 500),
            compact: false,
            topMenuRailLift: 80
        )

        #expect(rect.minY == 0)
        #expect(rect.height == 500)
        #expect(abs(rect.maxX - 720) <= 0.0001)
        #expect(abs(rect.width - 500.0 * 16.0 / 9.0) <= 0.0001)
        #expect(rect.minX < 0)
    }

    @Test func inlineMenuRailReservesOnlyTheVisibleMenuOverlap() {
        let size = CGSize(width: 720, height: 500)
        let topInset = EditorTopChromePresentation.controlsTopInset(forPanelHeight: size.height)
        let rect = VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect(
            in: size,
            compact: false,
            topMenuRailLift: 20
        )

        #expect(abs(rect.minY - (topInset + VideoPlayerPanelViewportPolicy.menuRailControlHeight - 20)) <= 0.0001)
        #expect(abs(rect.height - (size.height - rect.minY)) <= 0.0001)
        #expect(abs(rect.maxX - size.width) <= 0.0001)
        #expect(abs((rect.width / rect.height) - (16.0 / 9.0)) <= 0.0001)
    }
}
