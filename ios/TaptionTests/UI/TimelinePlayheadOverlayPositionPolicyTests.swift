import Testing
@testable import Taption

struct TimelinePlayheadOverlayPositionPolicyTests {
    @Test func livePositionSelectsProjectedBridge() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 40, topY: 20, bottomY: 30)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: true
            ) == live
        )
    }

    @Test func committedPositionKeepsBaseBridge() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 40, topY: 20, bottomY: 30)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: false
            ) == base
        )
    }
}
