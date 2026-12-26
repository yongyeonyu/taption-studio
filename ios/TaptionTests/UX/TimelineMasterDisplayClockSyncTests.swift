import Foundation
import QuartzCore
import Testing
@testable import Taption

@MainActor
struct TimelineMasterDisplayClockSyncTests {
    private final class MockRefreshClient: SceneDisplayRefreshClient {
        let id: String
        let onTick: (String) -> Void

        init(id: String, onTick: @escaping (String) -> Void) {
            self.id = id
            self.onTick = onTick
        }

        func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
            _ = tick
            onTick(id)
        }
    }

    @Test func mailboxClientAlwaysDispatchesBeforeTimelineRenderClocksRegardlessOfRegistrationOrder() {
        var nonFirstCount = 0
        for trial in 0..<24 {
            let coordinator = SceneDisplayRefreshCoordinator(
                sceneID: .init(rawValue: "w3-phase-order-\(trial)")
            )
            var order: [String] = []
            var clients: [MockRefreshClient] = []
            for idx in 0..<6 {
                let renderClient = MockRefreshClient(id: "render_\(idx)") { order.append($0) }
                clients.append(renderClient)
                coordinator.acquireContinuousLease(reason: .timelineRenderClock, client: renderClient)
            }
            let mailboxClient = MockRefreshClient(id: "mailbox") { order.append($0) }
            clients.append(mailboxClient)
            coordinator.acquireContinuousLease(reason: .videoPlaybackTimeMailbox, client: mailboxClient)

            coordinator.displayLinkTickForTesting()
            withExtendedLifetime(clients) {
                if order.first != "mailbox" {
                    nonFirstCount += 1
                }
            }
        }
        #expect(nonFirstCount == 0)
    }

    @Test func threeTimelineRenderClocksShareIdenticalFrameAndTimeAcrossBoundaryOnSharedTick() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "w3-cross-lane-sync")
        )
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 3_000,
            fps: 30,
            segments: [],
            clips: []
        )
        let clocks = (0..<3).map { _ in
            TimelineRenderClock(refreshCoordinator: coordinator)
        }
        var recorded: [(frame: Int, time: TimeInterval, offsetX: CGFloat)] = [
            (-1, -1, -1),
            (-1, -1, -1),
            (-1, -1, -1)
        ]
        for (idx, clock) in clocks.enumerated() {
            clock.updateSnapshot(snapshot)
            clock.setConsumer { _, input in
                recorded[idx] = (input.playheadFrame, input.playheadTime, input.contentOffsetX)
            }
        }

        // Simulate 3 sequential playTimePublisher deliveries with microsecond stagger.
        // At 30 fps, frame 30/31 half-frame boundary is 1.0 + 1/60 = 1.0166667 s.
        let baseAnchor = 100.0
        let stagger = [0.0, 0.0003, 0.0006]
        for (idx, clock) in clocks.enumerated() {
            let t = baseAnchor + stagger[idx]
            clock.setUptimeProviderForTesting { t }
            clock.updateViewport(
                contentOffsetX: 100,
                contentWidth: 10_000,
                viewportWidth: 1_000,
                fallbackTime: 1.0,
                fallbackFrame: 30,
                isPlaying: true
            )
        }

        // Sample right between 100.0000 + 1/60 (100.016667) and 100.0006 + 1/60 (100.017267).
        // Without anchor coalescing, clock 0 crosses to frame 31 while clock 2 stays on frame 30.
        let sharedTickUptime = baseAnchor + (1.0 / 60.0) + 0.0001
        for clock in clocks {
            clock.setUptimeProviderForTesting { sharedTickUptime }
        }
        coordinator.displayLinkTickForTesting(timestamp: sharedTickUptime)

        #expect(recorded[0].frame == 31)
        #expect(recorded[0].frame == recorded[1].frame)
        #expect(recorded[1].frame == recorded[2].frame)
        #expect(recorded[0].time == recorded[1].time)
        #expect(recorded[1].time == recorded[2].time)
        #expect(recorded[0].offsetX == recorded[1].offsetX)
        #expect(recorded[1].offsetX == recorded[2].offsetX)
    }

    @Test func pausedOrLaterSeekToSameFrameDoesNotReuseStaleAnchor() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "w3-stale-anchor")
        )
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 3_000,
            fps: 30,
            segments: [],
            clips: []
        )
        let clock = TimelineRenderClock(refreshCoordinator: coordinator)
        clock.updateSnapshot(snapshot)
        var lastTime: TimeInterval = -1
        clock.setConsumer { _, input in
            lastTime = input.playheadTime
        }

        // First play at t=200.0
        clock.setUptimeProviderForTesting { 200.0 }
        clock.updateViewport(
            contentOffsetX: 100,
            contentWidth: 10_000,
            viewportWidth: 1_000,
            fallbackTime: 1.0,
            fallbackFrame: 30,
            isPlaying: true
        )
        // Pause clears coalesced anchor
        clock.setUptimeProviderForTesting { 200.01 }
        clock.updateViewport(
            contentOffsetX: 100,
            contentWidth: 10_000,
            viewportWidth: 1_000,
            fallbackTime: 1.0,
            fallbackFrame: 30,
            isPlaying: false
        )
        // Resume at same frame 30 at t=200.02 — must NOT reuse 200.0!
        clock.setUptimeProviderForTesting { 200.02 }
        clock.updateViewport(
            contentOffsetX: 100,
            contentWidth: 10_000,
            viewportWidth: 1_000,
            fallbackTime: 1.0,
            fallbackFrame: 30,
            isPlaying: true
        )
        coordinator.displayLinkTickForTesting(timestamp: 200.02)
        #expect(abs(lastTime - 1.0) < 0.001)

        // Later seek (>50ms later) without pause also refreshes anchor.
        clock.setUptimeProviderForTesting { 201.0 }
        clock.updateViewport(
            contentOffsetX: 100,
            contentWidth: 10_000,
            viewportWidth: 1_000,
            fallbackTime: 1.0,
            fallbackFrame: 30,
            isPlaying: true
        )
        coordinator.displayLinkTickForTesting(timestamp: 201.0)
        #expect(abs(lastTime - 1.0) < 0.001)
    }
}
