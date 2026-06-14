import CoreGraphics
import Testing
@testable import Taption

struct VideoPlayerPanelLayoutRefreshPolicyTests {
    @Test func refreshesPausedAV1FrameWhenDrawableSizeChanges() {
        #expect(
            VideoPlayerPanelLayoutRefreshPolicy.shouldRefreshPausedAV1Frame(
                previousSize: CGSize(width: 640, height: 360),
                nextSize: CGSize(width: 512, height: 288),
                hasAV1SoftwarePlayer: true,
                isPlaying: false
            )
        )
    }

    @Test func doesNotRefreshWhenDrawableSizeDoesNotChange() {
        #expect(
            !VideoPlayerPanelLayoutRefreshPolicy.shouldRefreshPausedAV1Frame(
                previousSize: CGSize(width: 640, height: 360),
                nextSize: CGSize(width: 640, height: 360),
                hasAV1SoftwarePlayer: true,
                isPlaying: false
            )
        )
    }

    @Test func doesNotRefreshWithoutPausedAV1Player() {
        #expect(
            !VideoPlayerPanelLayoutRefreshPolicy.shouldRefreshPausedAV1Frame(
                previousSize: CGSize(width: 640, height: 360),
                nextSize: CGSize(width: 512, height: 288),
                hasAV1SoftwarePlayer: false,
                isPlaying: false
            )
        )
        #expect(
            !VideoPlayerPanelLayoutRefreshPolicy.shouldRefreshPausedAV1Frame(
                previousSize: CGSize(width: 640, height: 360),
                nextSize: CGSize(width: 512, height: 288),
                hasAV1SoftwarePlayer: true,
                isPlaying: true
            )
        )
    }

    @Test func doesNotRefreshFromZeroSizedInitialLayout() {
        #expect(
            !VideoPlayerPanelLayoutRefreshPolicy.shouldRefreshPausedAV1Frame(
                previousSize: .zero,
                nextSize: CGSize(width: 512, height: 288),
                hasAV1SoftwarePlayer: true,
                isPlaying: false
            )
        )
    }
}
