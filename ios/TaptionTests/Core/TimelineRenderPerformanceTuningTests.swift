import Testing
@testable import Taption

struct TimelineRenderPerformanceTuningTests {
    @Test func subtitleSegmentDrawingGroupDefaultsToGPUResidentStaticPage() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleSegmentDrawingGroup)
    }

    @Test func subtitleStaticRenderDiagnosticsDefaultsToEnabledLowFrequencyProof() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesSubtitleStaticRenderDiagnosticsLogging)
    }

    @Test func waveformAndRulerAsyncCanvasDefaultToSynchronousSharpSurface() {
        #expect(TimelineRenderPerformanceTuning.defaultUsesAsyncWaveformCanvas == false)
        #expect(TimelineRenderPerformanceTuning.defaultUsesAsyncTimelineRulerCanvas == false)
    }

    @Test func postSTTPlaybackRenderClockPreservesDeviceMaximum() {
        let now = ProcessInfo.processInfo.systemUptime

        #expect(
            TimelineRenderPerformanceTuning.playbackRenderClockDisplayFPS(
                baseDisplayFPS: 120,
                now: now
            ) == 120
        )
        #expect(
            TimelineRenderPerformanceTuning.playbackRenderClockDisplayFPS(
                baseDisplayFPS: 60,
                now: now + 1
            ) == 60
        )
    }

    @Test func postSTTPlaybackRenderClockStartIsImmediateByDefault() {
        let now = ProcessInfo.processInfo.systemUptime
        TimelineRenderPerformanceTuning.deferPlaybackRenderClockStart(until: now + 1)

        #expect(TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockStartDelay == 0)
        #expect(TimelineRenderPerformanceTuning.shouldDeferPlaybackRenderClockStart(now: now))
        #expect(!TimelineRenderPerformanceTuning.shouldDeferPlaybackRenderClockStart(now: now + 2))
    }

    @Test func postSTTPlaybackTimeUpdatesCanBeDeferredTemporarily() {
        let now = ProcessInfo.processInfo.systemUptime
        TimelineRenderPerformanceTuning.deferPlaybackTimeUpdates(until: now + 1)

        #expect(TimelineRenderPerformanceTuning.shouldDeferPlaybackTimeUpdates(now: now))
        #expect(!TimelineRenderPerformanceTuning.shouldDeferPlaybackTimeUpdates(now: now + 2))
    }

    @Test func postSTTPlaybackVisualActivationIsImmediate() {
        #expect(TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay == 0)
    }

    @Test func adaptiveRenderScaleNarrowsOffscreenMarginWithoutDroppingBelowSafetyFloor() {
        #expect(
            TimelineRenderPerformanceTuning.resolvedSubtitleRenderWindowMarginFactor(
                baseFactor: 0.28,
                renderScale: 1
            ) == 0.28
        )
        let medium = TimelineRenderPerformanceTuning.resolvedSubtitleRenderWindowMarginFactor(
                baseFactor: 0.28,
                renderScale: 0.85
            )
        #expect(abs(medium - 0.238) < 0.000_001)
        #expect(
            TimelineRenderPerformanceTuning.resolvedSubtitleRenderWindowMarginFactor(
                baseFactor: 0.28,
                renderScale: 0.70
            ) == 0.2
        )
    }
}
