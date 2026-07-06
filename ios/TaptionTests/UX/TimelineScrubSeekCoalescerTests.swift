import Testing
@testable import Taption

struct TimelineScrubSeekCoalescerTests {
    @Test func previewSeeksAreCoalescedButFinishedSeekAlwaysRuns() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 0.1)

        let firstPreview = coalescer.shouldSeek(frame: 10, finished: false, now: 1.0)
        let skippedPreview = coalescer.shouldSeek(frame: 11, finished: false, now: 1.05)
        let delayedPreview = coalescer.shouldSeek(frame: 12, finished: false, now: 1.11)
        let finishedSeek = coalescer.shouldSeek(frame: 13, finished: true, now: 1.12)

        #expect(firstPreview)
        #expect(!skippedPreview)
        #expect(delayedPreview)
        #expect(finishedSeek)
        #expect(coalescer.lastPreviewSeekFrame == nil)
    }

    @Test func expandedLongVideosUseSlowerPreviewSeekCadence() {
        let fitFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 90 * 60,
            isTimelineExpanded: false,
            displayFPS: 120
        )
        let expandedFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 90 * 60,
            isTimelineExpanded: true,
            displayFPS: 120
        )
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: 90 * 60,
            isTimelineExpanded: true,
            displayFPS: 120
        )

        #expect(fitFPS == TimelineScrubSeekPerformancePolicy.defaultPreviewFPS)
        #expect(expandedFPS == TimelineScrubSeekPerformancePolicy.expandedHugeVideoPreviewFPS)
        #expect(abs(interval - (1.0 / TimelineScrubSeekPerformancePolicy.expandedHugeVideoPreviewFPS)) < 0.000001)
    }

    @Test func globalCanvasOverviewKeepsDefaultCadenceWithoutFrameSkip() {
        let overviewFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let longOverviewFPS = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 20 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            isGlobalCanvasOverview: true,
            displayFPS: 120
        )
        let frameDelta = TimelineScrubSeekPerformancePolicy.minimumPreviewFrameDelta(
            fps: 30,
            isGlobalCanvasOverview: true
        )

        #expect(overviewFPS == TimelineScrubSeekPerformancePolicy.globalCanvasOverviewPreviewFPS)
        #expect(longOverviewFPS == TimelineScrubSeekPerformancePolicy.globalCanvasOverviewLongVideoPreviewFPS)
        #expect(abs(interval - (1.0 / TimelineScrubSeekPerformancePolicy.globalCanvasOverviewPreviewFPS)) < 0.000001)
        // Owner-reported fullscreen scrub regression: the overview interval
        // cap must stay at/above the default scrub cadence, and the frame
        // delta must never skip visually meaningful moves — completion-based
        // in-flight coalescing (VideoPlaybackUXController.scrubSeek) is the
        // real decode-pressure governor.
        #expect(TimelineScrubSeekPerformancePolicy.globalCanvasOverviewPreviewFPS >= TimelineScrubSeekPerformancePolicy.defaultPreviewFPS)
        #expect(frameDelta == 1)
    }

    @Test func shortExpandedVideosKeepDefaultPreviewCadence() {
        let fps = TimelineScrubSeekPerformancePolicy.previewFPS(
            videoDuration: 5 * 60,
            isTimelineExpanded: true,
            displayFPS: 60
        )

        #expect(fps == TimelineScrubSeekPerformancePolicy.defaultPreviewFPS)
    }

    @Test func perCallIntervalCanThrottleWithoutRecreatingCoalescer() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 1.0 / 30.0)

        let firstPreview = coalescer.shouldSeek(frame: 10, finished: false, now: 1.0)
        let skippedPreview = coalescer.shouldSeek(
            frame: 11,
            finished: false,
            now: 1.05,
            minimumPreviewInterval: 0.1
        )
        let delayedPreview = coalescer.shouldSeek(
            frame: 12,
            finished: false,
            now: 1.11,
            minimumPreviewInterval: 0.1
        )

        #expect(firstPreview)
        #expect(!skippedPreview)
        #expect(delayedPreview)
    }

    @Test func perCallFrameDeltaCanThrottleOverviewSeekWithoutBlockingFinishedSeek() {
        var coalescer = TimelineScrubSeekCoalescer(minimumPreviewInterval: 0)

        let firstPreview = coalescer.shouldSeek(frame: 100, finished: false, now: 1.0)
        let skippedSmallMove = coalescer.shouldSeek(
            frame: 104,
            finished: false,
            now: 1.2,
            minimumPreviewFrameDelta: 6
        )
        let acceptedLargeMove = coalescer.shouldSeek(
            frame: 106,
            finished: false,
            now: 1.3,
            minimumPreviewFrameDelta: 6
        )
        let finishedSeek = coalescer.shouldSeek(
            frame: 107,
            finished: true,
            now: 1.4,
            minimumPreviewFrameDelta: 6
        )

        #expect(firstPreview)
        #expect(!skippedSmallMove)
        #expect(acceptedLargeMove)
        #expect(finishedSeek)
        #expect(coalescer.lastPreviewSeekFrame == nil)
    }
}
