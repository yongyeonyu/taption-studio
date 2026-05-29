import CoreMedia

#if canImport(UIKit)
import UIKit
#endif

enum PlaybackRefreshClock {
    static let fallbackDisplayFPS = 60
    static let minimumDisplayFPS = 30
    static let maximumDisplayFPS = 240

    static func supportedDisplayFPS() -> Int {
        #if canImport(UIKit)
        return normalizedDisplayFPS(UIScreen.main.maximumFramesPerSecond)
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

    static func observerInterval(forDisplayFPS displayFPS: Int = supportedDisplayFPS()) -> CMTime {
        let fps = normalizedDisplayFPS(displayFPS)
        return CMTime(seconds: 1.0 / Double(fps), preferredTimescale: CMTimeScale(max(600, fps * 10)))
    }
}
