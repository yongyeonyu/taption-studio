import AVFoundation
import Testing
import UIKit
@testable import iPadSubtitleEditor

@MainActor
struct LightweightVideoPlayerViewTests {
    @Test func playerLayerUsesHardwareCompositedPreviewTuning() {
        let view = LightweightPlayerLayerView()

        #expect(view.isOpaque)
        #expect(view.playerLayer is AVPlayerLayer)
        #expect(view.playerLayer.videoGravity == .resizeAspect)
        #expect(view.playerLayer.needsDisplayOnBoundsChange == false)
        #expect(view.playerLayer.drawsAsynchronously)
        #expect(view.playerLayer.minificationFilter == .linear)
        #expect(view.playerLayer.magnificationFilter == .linear)
    }
}
