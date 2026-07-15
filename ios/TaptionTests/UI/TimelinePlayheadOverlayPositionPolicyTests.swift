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

    @Test func fixedCenterLivePositionKeepsAllPlayheadWidgetsAtBaseX() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 400, topY: 20, bottomY: 30)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: true,
                keepsBaseXForLivePosition: true
            ) == base
        )
    }

    @Test func fixedCenterPinsLivePositionEvenAtFitWidth() {
        #expect(
            TimelinePlayheadOverlayPositionPolicy.keepsBaseXForLivePosition(
                usesFixedCenterPlayhead: true,
                isPlaying: true,
                contentWidth: 1_000,
                viewportWidth: 1_000
            )
        )
    }

    @Test func legacyCenteredPlaybackPinsOnlyZoomedTimeline() {
        #expect(
            TimelinePlayheadOverlayPositionPolicy.keepsBaseXForLivePosition(
                usesFixedCenterPlayhead: false,
                isPlaying: true,
                contentWidth: 4_000,
                viewportWidth: 1_000
            )
        )
        #expect(
            !TimelinePlayheadOverlayPositionPolicy.keepsBaseXForLivePosition(
                usesFixedCenterPlayhead: false,
                isPlaying: true,
                contentWidth: 1_000,
                viewportWidth: 1_000
            )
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
