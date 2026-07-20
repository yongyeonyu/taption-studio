import Foundation
import Testing
@testable import Taption

struct TimelineDragEdgeAutoScrollClockTests {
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
        let clock = TimelineDragEdgeAutoScrollClock()
        var tickCount = 0
        var accumulatedInterval: TimeInterval = 0
        clock.configure { interval in
            tickCount += 1
            accumulatedInterval += interval
        }

        clock.start()
        clock.handleTick(10)
        clock.handleTick(10 + (1.0 / 60.0))
        clock.stop()

        #expect(tickCount == 1)
        #expect(abs(accumulatedInterval - (1.0 / 60.0)) < 0.000_001)
    }
}
