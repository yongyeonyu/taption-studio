import CoreMedia
import Foundation

/// Engine boundary seam for the one platform value this clock cannot compute:
/// the device's maximum display refresh rate. `Core/Engine` never links UIKit,
/// so the UI layer owns the concrete `UIScreen`/`CADisplayLink` reader and
/// publishes it through this protocol (`PlaybackRefreshClock+PlatformDisplay`).
protocol PlaybackDisplayRefreshRateSource {
    func deviceMaximumFramesPerSecond() -> Int
}

enum PlaybackRefreshClock {
    static let fallbackDisplayFPS = 60
    static let minimumDisplayFPS = 30
    static let preferredMinimumDisplayFPS = 80
    static let maximumDisplayFPS = 240

    /// Resolves through the UI-layer platform source. Deliberately a plain
    /// lookup rather than an install-on-launch registry: no call ordering can
    /// observe an "unregistered" clock and silently downgrade observer cadence,
    /// and no mutable global is introduced into the engine.
    static func deviceMaximumFramesPerSecond() -> Int {
        platformDisplayRefreshRateSource.deviceMaximumFramesPerSecond()
    }

    /// The `profile` parameter was declared `profile _:` — never read — but its
    /// default argument was still evaluated at every call site, rebuilding a whole
    /// DeviceResourceProfile (thermal/memory/processor reads through existentials,
    /// plus a systemVersion String bridge) only to discard it. No caller ever passed
    /// it, so the parameter is removed rather than defaulted.
    static func supportedDisplayFPS() -> Int {
        displayFPSForDeviceMaximum(deviceMaximumFramesPerSecond())
    }

    static func displayFPSForDeviceMaximum(_ fps: Int) -> Int {
        normalizedDisplayFPS(fps)
    }

    static func normalizedDisplayFPS(_ fps: Int) -> Int {
        guard fps > 0 else {
            return fallbackDisplayFPS
        }
        return min(maximumDisplayFPS, max(minimumDisplayFPS, fps))
    }

    static func preferredFrameRateMinimum(forDisplayFPS displayFPS: Int) -> Int {
        let normalized = normalizedDisplayFPS(displayFPS)
        return min(preferredMinimumDisplayFPS, normalized)
    }

    static func observerInterval(forDisplayFPS displayFPS: Int = supportedDisplayFPS()) -> CMTime {
        let fps = observerFPS(forDisplayFPS: displayFPS)
        return FrameTimeQuantizer.frameDuration(fps: Double(fps))
    }

    static func observerInterval(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int = supportedDisplayFPS()
    ) -> CMTime {
        let fps = observerFPS(forSourceFPS: sourceFPS, displayFPS: displayFPS)
        return FrameTimeQuantizer.frameDuration(fps: Double(fps))
    }

    static func observerFPS(forDisplayFPS displayFPS: Int = supportedDisplayFPS()) -> Int {
        normalizedDisplayFPS(displayFPS)
    }

    static func observerFPS(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int = supportedDisplayFPS()
    ) -> Int {
        // The periodic time observer only feeds throttled model bookkeeping —
        // the smooth playhead runs off a separate vsync clock. Honor the source
        // FPS so a 24/30/60 fps clip does not wake this observer at the full
        // 120/240 Hz display cadence: ~2x the source rate keeps sample timing
        // tight while cutting wakeups on high-refresh displays. Fall back to the
        // display cadence only when the source rate is unknown/non-positive.
        let displayObserverFPS = observerFPS(forDisplayFPS: displayFPS)
        guard let sourceFPS, sourceFPS > 0 else {
            return displayObserverFPS
        }
        let sourceCap = max(24, Int(ceil(2.0 * sourceFPS)))
        return min(displayObserverFPS, sourceCap)
    }
}
