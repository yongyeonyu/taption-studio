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
}
