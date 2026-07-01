import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToTwoDPath() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup == false)
    }

    @Test func subtitleStaticRenderDiagnosticsDefaultsToEnabledLowFrequencyProof() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleStaticRenderDiagnosticsLogging)
    }

    @Test func waveformAndRulerAsyncCanvasDefaultToSynchronousSharpSurface() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesAsyncWaveformCanvas == false)
        #expect(TimelineRenderPerformanceTuning.defaultUsesAsyncTimelineRulerCanvas == false)
    }

    @Test func postSTTPlaybackRenderClockThrottleCapsDisplayFPSInsideWindow() {
        let now = ProcessInfo.processInfo.systemUptime
        TimelineRenderPerformanceTuning.throttlePlaybackRenderClock(until: now + 1)

        #expect(
            TimelineRenderPerformanceTuning.playbackRenderClockDisplayFPS(
                baseDisplayFPS: 120,
                now: now
            ) == TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockDisplayFPS
        )
        #expect(
            TimelineRenderPerformanceTuning.playbackRenderClockDisplayFPS(
                baseDisplayFPS: 120,
                now: now + 2
            ) == 120
        )
    }

    @Test func postSTTPlaybackRenderClockStartCanBeDeferredTemporarily() {
        let now = ProcessInfo.processInfo.systemUptime
        TimelineRenderPerformanceTuning.deferPlaybackRenderClockStart(until: now + 1)

        #expect(TimelineRenderPerformanceTuning.shouldDeferPlaybackRenderClockStart(now: now))
        #expect(!TimelineRenderPerformanceTuning.shouldDeferPlaybackRenderClockStart(now: now + 2))
    }

    @Test func postSTTPlaybackTimeUpdatesCanBeDeferredTemporarily() {
        let now = ProcessInfo.processInfo.systemUptime
        TimelineRenderPerformanceTuning.deferPlaybackTimeUpdates(until: now + 1)

        #expect(TimelineRenderPerformanceTuning.shouldDeferPlaybackTimeUpdates(now: now))
        #expect(!TimelineRenderPerformanceTuning.shouldDeferPlaybackTimeUpdates(now: now + 2))
    }

    @Test func postSTTPlaybackVisualActivationDelayLeavesRoomForInitialHeartbeatProbe() {
        #expect(
            TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay >
                TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockStartDelay
        )
    }
}
