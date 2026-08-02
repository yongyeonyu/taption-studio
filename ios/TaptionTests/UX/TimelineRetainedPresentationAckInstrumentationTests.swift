import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Build 653 playback follow-up.
///
/// The playback lane reported both acknowledgements as `false` while the model
/// frame advanced 50778 -> 51042 and the retained subtitle surface applied 16
/// transforms. `retained_subtitle_transform_applied_count` alone cannot say
/// which link broke, because one counter was shared by three different
/// outcomes: the render clock never reached the surface, the clock reached it
/// with an unchanged sampled offset, or only SwiftUI settle work moved it.
///
/// These tests lock the separated counters that answer that question in one
/// device read.
@MainActor
struct TimelineRetainedPresentationAckInstrumentationTests {
    private func frameInput(
        playheadFrame: Int,
        contentOffsetX: CGFloat,
        isPlaying: Bool = true
    ) -> TimelineFrameInput {
        TimelineFrameInput(
            playheadTime: Double(playheadFrame) / 30.0,
            playheadFrame: playheadFrame,
            contentOffsetX: contentOffsetX,
            contentWidth: 10_000,
            viewportWidth: 1_000,
            isPlaying: isPlaying
        )
    }

    @Test func liveTickAndSettleTransformsAreCountedSeparately() {
        let driver = TimelineContentTranslationDriver(contentOffsetX: 0)
        let before = driver.retainedContentPresentationSnapshot
        #expect(before.liveTickCallCount == 0)
        #expect(before.liveTransformCount == 0)
        #expect(before.settleTransformCount == 0)

        driver.apply(frameInput(playheadFrame: 10, contentOffsetX: -100))
        driver.apply(frameInput(playheadFrame: 11, contentOffsetX: -101))
        driver.settle(at: -200)

        let after = driver.retainedContentPresentationSnapshot
        #expect(after.liveTickCallCount == 2)
        #expect(after.liveTransformCount == 2)
        #expect(after.settleTransformCount == 1)
        #expect(after.sampleCount == 3)
    }

    @Test func retainedTransformStampsTheExactInputTransactionItConsumed() {
        let driver = TimelineContentTranslationDriver(contentOffsetX: 0)
        let transaction = TimelineInputFramePresentationTransaction.shared

        let appliedGeneration = transaction.perform { () -> UInt64 in
            let generation = transaction.activeGeneration ?? 0
            driver.apply(
                frameInput(playheadFrame: 10, contentOffsetX: -100)
            )
            #expect(
                driver.retainedContentPresentationSnapshot
                    .appliedInputPresentationGeneration == generation
            )
            return generation
        }
        #expect(appliedGeneration > 0)

