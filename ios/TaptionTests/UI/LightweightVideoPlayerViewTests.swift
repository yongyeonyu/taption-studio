import AVFoundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct LightweightVideoPlayerViewTests {
    @Test func playerLayerUsesHardwareCompositedPreviewTuning() {
        let view = LightweightPlayerLayerView()

        #expect(view.isOpaque)
        #expect(ObjectIdentifier(type(of: view.layer)) == ObjectIdentifier(AVPlayerLayer.self))
        #expect(view.layer === view.playerLayer)
        #expect(view.playerLayer.videoGravity == .resizeAspect)
        #expect(view.playerLayer.isOpaque)
        #expect(view.playerLayer.needsDisplayOnBoundsChange == false)
        #expect(view.playerLayer.drawsAsynchronously)
        #expect(view.playerLayer.allowsEdgeAntialiasing == false)
        #expect(view.playerLayer.shouldRasterize == false)
        #expect(view.playerLayer.contentsScale == UIScreen.main.scale)
        #expect(view.playerLayer.rasterizationScale == UIScreen.main.scale)
        #expect(view.playerLayer.minificationFilter == .linear)
        #expect(view.playerLayer.magnificationFilter == .linear)
    }
}
