import CoreGraphics
import Testing
@testable import Taption

@Suite("Timeline viewport global multi-touch ownership")
struct TimelineViewportMultitouchLayerTests {
    @Test func globalOwnerAllowsOneOrTwoFingerPan() {
        #expect(TimelineViewportNavigationRecognizerPolicy.minimumPanTouches == 1)
        #expect(TimelineViewportNavigationRecognizerPolicy.maximumPanTouches == 2)
    }

    @Test func navigationRejectsVerticalDominantPan() {
        #expect(TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 400, y: 30)
        ))
        #expect(!TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 30, y: 400)
        ))
    }
}
