import CoreMedia
import Foundation

enum PlaybackSeekPolicy {
    static let maximumPreviewToleranceSeconds = 0.08

    static func tolerance(
        exact: Bool,
        fps: Double,
        displayFPS: Int = PlaybackRefreshClock.supportedDisplayFPS()
    ) -> CMTime {
        guard !exact else {
            return .zero
        }
        let seconds = previewToleranceSeconds(fps: fps, displayFPS: displayFPS)
        return CMTime(
            seconds: seconds,
            preferredTimescale: CMTimeScale(max(600, PlaybackRefreshClock.normalizedDisplayFPS(displayFPS) * 10))
        )
    }

    static func previewToleranceSeconds(fps: Double, displayFPS: Int) -> Double {
        let videoFrameDuration = 1.0 / FrameClockSync.normalizeFPS(fps)
        let displayFrameDuration = 1.0 / Double(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
        return min(maximumPreviewToleranceSeconds, max(videoFrameDuration, displayFrameDuration))
    }

    static func timelineScrubRequiresExactSeek(finished: Bool) -> Bool {
        _ = finished
        return true
    }

    /// A release-time exact seek must not wait behind an obsolete in-flight
    /// preview seek. Long-GOP media can otherwise pay for two serial decodes
    /// after finger-up: first the stale preview frame, then the committed
    /// release frame. Reuse the active decode only when both its target and
    /// tolerance already match the terminal request exactly.
    static func terminalScrubShouldPreemptActiveSeek(
        isSeekInFlight: Bool,
        activeTime: CMTime?,
        activeTolerance: CMTime?,
        terminalTime: CMTime,
        terminalTolerance: CMTime
    ) -> Bool {
        guard isSeekInFlight else { return false }
        guard let activeTime, let activeTolerance else { return true }
        return CMTimeCompare(activeTime, terminalTime) != 0
            || CMTimeCompare(activeTolerance, terminalTolerance) != 0
    }

    /// A completed exact preview already establishes the same AVPlayer frame
    /// requested at finger-up. Reissuing that identical seek can force another
    /// long-GOP random-access decode even though the release model frame is
    /// already exact. Reuse is valid only while no newer seek is in flight and
    /// both target and tolerance match the completed request exactly.
    static func terminalScrubCanReuseCompletedSeek(
        isSeekInFlight: Bool,
        completedTime: CMTime?,
        completedTolerance: CMTime?,
        terminalTime: CMTime,
        terminalTolerance: CMTime
    ) -> Bool {
        guard !isSeekInFlight,
              let completedTime,
              let completedTolerance else {
            return false
        }
        return CMTimeCompare(completedTime, terminalTime) == 0
            && CMTimeCompare(completedTolerance, terminalTolerance) == 0
    }

    /// What a predictive release-seek prime has to do with the decoder state it
    /// finds (`AISS_RELEASE_SEEK_PRIMING`).
    ///
    /// Priming never changes the release contract; it only decides whether the
    /// exact predicted frame already owns the decoder.
    nonisolated enum TimelineScrubPrimingAction: String, Equatable, Sendable {
        /// The identical exact frame is already decoded and idle. The release
        /// will reuse it; issuing again would repeat a random-access decode.
        case alreadyDecoded = "already_decoded"
        /// The identical exact frame is the decode in flight. Adopting it is
        /// strictly better than cancelling and restarting the same work.
        case adoptActiveSeek = "adopt_active_seek"
        /// An obsolete preview decode is in flight. Cancel it and start the
        /// predicted frame now, which is exactly what the release would do
        /// later — only early enough to finish before finger-up.
        case preemptActiveSeek = "preempt_active_seek"
        /// Nothing is in flight, so the prime starts the decode itself.
        case issueNewSeek = "issue_new_seek"

        var issuesDecoderSeek: Bool {
            self == .preemptActiveSeek || self == .issueNewSeek
        }
    }

    static func primingAction(
        isSeekInFlight: Bool,
        activeTime: CMTime?,
        activeTolerance: CMTime?,
        completedTime: CMTime?,
        completedTolerance: CMTime?,
        primedTime: CMTime,
        primedTolerance: CMTime
    ) -> TimelineScrubPrimingAction {
        if isSeekInFlight {
            if let activeTime,
               let activeTolerance,
               CMTimeCompare(activeTime, primedTime) == 0,
               CMTimeCompare(activeTolerance, primedTolerance) == 0 {
                return .adoptActiveSeek
            }
            return .preemptActiveSeek
        }
        if terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: false,
            completedTime: completedTime,
            completedTolerance: completedTolerance,
            terminalTime: primedTime,
            terminalTolerance: primedTolerance
        ) {
            return .alreadyDecoded
        }
        return .issueNewSeek
    }

    /// Whether this seek must hand its committed frame to the narrow live
    /// position bus (`playTimePublisher`).
    ///
    /// The retained render clock's ONLY paused time source is the anchor
    /// written by that bus (`TimelineRenderClock.currentSampledTime` returns
    /// `fallbackTime` while paused). A seek that moves AVPlayer without
    /// publishing therefore leaves ruler, waveform, clip and subtitle lanes
    /// presenting the pre-seek frame until an unrelated SwiftUI relayout
    /// happens to re-anchor them.
    ///
    /// - Coalesced drag ticks (`usesScrubCoalescing`) already published the
    ///   identical frame in the same input callback; republishing would move
    ///   every retained CALayer twice for one finger sample.
    /// - A scrub release (`finishesScrubCoalescing`) ran
    ///   `previewTimelinePosition(toFrame:)` first, which published that exact
    ///   committed frame.
    /// Everything else — project-open restore, timeline tap, `<<`/`>>`, frame
    /// jump, transport boundary jump — is a discrete seek that has no other
    /// publisher, and must publish exactly once.
    static func discreteSeekPublishesLivePosition(
        usesScrubCoalescing: Bool,
        finishesScrubCoalescing: Bool
    ) -> Bool {
        !usesScrubCoalescing && !finishesScrubCoalescing
    }

    /// Whether the finger-up actually consumed the primed decode.
    ///
    /// Fail-closed accounting: a release that had to preempt or start a fresh
    /// decode paid the full decoder cost, so it is a wasted prediction even when
    /// the frame happens to match. Only reuse of the completed primed decode, or
    /// adoption of the still-running primed decode, counts as a hit.
    static func terminalScrubConsumedPrimedSeek(
        primedMatchesTerminal: Bool,
        reusesCompletedSeek: Bool,
        preemptsActiveSeek: Bool,
        issuesNewSeek: Bool
    ) -> Bool {
        guard primedMatchesTerminal else { return false }
        if reusesCompletedSeek { return true }
        // The only remaining no-decode route is adopting the running primed
        // decode; preempting or issuing means the prediction bought nothing.
        return !preemptsActiveSeek && !issuesNewSeek
    }
}
