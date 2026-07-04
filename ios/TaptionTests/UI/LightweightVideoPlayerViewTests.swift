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

    @Test func playerLayerAppliesCanvasFitMethodGravityAndCustomTransform() {
        let view = LightweightPlayerLayerView()

        view.apply(.default)
        #expect(view.playerLayer.videoGravity == .resizeAspect)
        #expect(view.transform == .identity)

        view.apply(VideoCanvasDisplaySettings(fitMethod: .fill))
        #expect(view.playerLayer.videoGravity == .resizeAspectFill)
        #expect(view.transform == .identity)

        view.apply(VideoCanvasDisplaySettings(fitMethod: .stretch))
        #expect(view.playerLayer.videoGravity == .resize)
        #expect(view.transform == .identity)

        view.apply(
            VideoCanvasDisplaySettings(
                fitMethod: .custom,
                linkedScale: 1.2,
                scaleX: 1.1,
                scaleY: 0.9,
                positionX: 12,
                positionY: -8
            )
        )
        #expect(view.playerLayer.videoGravity == .resizeAspect)
        #expect(view.transform != .identity)
        #expect(view.playerLayer.drawsAsynchronously)
        #expect(view.playerLayer.shouldRasterize == false)
    }
}
