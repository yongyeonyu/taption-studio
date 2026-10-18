import Testing
import TaptionCoreEngine
@testable import Taption

struct PlaybackRefreshClockTests {
    @Test func timeUpdateDeliveryKeyCoalescesSameSourceFrame() {
        let first = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: 1.000,
            activelyPlaying: true,
            sourceFPS: 30
        )
        let sameFrame = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: 1.010,
            activelyPlaying: true,
            sourceFPS: 30
        )
        let nextFrame = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: 1.040,
            activelyPlaying: true,
            sourceFPS: 30
        )

        #expect(first == sameFrame)
        #expect(first != nextFrame)
    }

    @Test func timeUpdateDeliveryKeyPreservesPlaybackStateTransitionOnSameFrame() {
        let playing = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: 1.000,
            activelyPlaying: true,
            sourceFPS: 30
        )
        let paused = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: 1.010,
            activelyPlaying: false,
            sourceFPS: 30
        )

        #expect(playing != paused)
    }

    @Test func timeUpdateDeliveryKeyDefersCoalescingUntilSourceFPSIsKnown() {
        #expect(
            VideoPlaybackTimeUpdateDeliveryPolicy.key(
                currentTime: 1,
                activelyPlaying: true,
                sourceFPS: nil
            ) == nil
        )
        #expect(
            VideoPlaybackTimeUpdateDeliveryPolicy.key(
                currentTime: 1,
                activelyPlaying: true,
                sourceFPS: 0
            ) == nil
        )
    }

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

    @Test func observerIntervalCapsToSourceCadenceWhenSourceFPSIsKnown() {
        // A 29.97 fps source caps the bookkeeping observer at 30 Hz even on a
        // 120 Hz display (`observerFPS` pins 30 below), so the interval is 1/30
        // rather than the display cadence.
        let interval = PlaybackRefreshClock.observerInterval(forSourceFPS: 29.97, displayFPS: 120)

        #expect(abs(interval.seconds - (1.0 / 30.0)) < 0.000001)
        #expect(abs(interval.seconds - (1.0 / 120.0)) > 0.001)
    }

    @Test func observerFPSCapsToSourceCadenceWhenSourceFPSIsKnown() {
        // The periodic observer only feeds throttled bookkeeping, so cap it at
        // ~2x the source FPS (floor 24) instead of the full display refresh.
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 23.976, displayFPS: 120) == 24)
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 29.97, displayFPS: 120) == 30)
        // 59.94 fps caps at ceil(119.88) = 120, matching the display ceiling.
        #expect(PlaybackRefreshClock.observerFPS(forSourceFPS: 59.94, displayFPS: 120) == 60)
        // A source at/above the display rate stays clamped to the display cadence.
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

    @Test func appClockIsEquivalentToThePackagedCadencePolicy() {
        for displayFPS in [0, 12, 30, 60, 120, 500] {
            #expect(
                PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
                    == PlaybackRefreshRatePolicy.normalizedDisplayFPS(displayFPS)
            )
            #expect(
                PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: displayFPS)
                    == PlaybackRefreshRatePolicy.preferredFrameRateMinimum(forDisplayFPS: displayFPS)
            )
        }

        let sourceRates: [Double?] = [nil, 0, 23.976, 29.97, 59.94, 120]
        for sourceFPS in sourceRates {
            #expect(
                PlaybackRefreshClock.observerFPS(forSourceFPS: sourceFPS, displayFPS: 120)
                    == PlaybackRefreshRatePolicy.observerFPS(
                        forSourceFPS: sourceFPS,
                        displayFPS: 120
                    )
            )
        }
    }
}
