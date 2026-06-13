import AVFoundation
import AVKit
import Testing
import UIKit
@testable import Taption

@MainActor
struct LightweightVideoPlayerViewTests {
    @Test func systemVideoPlayerHostingControllerUsesAVKitSurfaceForCodecPlayback() {
        let player = AVPlayer()
        let controller = SystemVideoPlayerHostingController()

        controller.configure(player: player)
        controller.loadViewIfNeeded()

        #expect(controller.player === player)
        #expect(controller.showsPlaybackControls == false)
        #expect(controller.videoGravity == .resizeAspect)
        #expect(controller.allowsPictureInPicturePlayback == false)
        #expect(controller.view.isUserInteractionEnabled == false)
    }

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
