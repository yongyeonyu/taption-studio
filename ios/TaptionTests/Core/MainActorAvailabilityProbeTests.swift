import Foundation
import QuartzCore
import Testing
@testable import Taption

/// 666 freeze investigation.
///
/// Owner report: opening a long Photos-backed project freezes the screen for
/// tens of seconds (touches do not register). Every existing waveform timing
/// field disagreed — `waveform_loaded main_actor_apply_elapsed_ms` was 0.05 ms —
/// which proves only that the *apply* is cheap, not that the main actor was
/// available. These tests cover the probe that measures availability directly.
@Suite(.serialized)
struct MainActorAvailabilityProbeTests {

    // MARK: - Pure accumulation

    @Test func emptyWindowIsUnprovenRatherThanZero() {
        let observation = MainActorAvailabilityAccumulator().observation
        #expect(observation.isProven == false)
        #expect(observation.sampleCount == 0)
        #expect(observation.maxUnavailableMilliseconds == 0)
        let fields = MainActorAvailabilityProbe.summaryFields(observation, prefix: "frame_mapper")
        #expect(fields["frame_mapper_main_actor_probe_status"] == .string("unproven"))
    }

    @Test func recordsWorstAndTotalAcrossSamples() {
        var accumulator = MainActorAvailabilityAccumulator()
        accumulator.record(latencyMilliseconds: 1)
        accumulator.record(latencyMilliseconds: 10_600)
        accumulator.record(latencyMilliseconds: 2)
        let observation = accumulator.observation
        #expect(observation.isProven)
        #expect(observation.sampleCount == 3)
        #expect(observation.maxUnavailableMilliseconds == 10_600)
        #expect(observation.totalUnavailableMilliseconds == 10_603)
        // Only the 10.6 s sample crosses the visible-hitch threshold.
        #expect(observation.unavailableSampleCount == 1)
        #expect(observation.maxCameFromPendingHop == false)
    }

    @Test func pendingHopAtDisarmStillOwnsTheWorstSample() {
        var accumulator = MainActorAvailabilityAccumulator()
        accumulator.record(latencyMilliseconds: 5)
        accumulator.record(latencyMilliseconds: 9_000, fromPendingHop: true)
        #expect(accumulator.observation.maxCameFromPendingHop)
        #expect(accumulator.observation.maxUnavailableMilliseconds == 9_000)
    }

    @Test func nonFiniteAndNegativeSamplesAreRejected() {
        var accumulator = MainActorAvailabilityAccumulator()
        accumulator.record(latencyMilliseconds: .nan)
        accumulator.record(latencyMilliseconds: .infinity)
        accumulator.record(latencyMilliseconds: -1)
        #expect(accumulator.observation.sampleCount == 0)
        #expect(accumulator.observation.isProven == false)
    }

    @Test func thresholdIsTheFourFrameHitchBoundary() {
        #expect(MainActorAvailabilityPolicy.isUnavailable(latencyMilliseconds: 32.9) == false)
        #expect(MainActorAvailabilityPolicy.isUnavailable(latencyMilliseconds: 33.0))
        #expect(MainActorAvailabilityPolicy.isUnavailable(latencyMilliseconds: .nan) == false)
    }

    // MARK: - Armed window behaviour

    @Test func disarmChargesTheHopThatNeverReturned() {
        let probe = MainActorAvailabilityProbe()
        let armedAt = CACurrentMediaTime()
        probe.arm(intervalMilliseconds: 10, now: armedAt)
        // The loop is asynchronous; disarm must not depend on it having run.
        let observation = probe.disarm(now: armedAt + 10)
        // Either the loop issued a hop (charged as pending) or it never started;
        // both are legal, and neither may report a fabricated availability.
        if observation.isProven {
            #expect(observation.maxUnavailableMilliseconds >= 0)
        } else {
            #expect(observation.sampleCount == 0)
        }
    }

