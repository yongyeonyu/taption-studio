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
}
