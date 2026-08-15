import Foundation
import Testing
@testable import Taption

struct TimelineDragEdgeAutoScrollClockTests {
    @MainActor
    @Test func fixedCenterProgressDoesNotDependOnARefreshedLayoutSnapshot() throws {
        let progress = TimelineDragEdgeAutoScrollFixedCenterProgress()

        for expectedFrame in [612, 624, 636] {
            let currentFrame = progress.resolve(fallbackFrame: 600)
            let nudge = try #require(
                TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: -12,
                    contentWidth: 1_200,
                    totalFrames: 1_200,
                    currentFrame: currentFrame
                )
            )
            #expect(nudge.targetFrame == expectedFrame)
            progress.advance(to: nudge.targetFrame)
        }

        progress.reset()
        #expect(progress.resolve(fallbackFrame: 700) == 700)
    }

    @MainActor
    @Test func optionalImmediateTickFiresBeforeDisplayLink() {
        let clock = TimelineDragEdgeAutoScrollClock()
        var intervals: [TimeInterval] = []
        clock.configure { intervals.append($0) }

        clock.start(immediateTickInterval: 1.0 / 60.0)
        clock.stop()

        #expect(intervals.count == 1)
        #expect(abs(intervals[0] - (1.0 / 60.0)) < 0.000_001)
    }

    @MainActor
    @Test func displayLinkTimestampsDeliverDeterministicTickIntervals() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "edge-auto-scroll")
        )
        let clock = TimelineDragEdgeAutoScrollClock(
            refreshCoordinator: coordinator
        )
        var tickCount = 0
        var accumulatedInterval: TimeInterval = 0
        clock.configure { interval in
            tickCount += 1
            accumulatedInterval += interval
        }

        clock.start()
        #expect(coordinator.hasLease(for: clock))
        coordinator.displayLinkTickForTesting(
            timestamp: 10,
            targetTimestamp: 10 + (1.0 / 120.0)
        )
        coordinator.displayLinkTickForTesting(
            timestamp: 10 + (1.0 / 60.0),
            targetTimestamp: 10 + (1.0 / 40.0)
        )
        clock.stop()

        #expect(tickCount == 1)
        #expect(abs(accumulatedInterval - (1.0 / 60.0)) < 0.000_001)
        #expect(!coordinator.isDisplayLinkActive)
    }
}
