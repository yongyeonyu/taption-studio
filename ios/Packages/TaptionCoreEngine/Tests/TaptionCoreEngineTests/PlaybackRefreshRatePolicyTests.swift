import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine playback refresh rate")
struct PlaybackRefreshRatePolicyTests {
    @Test func invalidOrHugeSourceRatesCannotTrapIntegerConversion() {
        for fps in [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, Double(Int.max)] {
            #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: fps, displayFPS: 120) == 120)
        }
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 240, displayFPS: 60) == 60)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 30)
    }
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
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 23.976, displayFPS: 120) == 24)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 30)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 59.94, displayFPS: 120) == 60)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 120, displayFPS: 60) == 60)
    }

    @Test func unknownSourceUsesTheNormalizedDisplayCadence() {
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: nil, displayFPS: 120) == 120)
        #expect(PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 0, displayFPS: 60) == 60)
    }
}
