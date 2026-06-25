import CoreMedia
import Foundation

#if canImport(UIKit)
import UIKit
#endif

enum PlaybackRefreshClock {
    static let fallbackDisplayFPS = 60
    static let minimumObserverFPS = 1
    static let minimumDisplayFPS = 30
    static let maximumDisplayFPS = 240
    static let energySavingDisplayFPS = 30

    static func supportedDisplayFPS(
        profile: DeviceResourceProfile = DeviceResourceManager.currentProfile()
    ) -> Int {
        #if canImport(UIKit)
        return energyAwareDisplayFPS(
            UIScreen.main.maximumFramesPerSecond,
            lowPowerModeEnabled: profile.lowPowerModeEnabled,
            thermalState: profile.thermalState,
            performanceTier: profile.performanceTier
        )
        #else
        return fallbackDisplayFPS
        #endif
    }

    static func normalizedDisplayFPS(_ fps: Int) -> Int {
        guard fps > 0 else {
            return fallbackDisplayFPS
        }
        return min(maximumDisplayFPS, max(minimumDisplayFPS, fps))
    }

    static func energyAwareDisplayFPS(
        _ fps: Int,
        lowPowerModeEnabled: Bool,
        thermalState: ProcessInfo.ThermalState,
        performanceTier: DevicePerformanceTier
    ) -> Int {
        let normalized = normalizedDisplayFPS(fps)
        guard lowPowerModeEnabled
                || thermalState == .serious
                || thermalState == .critical
                || performanceTier == .low else {
            return normalized
        }
        return min(normalized, energySavingDisplayFPS)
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
