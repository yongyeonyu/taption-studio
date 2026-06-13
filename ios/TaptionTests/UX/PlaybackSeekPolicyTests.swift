import Testing
@testable import Taption

struct PlaybackSeekPolicyTests {
    @Test func exactSeekUsesZeroToleranceForFrameStepsAndRelease() {
        let tolerance = PlaybackSeekPolicy.tolerance(exact: true, fps: 30, displayFPS: 120)

        #expect(tolerance.seconds == 0)
    }

    @Test func previewSeekToleranceTracksOneVideoFrameAtDisplayCadence() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 30, displayFPS: 120)

        #expect(abs(tolerance - (1.0 / 30.0)) < 0.000001)
    }

    @Test func highFPSPreviewSeekCanUseDisplayRefreshCadence() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 120, displayFPS: 120)

        #expect(abs(tolerance - (1.0 / 120.0)) < 0.000001)
    }

    @Test func previewSeekToleranceStaysBelowLegacyLooseSeekWindow() {
        let tolerance = PlaybackSeekPolicy.previewToleranceSeconds(fps: 10, displayFPS: 30)

        #expect(tolerance == PlaybackSeekPolicy.maximumPreviewToleranceSeconds)
    }

    @Test func av1SoftwareScrubPreviewRequiresExactSeekBeforeRelease() {
        #expect(
            PlaybackSeekPolicy.timelineScrubRequiresExactSeek(
                finished: false,
                isUsingAV1SoftwarePlayback: true
            )
        )
        #expect(
            PlaybackSeekPolicy.timelineScrubRequiresExactSeek(
                finished: true,
                isUsingAV1SoftwarePlayback: false
            )
        )
        #expect(
            !PlaybackSeekPolicy.timelineScrubRequiresExactSeek(
                finished: false,
                isUsingAV1SoftwarePlayback: false
            )
        )
    }

    @Test func pausedAV1SoftwarePreviewRequestsRenderHintOnlyWhenPaused() {
        #expect(
            PlaybackSeekPolicy.shouldRenderPausedAV1PreviewFrame(
                isUsingAV1SoftwarePlayback: true,
                isPlaying: false
            )
        )
        #expect(
            !PlaybackSeekPolicy.shouldRenderPausedAV1PreviewFrame(
                isUsingAV1SoftwarePlayback: true,
                isPlaying: true
            )
        )
        #expect(
            !PlaybackSeekPolicy.shouldRenderPausedAV1PreviewFrame(
                isUsingAV1SoftwarePlayback: false,
                isPlaying: false
            )
        )
    }
}
