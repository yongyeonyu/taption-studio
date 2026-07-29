import Testing
import CoreMedia
@testable import Taption

struct PlaybackSeekPolicyTests {
    @Test func exactSeekUsesZeroToleranceForFrameStepsAndRelease() {
        let tolerance = PlaybackSeekPolicy.tolerance(exact: true, fps: 30, displayFPS: 120)

        #expect(tolerance.seconds == 0)
    }

    @Test func previewSeekToleranceTracksOneVideoFrameAtDisplayCadence() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 30, displayFPS: 120)

        #expect(abs(tolerance - (1.0 / 30.0)) < 0.000001)
    }

    @Test func highFPSPreviewSeekCanUseDisplayRefreshCadence() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 120, displayFPS: 120)

        #expect(abs(tolerance - (1.0 / 120.0)) < 0.000001)
    }

    @Test func previewSeekToleranceStaysBelowLegacyLooseSeekWindow() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 10, displayFPS: 30)

        #expect(tolerance == PlaybackSeekPolicy.maximumPreviewToleranceSeconds)
    }

    @Test func timelineScrubPreviewAndReleaseBothRequireExactFrameSeek() {
        #expect(PlaybackSeekPolicy.timelineScrubRequiresExactSeek(finished: true))
        #expect(PlaybackSeekPolicy.timelineScrubRequiresExactSeek(finished: false))
    }

    @Test func terminalScrubPreemptsDifferentInFlightFrame() {
        let active = CMTime(value: 120, timescale: 60)
        let terminal = CMTime(value: 121, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubShouldPreemptActiveSeek(
            isSeekInFlight: true,
            activeTime: active,
            activeTolerance: .zero,
            terminalTime: terminal,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubReusesMatchingExactInFlightFrame() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(!PlaybackSeekPolicy.terminalScrubShouldPreemptActiveSeek(
            isSeekInFlight: true,
            activeTime: target,
            activeTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubPreemptsMatchingFrameWithDifferentTolerance() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubShouldPreemptActiveSeek(
            isSeekInFlight: true,
            activeTime: target,
            activeTolerance: CMTime(value: 1, timescale: 60),
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubDoesNotCancelWhenNoSeekIsInFlight() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(!PlaybackSeekPolicy.terminalScrubShouldPreemptActiveSeek(
            isSeekInFlight: false,
            activeTime: nil,
            activeTolerance: nil,
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubReusesMatchingCompletedExactFrame() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: false,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubDoesNotReuseCompletedFrameWhileNewerSeekIsInFlight() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(!PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: true,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    @Test func terminalScrubDoesNotReuseDifferentCompletedFrameOrTolerance() {
        let completed = CMTime(value: 120, timescale: 60)
        let terminal = CMTime(value: 121, timescale: 60)

        #expect(!PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: false,
            completedTime: completed,
            completedTolerance: .zero,
            terminalTime: terminal,
            terminalTolerance: .zero
        ))
        #expect(!PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: false,
            completedTime: terminal,
            completedTolerance: CMTime(value: 1, timescale: 60),
            terminalTime: terminal,
            terminalTolerance: .zero
        ))
    }

    /// A prime must never repeat work the decoder already owns, and must take
    /// the same preempt decision the release would take later.
    @Test func releaseSeekPrimingAdoptsOrPreemptsTheDecoderItFinds() {
        let primed = CMTime(value: 240, timescale: 60)
        let obsolete = CMTime(value: 120, timescale: 60)

        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: true,
                activeTime: primed,
                activeTolerance: .zero,
                completedTime: nil,
                completedTolerance: nil,
                primedTime: primed,
                primedTolerance: .zero
            ) == .adoptActiveSeek
        )
        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: true,
                activeTime: obsolete,
                activeTolerance: .zero,
                completedTime: nil,
                completedTolerance: nil,
                primedTime: primed,
                primedTolerance: .zero
            ) == .preemptActiveSeek
        )
        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: false,
                activeTime: nil,
                activeTolerance: nil,
                completedTime: primed,
                completedTolerance: .zero,
                primedTime: primed,
                primedTolerance: .zero
            ) == .alreadyDecoded
        )
        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: false,
                activeTime: nil,
                activeTolerance: nil,
                completedTime: obsolete,
                completedTolerance: .zero,
                primedTime: primed,
                primedTolerance: .zero
            ) == .issueNewSeek
        )
        #expect(
            !PlaybackSeekPolicy.TimelineScrubPrimingAction
                .adoptActiveSeek.issuesDecoderSeek
        )
        #expect(
            !PlaybackSeekPolicy.TimelineScrubPrimingAction
                .alreadyDecoded.issuesDecoderSeek
        )
        #expect(
            PlaybackSeekPolicy.TimelineScrubPrimingAction
                .preemptActiveSeek.issuesDecoderSeek
        )
        #expect(
            PlaybackSeekPolicy.TimelineScrubPrimingAction
                .issueNewSeek.issuesDecoderSeek
        )
    }

    /// A tolerance difference is a different decode, so it must not be adopted
    /// as the primed frame.
    @Test func releaseSeekPrimingRefusesToAdoptADifferentTolerance() {
        let target = CMTime(value: 240, timescale: 60)

        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: true,
                activeTime: target,
                activeTolerance: CMTime(value: 1, timescale: 60),
                completedTime: nil,
                completedTolerance: nil,
                primedTime: target,
                primedTolerance: .zero
            ) == .preemptActiveSeek
        )
        #expect(
            PlaybackSeekPolicy.primingAction(
                isSeekInFlight: false,
                activeTime: nil,
                activeTolerance: nil,
                completedTime: target,
                completedTolerance: CMTime(value: 1, timescale: 60),
                primedTime: target,
                primedTolerance: .zero
            ) == .issueNewSeek
        )
    }

    /// Fail-closed accounting: only a release that skipped a fresh decode may
    /// be credited to the prediction.
    @Test func primedSeekCountsAsHitOnlyWhenTheReleaseSkippedAFreshDecode() {
        #expect(
            PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
                primedMatchesTerminal: true,
                reusesCompletedSeek: true,
                preemptsActiveSeek: false,
                issuesNewSeek: false
            )
        )
        // Adopted the still-running primed decode.
        #expect(
            PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
                primedMatchesTerminal: true,
                reusesCompletedSeek: false,
                preemptsActiveSeek: false,
                issuesNewSeek: false
            )
        )
        // Same frame, but the release still paid for a full decode.
        #expect(
            !PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
                primedMatchesTerminal: true,
                reusesCompletedSeek: false,
                preemptsActiveSeek: true,
                issuesNewSeek: true
            )
        )
        #expect(
            !PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
                primedMatchesTerminal: true,
                reusesCompletedSeek: false,
                preemptsActiveSeek: false,
                issuesNewSeek: true
            )
        )
        // The finger did not stop where the prediction said.
        #expect(
            !PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
                primedMatchesTerminal: false,
                reusesCompletedSeek: true,
                preemptsActiveSeek: false,
                issuesNewSeek: false
            )
        )
    }

    /// 664 field regression. Every discrete seek — project-open restore,
    /// timeline tap, transport boundary jump, frame jump — must publish its
    /// committed frame on the narrow live-position bus, because that bus is the
    /// retained render clock's only paused time anchor. The two scrub arms must
    /// NOT publish again: the coalesced tick and the release both already put
    /// that exact frame on the bus, and a second publish moves every retained
    /// CALayer twice for one finger sample.
    @Test func onlyDiscreteSeeksPublishTheCommittedFrameOnTheLivePositionBus() {
        #expect(
            PlaybackSeekPolicy.discreteSeekPublishesLivePosition(
                usesScrubCoalescing: false,
                finishesScrubCoalescing: false
            )
        )
        #expect(
            !PlaybackSeekPolicy.discreteSeekPublishesLivePosition(
                usesScrubCoalescing: true,
                finishesScrubCoalescing: false
            )
        )
        #expect(
            !PlaybackSeekPolicy.discreteSeekPublishesLivePosition(
                usesScrubCoalescing: false,
                finishesScrubCoalescing: true
            )
        )
        #expect(
            !PlaybackSeekPolicy.discreteSeekPublishesLivePosition(
                usesScrubCoalescing: true,
                finishesScrubCoalescing: true
            )
        )
    }
}
