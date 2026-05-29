import Testing
@testable import iPadSubtitleEditor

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
}
