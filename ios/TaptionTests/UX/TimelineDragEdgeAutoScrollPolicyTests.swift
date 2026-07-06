import CoreGraphics
import Testing
@testable import Taption

struct TimelineDragEdgeAutoScrollPolicyTests {
    @Test func returnsZeroAwayFromEdges() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 500,
            viewportWidth: 1_000
        )

        #expect(velocity == 0)
    }

    @Test func scrollsTowardEarlierContentNearLeftEdge() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 16,
            viewportWidth: 1_000,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(velocity == 540)
    }

    @Test func scrollsTowardLaterContentNearRightEdge() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 984,
            viewportWidth: 1_000,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(velocity == -540)
    }

    @Test func clampsThresholdForTinyViewports() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 1,
            viewportWidth: 80,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(abs(velocity - 702) < 0.001)
    }
}
