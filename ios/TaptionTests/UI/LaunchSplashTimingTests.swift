import Testing
@testable import Taption

/// SPLFST1130: the owner asked for the launch logo to run 100x faster
/// (3.5 s authored: 2.4 s animation + 0.7 s hold + 0.4 s fade).
@MainActor
struct LaunchSplashTimingTests {
    @Test func launchSplashFinishesWithinFortyMilliseconds() {
        let total = TaptionLaunchSplashView.visibleSeconds(reduceMotion: false)
            + TaptionLaunchSplashView.fadeOutSeconds
        #expect(total <= 0.04, "splash takes \(total) s")
        #expect(total > 0)
    }

    @Test func reducedMotionSplashIsAlsoFast() {
        let total = TaptionLaunchSplashView.visibleSeconds(reduceMotion: true)
            + TaptionLaunchSplashView.fadeOutSeconds
        #expect(total <= 0.04, "reduced-motion splash takes \(total) s")
    }
}
