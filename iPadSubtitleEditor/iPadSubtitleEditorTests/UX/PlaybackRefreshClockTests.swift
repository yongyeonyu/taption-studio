import Testing
@testable import iPadSubtitleEditor

struct PlaybackRefreshClockTests {
    @Test func displayFPSFallsBackWhenScreenValueIsMissing() {
        #expect(PlaybackRefreshClock.normalizedDisplayFPS(0) == PlaybackRefreshClock.fallbackDisplayFPS)
    }

    @Test func displayFPSClampsToSupportedRange() {
        #expect(PlaybackRefreshClock.normalizedDisplayFPS(12) == PlaybackRefreshClock.minimumDisplayFPS)
        #expect(PlaybackRefreshClock.normalizedDisplayFPS(120) == 120)
        #expect(PlaybackRefreshClock.normalizedDisplayFPS(500) == PlaybackRefreshClock.maximumDisplayFPS)
    }

    @Test func observerIntervalUsesDisplayRefreshCadence() {
        let interval = PlaybackRefreshClock.observerInterval(forDisplayFPS: 120)

        #expect(abs(interval.seconds - (1.0 / 120.0)) < 0.000001)
    }
}
