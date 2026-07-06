import Testing
@testable import Taption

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

    @Test func observerIntervalUsesDisplayCadenceWhenSourceFPSIsKnown() {
        let interval = PlaybackRefreshClock.observerInterval(forSourceFPS: 29.97, displayFPS: 120)

        #expect(abs(interval.seconds - (1.0 / 120.0)) < 0.000001)
    }

    @Test func observerFPSUsesDisplayCadenceWhenSourceFPSIsKnown() {
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 23.976, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 59.94, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 120, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 120, displayFPS: 60) == 60)
    }

    @Test func observerFPSFallsBackToDisplayCadenceWhenSourceFPSIsUnknown() {
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: nil, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 0, displayFPS: 60) == 60)
    }

    @Test func displayFPSUsesDeviceMaximumWithoutEnergyDemotion() {
        #expect(PlaybackRefreshClock.displayFPSForDeviceMaximum(120) == 120)
        #expect(PlaybackRefreshClock.displayFPSForDeviceMaximum(60) == 60)
        #expect(PlaybackRefreshClock.displayFPSForDeviceMaximum(0) == PlaybackRefreshClock.fallbackDisplayFPS)
    }

    @Test func preferredFrameRateMinimumAvoidsThirtyHertzDemotionOnHighRefreshDisplays() {
        #expect(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: 120) == 80)
        #expect(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: 60) == 60)
        #expect(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: 30) == 30)
    }
}
