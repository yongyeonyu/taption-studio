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

    @Test func observerIntervalUsesSourceCadenceWhenSourceFPSIsKnown() {
        let interval = PlaybackRefreshClock.observerInterval(forSourceFPS: 29.97, displayFPS: 120)

        #expect(abs(interval.seconds - (1.0 / 30.0)) < 0.000001)
    }

    @Test func observerFPSUsesSourceCadenceWhenSourceFPSIsKnown() {
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 23.976, displayFPS: 120) == 24)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 30)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 59.94, displayFPS: 120) == 60)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 120, displayFPS: 120) == 120)
    }

    @Test func observerFPSFallsBackToDisplayCadenceWhenSourceFPSIsUnknown() {
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: nil, displayFPS: 120) == 120)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 0, displayFPS: 60) == 60)
    }

    @Test func energyAwareDisplayFPSKeepsFullRefreshOnlyWhenResourcesAreHealthy() {
        #expect(
            PlaybackRefreshClock.energyAwareDisplayFPS(
                120,
                lowPowerModeEnabled: false,
                thermalState: .nominal,
                performanceTier: .high
            ) == 120
        )
        #expect(
            PlaybackRefreshClock.energyAwareDisplayFPS(
                120,
                lowPowerModeEnabled: true,
                thermalState: .nominal,
                performanceTier: .high
            ) == PlaybackRefreshClock.energySavingDisplayFPS
        )
        #expect(
            PlaybackRefreshClock.energyAwareDisplayFPS(
                120,
                lowPowerModeEnabled: false,
                thermalState: .serious,
                performanceTier: .high
            ) == PlaybackRefreshClock.energySavingDisplayFPS
        )
        #expect(
            PlaybackRefreshClock.energyAwareDisplayFPS(
                120,
                lowPowerModeEnabled: false,
                thermalState: .nominal,
                performanceTier: .low
            ) == PlaybackRefreshClock.energySavingDisplayFPS
        )
    }
}
