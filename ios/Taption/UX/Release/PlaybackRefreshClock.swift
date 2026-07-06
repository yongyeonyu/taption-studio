import CoreMedia
import Foundation

#if canImport(UIKit)
import UIKit
#endif

enum PlaybackRefreshClock {
    static let fallbackDisplayFPS = 60
    static let minimumObserverFPS = 1
    static let minimumDisplayFPS = 30
    static let preferredMinimumDisplayFPS = 80
    static let maximumDisplayFPS = 240

    static func supportedDisplayFPS(
        profile _: DeviceResourceProfile = DeviceResourceManager.currentProfile()
    ) -> Int {
        #if canImport(UIKit)
        return displayFPSForDeviceMaximum(UIScreen.main.maximumFramesPerSecond)
        #else
        return fallbackDisplayFPS
        #endif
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
        return CMTime(seconds: 1.0 / Double(fps), preferredTimescale: CMTimeScale(max(600, fps * 10)))
    }

    static func observerInterval(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int = supportedDisplayFPS()
    ) -> CMTime {
        let fps = observerFPS(forSourceFPS: sourceFPS, displayFPS: displayFPS)
        return CMTime(seconds: 1.0 / Double(fps), preferredTimescale: CMTimeScale(max(600, fps * 10)))
    }

    static func observerFPS(forDisplayFPS displayFPS: Int = supportedDisplayFPS()) -> Int {
        normalizedDisplayFPS(displayFPS)
    }

    static func observerFPS(
        forSourceFPS sourceFPS: Double?,
        displayFPS: Int = supportedDisplayFPS()
    ) -> Int {
        guard let sourceFPS, sourceFPS.isFinite, sourceFPS > 0 else {
            return observerFPS(forDisplayFPS: displayFPS)
        }
        let roundedSourceFPS = Int(sourceFPS.rounded(.toNearestOrAwayFromZero))
        return min(maximumDisplayFPS, max(minimumObserverFPS, roundedSourceFPS))
    }
}