        let unchangedInputGeneration = transaction.perform { () -> UInt64 in
            let generation = transaction.activeGeneration ?? 0
            driver.apply(
                frameInput(playheadFrame: 11, contentOffsetX: -100)
            )
            return generation
        }
        #expect(unchangedInputGeneration > appliedGeneration)
        // The second input reached the driver but did not mutate the retained
        // transform, so it must not steal the preceding applied generation.
        #expect(
            driver.retainedContentPresentationSnapshot
                .appliedInputPresentationGeneration == appliedGeneration
        )
    }

    /// The build 653 shape that must be diagnosable: the clock keeps ticking
    /// but hands the surface the same content offset every time. The applied
    /// transform count stays flat while the tick count rises, and the skipped
    /// count names the reason.
    @Test func unchangedOffsetTicksAreCountedWithoutApplyingATransform() {
        let driver = TimelineContentTranslationDriver(contentOffsetX: -500)
        for frame in 0..<120 {
            driver.apply(
                frameInput(playheadFrame: frame, contentOffsetX: -500)
            )
        }

        let snapshot = driver.retainedContentPresentationSnapshot
        #expect(snapshot.liveTickCallCount == 120)
        #expect(snapshot.liveTransformCount == 0)
        #expect(snapshot.settleTransformCount == 0)
        #expect(snapshot.unchangedOffsetSkipCount == 120)
        #expect(snapshot.sampleCount == 0)
        // The advancing project frame is still recorded, which is exactly the
        // 653 combination: model frame advances, visible translation does not.
        #expect(snapshot.appliedFrame == 119)
    }

    /// A playback-rate sweep on a fixed-center timeline must apply one
    /// transform per changed offset, so a healthy lane's live transform count
    /// tracks the display cadence rather than the model publish cadence.
    @Test func fixedCenterPlaybackSweepAppliesOneTransformPerTick() {
        let driver = TimelineContentTranslationDriver(contentOffsetX: 0)
        let tickCount = 240
        for tick in 1...tickCount {
            driver.apply(
                frameInput(
                    playheadFrame: tick / 2,
                    contentOffsetX: -0.5 * CGFloat(tick)
                )
            )
        }

        let snapshot = driver.retainedContentPresentationSnapshot
        #expect(snapshot.liveTickCallCount == UInt64(tickCount))
        #expect(snapshot.liveTransformCount == UInt64(tickCount))
        #expect(snapshot.unchangedOffsetSkipCount == 0)
        #expect(snapshot.reverseDirectionCount == 0)
    }

    /// The only true "the visible surface acknowledged this presentation
    /// packet" signal the app can produce is the Metal drawable's presented
    /// handler, and until now it recorded latency without the packet identity.
    /// Stamping the generation is what turns it into an acknowledgement of a
    /// specific published frame.
    @Test func metalPresentationAcknowledgementCarriesPacketGeneration() {
        let telemetry = TimelineWaveformGPUSceneRenderTelemetry()
        _ = telemetry.recordSubmission(generation: 5)
        telemetry.recordPresented(latencyMilliseconds: 2.0, generation: 5)
        var snapshot = telemetry.snapshot()
        #expect(snapshot.lastSubmittedGeneration == 5)
        #expect(snapshot.lastPresentedGeneration == 5)
        #expect(snapshot.maximumPresentedGenerationLag == 0)
        #expect(snapshot.drawablePresentAcknowledgedCount == 1)

        // The screen falls two packets behind the model: the lag is visible
        // instead of being averaged away by a latency number.
        _ = telemetry.recordSubmission(generation: 9)
        telemetry.recordPresented(latencyMilliseconds: 9.5, generation: 7)
        snapshot = telemetry.snapshot()
        #expect(snapshot.lastSubmittedGeneration == 9)
        #expect(snapshot.lastPresentedGeneration == 7)
        #expect(snapshot.maximumPresentedGenerationLag == 2)
    }

    /// The lane ledger must not go silent when a device configuration leaves
    /// only one recording retained lane; a single-lane record is emitted and
    /// explicitly marked as "not compared" so it can never read as a pass.
    @Test func singleRecordingLaneStillReportsWithoutClaimingAComparison() {
        let ledger = TimelineRetainedLaneFrameSyncLedger()
        ledger.registerMountedLane(role: "subtitle_frame_track")
        ledger.record(
            role: "subtitle_frame_track",
            projectFrame: 50_778,
            contentOffsetX: -45_953,
            isPlaying: true,
            clockInstanceID: 7
        )
        ledger.evaluateForTesting()
        #expect(ledger.laneSamplesForTesting.count == 1)
        #expect(ledger.lastEmittedComparisonPerformedForTesting == false)

        // A second lane restores the real comparison. It is deliberately
        // frozen at another frame so the emission takes the mismatch arm and
        // is not swallowed by the passing-sample throttle the single-lane
        // record just armed.
        ledger.registerMountedLane(role: "waveform_panel")
        ledger.record(
            role: "waveform_panel",
            projectFrame: 40_000,
            contentOffsetX: -30_000,
            isPlaying: true,
            clockInstanceID: 9
        )
        ledger.evaluateForTesting()
        #expect(ledger.laneSamplesForTesting.count == 2)
        #expect(ledger.lastEmittedComparisonPerformedForTesting == true)
    }
}
