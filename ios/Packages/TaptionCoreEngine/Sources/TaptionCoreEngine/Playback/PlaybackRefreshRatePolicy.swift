import Foundation

/// UI-free playback refresh-rate rules.
///
/// AVPlayer observation, platform display reads, and CoreMedia time values stay
/// in the app adapter. This policy owns only the deterministic cadence math so
/// feature and renderer owners share one refresh contract without importing UI
/// frameworks into the engine package.
public enum PlaybackRefreshRatePolicy {
    public static let fallbackDisplayFPS = 60
    public static let minimumDisplayFPS = 30
    public static let preferredMinimumDisplayFPS = 80
    public static let maximumDisplayFPS = 240

    public static func normalizedDisplayFPS(_ fps: Int) -> Int {
        guard fps > 0 else {
            return fallbackDisplayFPS
        }
        return min(maximumDisplayFPS, max(minimumDisplayFPS, fps))
    }

    public static func preferredFrameRateMinimum(forDisplayFPS displayFPS: Int) -> Int {
        min(preferredMinimumDisplayFPS, normalizedDisplayFPS(displayFPS))
    }

    public static func observerFPS(forDisplayFPS displayFPS: Int) -> Int {
        normalizedDisplayFPS(displayFPS)
    }

    public static func observerFPS(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int
    ) -> Int {
        // The periodic observer only feeds throttled bookkeeping. The smooth
        // playhead uses a separate vsync clock, so source cadence caps observer
        // wakeups without changing frame or presentation truth.
        let displayObserverFPS = observerFPS(forDisplayFPS: displayFPS)
        guard let sourceFPS, sourceFPS.isFinite, sourceFPS > 0 else {
            return displayObserverFPS
        }
        let boundedSourceFPS = min(sourceFPS, Double(displayObserverFPS))
        let sourceCap = max(24, Int(ceil(boundedSourceFPS)))
        return min(displayObserverFPS, sourceCap)
    }
}
