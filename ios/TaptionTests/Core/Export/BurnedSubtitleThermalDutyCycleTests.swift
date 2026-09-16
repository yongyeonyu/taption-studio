import Foundation
import Testing
import TaptionVideoOutputKit
@testable import Taption

/// Pins the burned-export thermal throttle to a wall-clock duty cycle.
///
/// A 1250 s / 74,944-frame 4K60 export once spent 3,747 s — 57% of its
/// 6,585 s wall time — asleep, because the loop paid the policy's 50 ms
/// inter-frame delay on every frame while the device sat at `.serious` from
/// the first sample to the last. The delay never bought a recovery to
/// `.nominal`; it only stretched the hot period. These tests keep the fix —
/// at most one delay per `delay * 2` of wall time — from being refactored
/// back into a per-frame penalty.
@Suite struct BurnedSubtitleThermalDutyCycleTests {
    @Test func slowDecisionReevaluatesAfterTwiceItsDelay() {
        #expect(
            SubtitleVideoExportRenderer.thermalReevaluationInterval(
                for: .slow(interFrameDelaySec: 0.05)
            ) == 0.10
        )
        #expect(
            SubtitleVideoExportRenderer.thermalReevaluationInterval(
                for: .slow(interFrameDelaySec: 0.02)
            ) == 0.04
        )
    }

    @Test func proceedAndPauseReevaluateOnThePollingInterval() {
        #expect(
            SubtitleVideoExportRenderer.thermalReevaluationInterval(for: .proceed) == 0.25
        )
        #expect(
            SubtitleVideoExportRenderer.thermalReevaluationInterval(for: .pause) == 0.25
        )
    }

    /// Replays the burned loop's gating over simulated wall time and asserts the
    /// sleep never grows past half of it.
    @Test func gatedThrottleSleepStaysWithinHalfOfWallClock() {
        let (slept, wall) = simulateThrottledLoop(delay: 0.05, frameCost: 0.0087)
        #expect(slept / wall <= 0.5)
        #expect(slept / wall >= 0.4)
    }

    /// The regression this suite exists for: paying the delay on every frame
    /// pushes the sleep past 80% of wall time, which is what turned an 11-minute
    /// export into 110 minutes.
    @Test func perFrameThrottleSleepWouldExceedEightyPercentOfWallClock() {
        let frameCost = 0.0087
        let delay = 0.05
        let frames = 1_000
        let slept = Double(frames) * delay
        let wall = Double(frames) * (frameCost + delay)
        #expect(slept / wall > 0.8)
    }

    /// Mirrors `renderViaAVAssetWriter`: one frame of work, then evaluate only
    /// when the window has elapsed, then spend any pending delay once.
    private func simulateThrottledLoop(
        delay: TimeInterval,
        frameCost: TimeInterval,
        simulatedSeconds: TimeInterval = 10
    ) -> (slept: TimeInterval, wall: TimeInterval) {
        var now = 0.0
        var nextEvaluation = 0.0
        var pending = 0.0
        var slept = 0.0
        while now < simulatedSeconds {
            now += frameCost
            if now >= nextEvaluation {
                let decision = ExportThermalThrottleDecision.slow(interFrameDelaySec: delay)
                pending = delay
                nextEvaluation = now
                    + SubtitleVideoExportRenderer.thermalReevaluationInterval(for: decision)
            }
            if pending > 0 {
                now += pending
                slept += pending
                pending = 0
            }
        }
        return (slept, now)
    }
}
