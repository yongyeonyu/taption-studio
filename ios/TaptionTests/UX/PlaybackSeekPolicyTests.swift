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
}
