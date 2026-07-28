import Foundation

#if canImport(UIKit)
import UIKit
#endif

/// UI-layer half of the `PlaybackRefreshClock` platform seam.
///
/// `Core/Engine/Frame/PlaybackRefreshClock.swift` owns every refresh-rate
/// arithmetic rule and declares `PlaybackDisplayRefreshRateSource`. This file is
/// the only place that reads the platform display, so the engine folder stays
/// free of UIKit/SwiftUI imports. The returned value and its `#if canImport`
/// fallback are identical to the pre-split implementation.
struct PlatformScreenDisplayRefreshRateSource: PlaybackDisplayRefreshRateSource {
    func deviceMaximumFramesPerSecond() -> Int {
        #if canImport(UIKit)
        return UIScreen.main.maximumFramesPerSecond
        #else
        return PlaybackRefreshClock.fallbackDisplayFPS
        #endif
    }
}

extension PlaybackRefreshClock {
    /// Plain lookup rather than an install-on-launch registry: there is no call
    /// ordering that can observe an unregistered source and silently downgrade
    /// the observer cadence.
    static var platformDisplayRefreshRateSource: any PlaybackDisplayRefreshRateSource {
        PlatformScreenDisplayRefreshRateSource()
    }
}
