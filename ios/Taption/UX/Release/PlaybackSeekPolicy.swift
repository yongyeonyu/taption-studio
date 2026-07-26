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
}