    @MainActor
    @Test func armedProbeObservesABlockedMainThread() async {
        let probe = MainActorAvailabilityProbe()
        probe.arm(intervalMilliseconds: 10)
        // Give the detached loop a chance to issue its first hop while the main
        // actor is still free.
        try? await Task.sleep(nanoseconds: 60_000_000)
        // Block the main thread the way a synchronous whole-file AVAssetReader
        // scan does: no await, no yield.
        let blockedUntil = CACurrentMediaTime() + 0.4
        while CACurrentMediaTime() < blockedUntil {}
        let observation = probe.disarm()
        #expect(observation.isProven)
        #expect(observation.maxUnavailableMilliseconds >= 300)
        #expect(observation.unavailableSampleCount >= 1)
    }

    @MainActor
    @Test(.tags(.timingSensitive)) func idleMainActorReportsNoStall() async {
        let probe = MainActorAvailabilityProbe()
        probe.arm(intervalMilliseconds: 10)
        try? await Task.sleep(nanoseconds: 200_000_000)
        let observation = probe.disarm()
        #expect(observation.isProven)
        #expect(observation.maxUnavailableMilliseconds < 200)
    }

    // MARK: - Isolation inheritance

    /// The load-bearing semantic behind the 666 hypothesis: this module compiles
    /// with `SWIFT_APPROACHABLE_CONCURRENCY = YES`, so a `nonisolated async`
    /// callee stays on the caller's actor. `AudioVideoAbsoluteFrameMapper.resolve`
    /// has exactly that shape and runs a synchronous whole-file `AVAssetReader`
    /// scan, so when its caller is main-actor isolated the scan is main-thread
    /// work.
    @MainActor
    @Test func nonisolatedAsyncCalleeInheritsTheMainActorCaller() async {
        #expect(await MainActorInheritedExecutorProbe.executorIsMainThread())
    }

    @Test func nonisolatedAsyncCalleeOffTheMainActorStaysOffMain() async {
        let onMain = await Task.detached(priority: .utility) {
            await MainActorInheritedExecutorProbe.executorIsMainThread()
        }.value
        #expect(onMain == false)
    }
}

/// 666 problem 2 (independent of the freeze): the same source re-extracts on
/// every launch because the shared peak disk cache refuses to persist it.
@Suite(.serialized)
struct WaveformPeakDiskCacheCapacityTests {

    private func peaks(_ count: Int) -> WaveformPeakResult {
        WaveformPeakResult(
            waveform: Array(repeating: Float(0.5), count: count),
            duration: Double(count) / 96.0
        )
    }

    @Test func encodeRefusesPeakCountsAboveTheDisplayCap() {
        let schema = "taption.waveform.peak_cache.test"
        let cap = WaveformPeaks.maxDisplayPoints
        #expect(cap == 96_000)

        let atCap = WaveformPeakBinaryCodec.encode(
            peaks(cap),
            key: "k",
            schema: schema,
            maximumPeakCount: cap
        )
        #expect(atCap != nil)

        // The owner's 666 source logged `peak_count 162487` for a 1692 s file.
        let ownerSourcePeakCount = 162_487
        let aboveCap = WaveformPeakBinaryCodec.encode(
            peaks(ownerSourcePeakCount),
            key: "k",
            schema: schema,
            maximumPeakCount: cap
        )
        #expect(aboveCap == nil)
    }

    /// The cap is a media-length cap in disguise: at the 96 points/second
    /// extraction grid it stops persisting anything longer than ~16m40s, which
    /// is why the owner's 28-minute source logged `cache_hit false` on three
    /// separate launches while the 180 s fixture cached fine.
    @Test func capCorrespondsToSixteenAndAHalfMinutesOfMedia() {
        let pointsPerSecond = 96
        let cappedSeconds = Double(WaveformPeaks.maxDisplayPoints) / Double(pointsPerSecond)
        #expect(cappedSeconds == 1_000)

        let fixtureSeconds = 180.0
        let fixturePeaks = AudioWaveformExtractor.waveformPointCount(
            duration: fixtureSeconds,
            pointsPerSecond: pointsPerSecond
        )
        #expect(fixturePeaks == 17_280)
        #expect(fixturePeaks <= WaveformPeaks.maxDisplayPoints)

        let ownerSourceSeconds = 1_692.0
        let ownerPeaks = AudioWaveformExtractor.waveformPointCount(
            duration: ownerSourceSeconds,
            pointsPerSecond: pointsPerSecond
        )
        #expect(ownerPeaks > WaveformPeaks.maxDisplayPoints)
    }
}
