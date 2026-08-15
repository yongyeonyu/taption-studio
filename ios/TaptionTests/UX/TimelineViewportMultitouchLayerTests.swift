import CoreGraphics
import Testing
@testable import Taption

@Suite("Timeline viewport global multi-touch ownership")
struct TimelineViewportMultitouchLayerTests {
    @Test func globalOwnerReservesTwoFingerInputForPinch() {
        #expect(TimelineViewportNavigationRecognizerPolicy.minimumPanTouches == 1)
        #expect(TimelineViewportNavigationRecognizerPolicy.maximumPanTouches == 1)
    }

    @Test func navigationRejectsVerticalDominantPan() {
        #expect(TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 400, y: 30)
        ))
        #expect(!TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 30, y: 400)
        ))
    }

    @Test func rawTouchScrubYieldsAsSoonAsSecondTouchArrives() {
        #expect(!TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 0,
            incomingTouchCount: 1
        ))
        #expect(TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 0,
            incomingTouchCount: 2
        ))
        #expect(TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 1,
            incomingTouchCount: 1
        ))
    }
}
