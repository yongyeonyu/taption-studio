import Testing
@testable import Taption

struct TimelineScrubSeekCoalescerTests {
    @Test func previewSeeksAreCoalescedButFinishedSeekAlwaysRuns() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 0.1)

        let firstPreview = coalescer.shouldSeek(frame: 10, finished: false, now: 1.0)
        let skippedPreview = coalescer.shouldSeek(frame: 11, finished: false, now: 1.05)
        let delayedPreview = coalescer.shouldSeek(frame: 12, finished: false, now: 1.11)
        let finishedSeek = coalescer.shouldSeek(frame: 13, finished: true, now: 1.12)

        #expect(firstPreview)
        #expect(!skippedPreview)
        #expect(delayedPreview)
        #expect(finishedSeek)
        #expect(coalescer.lastPreviewSeekFrame == nil)
    }

    @Test func expandedLongVideosUseSlowerPreviewSeekCadence() {
        let fitFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 90 * 60,
            isTimelineExpanded: false,
            displayFPS: 120
        )
        let expandedFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 90 * 60,
            isTimelineExpanded: true,
            displayFPS: 120
        )
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: 90 * 60,
            isTimelineExpanded: true,
            displayFPS: 120
        )

        #expect(fitFPS == 120)
        #expect(expandedFPS == TimelineScrubSeekPerformancePolicy.expandedHugeVideoPreviewFPS)
        #expect(abs(interval - (1.0 / TimelineScrubSeekPerformancePolicy.expandedHugeVideoPreviewFPS)) < 0.000001)
    }

    @Test func globalCanvasOverviewUsesDisplayCadenceWithoutFrameSkip() {
        let overviewFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let longOverviewFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 20 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let frameDelta = TimelineScrubSeekPerformancePolicy.minimumPreviewFrameDelta(
            fps: 30,
            isGlobalCanvasOverview: true
        )

        #expect(overviewFPS == 120)
        #expect(longOverviewFPS == 120)
        #expect(abs(interval - (1.0 / 120.0)) < 0.000001)
        // Owner-reported fullscreen scrub regression: the overview interval
        // cap must follow the display cadence, and the frame delta must
        // never skip visually meaningful moves — completion-based in-flight
        // coalescing (VideoPlaybackUXController.scrubSeek) is the real
        // decode-pressure governor.
        #expect(TimelineScrubSeekPerformancePolicy.globalCanvasOverviewPreviewFPS >= TimelineScrubSeekPerformancePolicy.defaultPreviewFPS)
        #expect(frameDelta == 1)
    }

    /// Contract 15 regression guard. The global overview is a synchronized
    /// surface, so its preview cadence must never fall below the maximum
    /// display rate — a lower constant would defer the mini-map's box and
    /// playhead behind the other surfaces even while their geometry is exact.
    @Test func globalCanvasOverviewCadenceNeverDropsBelowMaximumDisplayRate() {
        #expect(
            TimelineScrubSeekPerformancePolicy.globalCanvasOverviewPreviewFPS
                == Double(PlaybackRefreshClock.maximumDisplayFPS)
        )
        #expect(
            TimelineScrubSeekPerformancePolicy
                .globalCanvasOverviewLongVideoPreviewFPS
                == Double(PlaybackRefreshClock.maximumDisplayFPS)
        )
        // Media length must not throttle the overview: the long-video constant
        // is the one that historically regressed to 30 Hz.
        #expect(
            TimelineScrubSeekPerformancePolicy
                .globalCanvasOverviewLongVideoPreviewFPS
                >= TimelineScrubSeekPerformancePolicy
                .globalCanvasOverviewPreviewFPS
        )
        for displayFPS in [60, 120, 240] {
            for duration in [30.0, 15 * 60.0, 90 * 60.0] {
                #expect(
                    TimelineScrubSeekPerformancePolicy.previewFPS(
                        videoDuration: duration,
                        isTimelineExpanded: true,
                        isGlobalCanvasOverview: true,
                        displayFPS: displayFPS
                    ) == Double(displayFPS)
                )
            }
        }
    }

    @Test func shortExpandedVideosKeepDefaultPreviewCadence() {
        let fps = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            displayFPS: 60
        )

        #expect(fps == 60)
    }

    @Test func perCallIntervalCanThrottleWithoutRecreatingCoalescer() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 1.0 / 30.0)

        let firstPreview = coalescer.shouldSeek(frame: 10, finished: false, now: 1.0)
        let skippedPreview = coalescer.shouldSeek(
            frame: 11,
            finished: false,
            now: 1.05,
            minimumPreviewInterval: 0.1
        )
        let delayedPreview = coalescer.shouldSeek(
            frame: 12,
            finished: false,
            now: 1.11,
            minimumPreviewInterval: 0.1
        )

        #expect(firstPreview)
        #expect(!skippedPreview)
        #expect(delayedPreview)
    }

    @Test func perCallFrameDeltaCanThrottleOverviewSeekWithoutBlockingFinishedSeek() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 0)

        let firstPreview = coalescer.shouldSeek(frame: 100, finished: false, now: 1.0)
        let skippedSmallMove = coalescer.shouldSeek(
            frame: 104,
            finished: false,
            now: 1.2,
            minimumPreviewFrameDelta: 6
        )
        let acceptedLargeMove = coalescer.shouldSeek(
            frame: 106,
            finished: false,
            now: 1.3,
            minimumPreviewFrameDelta: 6
        )
        let finishedSeek = coalescer.shouldSeek(
            frame: 107,
            finished: true,
            now: 1.4,
            minimumPreviewFrameDelta: 6
        )

        #expect(firstPreview)
        #expect(!skippedSmallMove)
        #expect(acceptedLargeMove)
        #expect(finishedSeek)
        #expect(coalescer.lastPreviewSeekFrame == nil)
    }

    @Test func scrubTelemetryCondensesIntermediateSeeksIntoOneBoundedSummary() throws {
        var telemetry = TimelineScrubTelemetryAccumulator()
        telemetry.recordIntermediateTick(targetFrame: 30)
        telemetry.recordIntermediateSeek()
        telemetry.recordIntermediateTick(targetFrame: 28)
        telemetry.recordIntermediateTick(targetFrame: 35)
        telemetry.recordIntermediateSeek()

        let capturedSummary = telemetry.finish(finalTargetFrame: 36)
        let summary = try #require(capturedSummary)

        #expect(summary.intermediateTickCount == 3)
        #expect(summary.intermediateSeekCount == 2)
        #expect(summary.intermediateCoalescedCount == 1)
        #expect(summary.firstTargetFrame == 30)
        #expect(summary.lastTargetFrame == 35)
        #expect(summary.minimumTargetFrame == 28)
        #expect(summary.maximumTargetFrame == 35)
        #expect(summary.finalTargetFrame == 36)
        #expect(summary.replacedDiagnosticRecordCount == 4)
        #expect(telemetry.intermediateTickCount == 0)
        #expect(telemetry.intermediateSeekCount == 0)
        #expect(telemetry.finish(finalTargetFrame: 40) == nil)
    }

    /// Build 653's 0% lane reported one 5292.835 ms number for a release whose
    /// AVPlayer completion measured 7.39 ms. Reproduce that shape and prove the
    /// stages separate: the decoder gate must see the decode, not the wait for
    /// a main-actor turn.
    @Test func terminalSettleSeparatesDecoderSettleFromMainActorDelivery() {
        let record = TimelineTerminalScrubSeekSettleRecord(
            route: .awaitedActiveSeek,
            completed: true,
            requestUptime: 100.000,
            decoderIssueUptime: 99.998,
            decoderCompletionUptime: 100.005_39,
            deliveryUptime: 100.005_40
        )

        #expect(record.hasObservation)
        #expect(record.issuedDecoderSeek)
        #expect(record.observedDecoderCompletion)
        // The decode itself started before finger-up because the release
        // adopted the identical in-flight request.
        #expect(abs(record.decoderDurationMilliseconds - 7.39) < 0.001)
        #expect(abs(record.decoderSettleMilliseconds - 5.39) < 0.001)
        #expect(record.decoderSettleMilliseconds <= 100)
        #expect(abs(record.completionDeliveryMilliseconds - 0.01) < 0.001)
        #expect(abs(record.handlerLatencyMilliseconds - 5.40) < 0.001)
        // Everything past delivery is main-thread occupancy, not seek work.
        #expect(
            abs(
                record.mainActorPublishMilliseconds(observedUptime: 105.292_835)
                    - 5_287.435
            ) < 0.01
        )
    }

    /// A release that reused an already decoded frame owes the decoder nothing
    /// and is answered on the calling thread, so it must not be compared with
    /// an asynchronous route as if both measured the same thing.
    @Test func reusedTerminalSettleCostsNoDecoderTimeAndDeliversInline() {
        let record = TimelineTerminalScrubSeekSettleRecord(
            route: .reusedCompletedSeek,
            completed: true,
            requestUptime: 50.0,
            decoderIssueUptime: 0,
            decoderCompletionUptime: 50.0,
            deliveryUptime: 50.002_6
        )

        #expect(record.route.deliversInline)
        #expect(!record.issuedDecoderSeek)
        #expect(record.decoderDurationMilliseconds == 0)
        #expect(record.decoderSettleMilliseconds == 0)
        #expect(abs(record.handlerLatencyMilliseconds - 2.6) < 0.001)
        #expect(TimelineTerminalScrubSeekRoute.awaitedActiveSeek.deliversInline == false)
        #expect(TimelineTerminalScrubSeekRoute.playerUnavailable.deliversInline)
    }

    /// Fail-closed: an unfilled or interrupted record must never read as a fast
    /// release. `hasObservation` is the only permission to replace the caller's
    /// own wall measurement.
    @Test func unfilledOrInterruptedTerminalSettleRefusesToLookFast() {
        let empty = TimelineTerminalScrubSeekSettleRecord()

        #expect(empty.route == .none)
        #expect(!empty.hasRequest)
        #expect(!empty.isDelivered)
        #expect(!empty.hasObservation)
        #expect(empty.decoderSettleMilliseconds == 0)
        #expect(empty.handlerLatencyMilliseconds == 0)
        #expect(empty.mainActorPublishMilliseconds(observedUptime: 12.0) == 0)

        // Finger-down interrupted the release before its decoder settled.
        let interrupted = TimelineTerminalScrubSeekSettleRecord(
            route: .awaitedActiveSeek,
            completed: false,
            requestUptime: 10.0,
            decoderIssueUptime: 0,
            decoderCompletionUptime: 0,
            deliveryUptime: 10.5
        )

        #expect(interrupted.hasObservation)
        #expect(!interrupted.observedDecoderCompletion)
        #expect(!interrupted.completed)
        #expect(interrupted.decoderSettleMilliseconds == 0)
        #expect(abs(interrupted.handlerLatencyMilliseconds - 500) < 0.001)

        // A record still open at read time cannot be scored either.
        let pending = TimelineTerminalScrubSeekSettleRecord(
            route: .issuedNewSeek,
            completed: false,
            requestUptime: 10.0,
            decoderIssueUptime: 10.001,
            decoderCompletionUptime: 0,
            deliveryUptime: 0
        )

        #expect(pending.hasRequest)
        #expect(!pending.isDelivered)
        #expect(!pending.hasObservation)
        #expect(pending.completionDeliveryMilliseconds == 0)
    }

    @Test func terminalRouteClassificationMatchesTheFinishDecision() {
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: true,
                reusesCompletedSeek: false,
                issuesNewSeek: true
            ) == .preemptedActiveSeek
        )
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: true,
                issuesNewSeek: false
            ) == .reusedCompletedSeek
        )
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: false,
                issuesNewSeek: false
            ) == .awaitedActiveSeek
        )
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: false,
                issuesNewSeek: true
            ) == .issuedNewSeek
        )
    }

    /// The predicted reuse must be reported as its own route so the A/B can
    /// separate a lucky reuse from a primed one, while every legacy route keeps
    /// its exact wire value.
    @Test func primedReuseIsItsOwnRouteWithoutRenamingTheLegacyOnes() {
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: true,
                issuesNewSeek: false,
                reusesPrimedSeek: true
            ) == .primedReuse
        )
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: true,
                issuesNewSeek: false,
                reusesPrimedSeek: false
            ) == .reusedCompletedSeek
        )
        // A prediction cannot relabel a route that still paid for a decode.
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: true,
                reusesCompletedSeek: false,
                issuesNewSeek: true,
                reusesPrimedSeek: true
            ) == .preemptedActiveSeek
        )
        #expect(
            TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: false,
                reusesCompletedSeek: false,
                issuesNewSeek: false,
                reusesPrimedSeek: true
            ) == .awaitedActiveSeek
        )
        #expect(TimelineTerminalScrubSeekRoute.primedReuse.rawValue == "primed_reuse")
        #expect(TimelineTerminalScrubSeekRoute.primedReuse.deliversInline)
        #expect(TimelineTerminalScrubSeekRoute.primedReuse.reusesCompletedDecode)
        #expect(TimelineTerminalScrubSeekRoute.reusedCompletedSeek.reusesCompletedDecode)
        #expect(!TimelineTerminalScrubSeekRoute.awaitedActiveSeek.reusesCompletedDecode)
        #expect(!TimelineTerminalScrubSeekRoute.issuedNewSeek.reusesCompletedDecode)
        #expect(TimelineTerminalScrubSeekRoute.reusedCompletedSeek.rawValue == "reused_completed_seek")
        #expect(TimelineTerminalScrubSeekRoute.preemptedActiveSeek.rawValue == "preempted_active_seek")
        #expect(TimelineTerminalScrubSeekRoute.awaitedActiveSeek.rawValue == "awaited_active_seek")
        #expect(TimelineTerminalScrubSeekRoute.issuedNewSeek.rawValue == "issued_new_seek")

        // A primed reuse owes the decoder nothing, exactly like a lucky reuse.
        let record = TimelineTerminalScrubSeekSettleRecord(
            route: .primedReuse,
            completed: true,
            requestUptime: 80.0,
            decoderIssueUptime: 0,
            decoderCompletionUptime: 80.0,
            deliveryUptime: 80.000_9
        )

        #expect(record.hasObservation)
        #expect(record.observedDecoderCompletion)
        #expect(record.decoderSettleMilliseconds == 0)
    }

    /// Default OFF. The kill switch is the only way into the predicted path,
    /// and a disabled primer keeps no gesture state at all.
    @Test func releaseSeekPrimingIsOptInAndInertWhileDisabled() {
        #expect(TimelineReleaseSeekPrimingPolicy.defaultIsEnabled == false)
        #expect(TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "1"))
        #expect(TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "TRUE"))
        #expect(TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "on"))
        #expect(!TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "0"))
        #expect(!TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "off"))
        #expect(!TimelineReleaseSeekPrimingPolicy.isEnabled(rawValue: "maybe"))

        var primer = TimelineReleaseSeekPrimer(isEnabled: false)
        var primed = false
        for (index, frame) in [0, 100, 200, 300, 302, 303, 304].enumerated() {
            primed = primer.recordInput(
                frame: frame,
                now: 0.01 * Double(index)
            ) || primed
        }

        #expect(!primed)
        #expect(primer.sampleCount == 0)
        #expect(primer.peakVelocity == 0)
        #expect(primer.primeCount == 0)
    }

    /// The release frame is predicted from the gesture's own deceleration, so
    /// the exact decode can start before finger-up instead of after it.
    @Test func decelerationPredictsTheReleaseFrameOncePerReprimeWindow() {
        var primer = TimelineReleaseSeekPrimer(isEnabled: true)

        let fast = [
            primer.recordInput(frame: 0, now: 0.00),
            primer.recordInput(frame: 100, now: 0.01),
            primer.recordInput(frame: 200, now: 0.02),
            primer.recordInput(frame: 300, now: 0.03),
            // Still fast enough relative to this gesture's peak.
            primer.recordInput(frame: 302, now: 0.04)
        ]
        // Decelerated past the ratio: this frame is the release prediction.
        let decelerated = primer.recordInput(frame: 303, now: 0.05)
        let primeCountAfterPrediction = primer.primeCount
        // Bounded churn: a new frame inside the reprime window is not primed.
        let insideReprimeWindow = primer.recordInput(frame: 304, now: 0.06)
        let primeCountInsideWindow = primer.primeCount
        // Past the window, the newest stopped frame is primed again.
        let afterReprimeWindow = primer.recordInput(frame: 305, now: 0.15)
        let primeCountAfterWindow = primer.primeCount
        // The same frame is never primed twice.
        let repeatedFrame = primer.recordInput(frame: 305, now: 0.30)

        #expect(fast == [false, false, false, false, false])
        #expect(decelerated)
        #expect(primeCountAfterPrediction == 1)
        #expect(!insideReprimeWindow)
        #expect(primeCountInsideWindow == 1)
        #expect(afterReprimeWindow)
        #expect(primeCountAfterWindow == 2)
        #expect(!repeatedFrame)
        #expect(primer.primeCount == 2)
    }

    /// High zoom keeps delivering input while the project frame stands still;
    /// that is a stop even before the smoothed velocity collapses.
    @Test func dwellOnOneFrameCountsAsAStop() {
        var primer = TimelineReleaseSeekPrimer(isEnabled: true)

        let moving = [
            primer.recordInput(frame: 0, now: 0.00),
            primer.recordInput(frame: 10, now: 0.01),
            primer.recordInput(frame: 20, now: 0.02)
        ]
        let dwelled = primer.recordInput(frame: 20, now: 0.06)

        #expect(moving == [false, false, false])
        // One idle sample halves the smoothed velocity, which is still above
        // the deceleration ratio, so only the dwell rule can fire here.
        #expect(
            !TimelineReleaseSeekPrimingPolicy.isDecelerating(
                smoothedVelocity: 375,
                peakVelocity: 750
            )
        )
        #expect(dwelled)
        #expect(primer.primeCount == 1)
    }

    /// A drag that never slows down must never pay for a prediction, and a
    /// stalled input gap must not be read as a stop.
    @Test func steadyDragAndStalledInputNeverPrime() {
        var steady = TimelineReleaseSeekPrimer(isEnabled: true)
        var steadyDecisions: [Bool] = []
        for index in 0...8 {
            steadyDecisions.append(
                steady.recordInput(
                    frame: index * 10,
                    now: 0.01 * Double(index)
                )
            )
        }

        #expect(steadyDecisions.allSatisfy { $0 == false })
        #expect(steady.primeCount == 0)

        var stalled = TimelineReleaseSeekPrimer(isEnabled: true)
        let beforeStall = [
            stalled.recordInput(frame: 0, now: 0.00),
            stalled.recordInput(frame: 100, now: 0.01),
            stalled.recordInput(frame: 200, now: 0.02)
        ]
        let peakBeforeStall = stalled.peakVelocity
        // A long gap carries no velocity information.
        let afterStall = stalled.recordInput(frame: 201, now: 0.90)

        #expect(beforeStall == [false, false, false])
        #expect(!afterStall)
        #expect(stalled.peakVelocity == peakBeforeStall)
        #expect(stalled.smoothedVelocity == peakBeforeStall)
        #expect(stalled.primeCount == 0)
    }

    /// Every gesture starts from zero: a previous drag's peak must not
    /// authorize a prime in the next one.
    @Test func resetClearsThePreviousGesturePrediction() {
        var primer = TimelineReleaseSeekPrimer(isEnabled: true)
        let firstGesture = [
            primer.recordInput(frame: 0, now: 0.00),
            primer.recordInput(frame: 100, now: 0.01),
            primer.recordInput(frame: 200, now: 0.02),
            primer.recordInput(frame: 300, now: 0.03),
            primer.recordInput(frame: 302, now: 0.04),
            primer.recordInput(frame: 303, now: 0.05)
        ]

        #expect(firstGesture == [false, false, false, false, false, true])
        #expect(primer.primeCount == 1)

        primer.reset()

        #expect(primer.sampleCount == 0)
        #expect(primer.peakVelocity == 0)
        #expect(primer.smoothedVelocity == 0)
        #expect(primer.primeCount == 0)

        // The first sample of the next gesture can never be a prediction.
        let secondGesture = [
            primer.recordInput(frame: 301, now: 0.06),
            primer.recordInput(frame: 302, now: 0.07)
        ]

        #expect(secondGesture == [false, false])
        #expect(primer.primeCount == 0)
    }
}
