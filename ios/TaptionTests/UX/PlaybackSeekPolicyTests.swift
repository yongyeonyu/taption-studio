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

    /// D-5: the refusal reason must name exactly one input, and it must be the
    /// same evaluation the release itself used. A diagnostic that can disagree
    /// with the decision is worse than none.
    @Test func terminalScrubReuseRejectionNamesTheBlockingInput() {
        let target = CMTime(value: 121, timescale: 60)
        let other = CMTime(value: 120, timescale: 60)
        let loose = CMTime(value: 1, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .reused)
        // The observed `awaited_active_seek` release: the identical exact frame
        // was still decoding, so nothing finished existed to reuse.
        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: true,
            completedTime: nil,
            completedTolerance: nil,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .seekInFlight)
        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: nil,
            completedTolerance: nil,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .noCompletedDecode)
        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: other,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .targetMismatch)
        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: target,
            completedTolerance: loose,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .toleranceMismatch)
        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: other,
            completedTolerance: loose,
            terminalTime: target,
            terminalTolerance: .zero
        ) == .targetAndToleranceMismatch)
    }

    /// The in-flight refusal must stay outside the "a comparison could have
    /// saved this" bucket. Only the tolerance term is a policy choice.
    @Test func onlyToleranceRefusalsAreAttributedToTheComparisonRule() {
        #expect(!PlaybackSeekPolicy.TerminalScrubReuseRejection
            .seekInFlight.isComparisonRefusal)
        #expect(!PlaybackSeekPolicy.TerminalScrubReuseRejection
            .noCompletedDecode.isComparisonRefusal)
        #expect(!PlaybackSeekPolicy.TerminalScrubReuseRejection
            .targetMismatch.isComparisonRefusal)
        #expect(PlaybackSeekPolicy.TerminalScrubReuseRejection
            .toleranceMismatch.isComparisonRefusal)
        #expect(PlaybackSeekPolicy.TerminalScrubReuseRejection
            .targetAndToleranceMismatch.isComparisonRefusal)
    }

    /// The decision and the reason are one evaluation. Every reachable input
    /// combination must agree, or the device log stops being evidence.
    @Test func reuseDecisionAndRejectionReasonNeverDisagree() {
        let times: [CMTime?] = [
            nil,
            CMTime(value: 120, timescale: 60),
            CMTime(value: 121, timescale: 60)
        ]
        let tolerances: [CMTime?] = [nil, .zero, CMTime(value: 1, timescale: 60)]
        let terminal = CMTime(value: 121, timescale: 60)
        var checked = 0
        for inFlight in [false, true] {
            for time in times {
                for tolerance in tolerances {
                    let canReuse =
                        PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
                            isSeekInFlight: inFlight,
                            completedTime: time,
                            completedTolerance: tolerance,
                            terminalTime: terminal,
                            terminalTolerance: .zero
                        )
                    let rejection =
                        PlaybackSeekPolicy.terminalScrubReuseRejection(
                            isSeekInFlight: inFlight,
                            completedTime: time,
                            completedTolerance: tolerance,
                            terminalTime: terminal,
                            terminalTolerance: .zero
                        )
                    #expect(canReuse == (rejection == .reused))
                    checked += 1
                }
            }
        }
        #expect(checked == 18)
    }

    /// Reporting only. A finished decode of the terminal frame must still be
    /// visible while a newer decode is in flight, and must still not be reused:
    /// that newer decode is already moving the player off that frame.
    @Test func completedDecodeMatchIsReportedButNeverGrantsReuse() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubCompletedDecodeMatchesTerminal(
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
        #expect(!PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: true,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
        #expect(!PlaybackSeekPolicy.terminalScrubCompletedDecodeMatchesTerminal(
            completedTime: CMTime(value: 120, timescale: 60),
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: .zero
        ))
    }

    /// Pins the tolerance comparison to exact equality, including the
    /// direction a future narrowing would relax first.
    ///
    /// "Completed is stricter than or equal to the terminal request" is
    /// logically sound — a frame inside the tighter window is inside the looser
    /// one around the same target — but it is unreachable in the timeline
    /// scrub path (both sides are always `CMTime.zero`, pinned below) and
    /// bought nothing on the observed slow releases, whose refusal was an
    /// in-flight decode. Relaxing it therefore adds a reuse route no measured
    /// release can take, so it must be a deliberate edit that changes this
    /// expectation, not a quiet one.
    @Test func stricterCompletedToleranceStillRefusesReuse() {
        let target = CMTime(value: 121, timescale: 60)

        #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: false,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: CMTime(value: 1, timescale: 60)
        ) == .toleranceMismatch)
        #expect(!PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: false,
            completedTime: target,
            completedTolerance: .zero,
            terminalTime: target,
            terminalTolerance: CMTime(value: 1, timescale: 60)
        ))
    }

    /// Why the tolerance term can never be the refusal in the timeline scrub
    /// path: preview and release both derive their tolerance from
    /// `timelineScrubRequiresExactSeek`, which is unconditionally exact, so
    /// both sides are always `CMTime.zero`. Narrowing that comparison cannot
    /// convert any observed slow release.
    @Test func timelineScrubToleranceIsAlwaysZeroOnBothSidesOfTheComparison() {
        for fps in [23.976, 24, 25, 29.97, 30, 50, 59.94, 60] as [Double] {
            let preview = PlaybackSeekPolicy.tolerance(
                exact: PlaybackSeekPolicy.timelineScrubRequiresExactSeek(
                    finished: false
                ),
                fps: fps,
                displayFPS: 120
            )
            let release = PlaybackSeekPolicy.tolerance(
                exact: PlaybackSeekPolicy.timelineScrubRequiresExactSeek(
                    finished: true
                ),
                fps: fps,
                displayFPS: 120
            )
            #expect(CMTimeCompare(preview, .zero) == 0)
            #expect(CMTimeCompare(release, .zero) == 0)
            #expect(PlaybackSeekPolicy.terminalScrubReuseRejection(
                isSeekInFlight: false,
                completedTime: CMTime(value: 121, timescale: 60),
                completedTolerance: preview,
                terminalTime: CMTime(value: 121, timescale: 60),
                terminalTolerance: release
            ) == .reused)
        }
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
