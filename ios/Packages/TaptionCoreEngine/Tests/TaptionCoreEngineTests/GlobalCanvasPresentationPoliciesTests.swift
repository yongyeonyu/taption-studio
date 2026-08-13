import Testing
import TaptionCoreEngine

@Suite("Global canvas presentation policies")
struct GlobalCanvasPresentationPoliciesTests {
    @Test func previewFrameUsesPlaybackOrNavigationFocusAndClamps() {
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: 45,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: true
        ) == 90)
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: 250,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: false
        ) == 180)
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: -20,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: false
        ) == 0)
    }
}
