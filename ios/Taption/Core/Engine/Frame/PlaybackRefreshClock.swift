import CoreMedia
import Foundation
import TaptionCoreEngine

/// Engine boundary seam for the one platform value this clock cannot compute:
/// the device's maximum display refresh rate. `Core/Engine` never links UIKit,
/// so the UI layer owns the concrete `UIScreen`/`CADisplayLink` reader and
/// publishes it through this protocol (`PlaybackRefreshClock+PlatformDisplay`).
protocol PlaybackDisplayRefreshRateSource {
    func deviceMaximumFramesPerSecond() -> Int
}

enum PlaybackRefreshClock {
    // Source-compatible app adapter. The package owns the UI-free cadence
    // arithmetic; this layer retains the platform reader and CMTime bridge.
    static let fallbackDisplayFPS = TaptionCoreEngine.PlaybackRefreshRatePolicy.fallbackDisplayFPS
    static let minimumDisplayFPS = TaptionCoreEngine.PlaybackRefreshRatePolicy.minimumDisplayFPS
    static let preferredMinimumDisplayFPS = TaptionCoreEngine.PlaybackRefreshRatePolicy.preferredMinimumDisplayFPS
    static let maximumDisplayFPS = TaptionCoreEngine.PlaybackRefreshRatePolicy.maximumDisplayFPS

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
        TaptionCoreEngine.PlaybackRefreshRatePolicy.normalizedDisplayFPS(fps)
    }

    static func preferredFrameRateMinimum(forDisplayFPS displayFPS: Int) -> Int {
        TaptionCoreEngine.PlaybackRefreshRatePolicy.preferredFrameRateMinimum(
            forDisplayFPS: displayFPS
        )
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
        TaptionCoreEngine.PlaybackRefreshRatePolicy.observerFPS(
            forDisplayFPS: displayFPS
        )
    }

    static func observerFPS(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int = supportedDisplayFPS()
    ) -> Int {
        TaptionCoreEngine.PlaybackRefreshRatePolicy.observerFPS(
            forSourceFPS: sourceFPS,
            displayFPS: displayFPS
        )
    }
}
