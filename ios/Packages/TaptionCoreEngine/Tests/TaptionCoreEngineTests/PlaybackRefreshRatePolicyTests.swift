import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine playback refresh rate")
struct PlaybackRefreshRatePolicyTests {
    @Test func normalizationFallsBackAndClampsToTheSupportedRange() {
        #expect(
            PlaybackRefreshRatePolicy.normalizedDisplayFPS(0)
                == PlaybackRefreshRatePolicy.fallbackDisplayFPS
        )
        #expect(
            PlaybackRefreshRatePolicy.normalizedDisplayFPS(12)
                == PlaybackRefreshRatePolicy.minimumDisplayFPS
        )
        #expect(PlaybackRefreshRatePolicy.normalizedDisplayFPS(120) == 120)
        #expect(
            PlaybackRefreshRatePolicy.normalizedDisplayFPS(500)
                == PlaybackRefreshRatePolicy.maximumDisplayFPS
        )
    }

    @Test func preferredMinimumNeverDemotesTheActualDisplayCadence() {
        #expect(PlaybackRefreshRatePolicy.preferredFrameRateMinimum(forDisplayFPS: 120) == 80)
        #expect(PlaybackRefreshRatePolicy.preferredFrameRateMinimum(forDisplayFPS: 60) == 60)
        #expect(PlaybackRefreshRatePolicy.preferredFrameRateMinimum(forDisplayFPS: 30) == 30)
    }

    @Test func sourceCadenceCapsOnlyTheBookkeepingObserver() {
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 23.976, displayFPS: 120) == 48)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 60)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 59.94, displayFPS: 120) == 120)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 120, displayFPS: 60) == 60)
    }

    @Test func unknownSourceUsesTheNormalizedDisplayCadence() {
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: nil, displayFPS: 120) == 120)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 0, displayFPS: 60) == 60)
    }
}
