import AVFoundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct LightweightVideoPlayerViewTests {
    @Test func playerLayerUsesHardwareCompositedPreviewTuning() {
        let view = LightweightPlayerLayerView()
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 180)
        view.layoutIfNeeded()

        #expect(view.isOpaque)
        #expect(view.clipsToBounds)
        #expect(view.layer.masksToBounds)
        #expect(view.transform == .identity)
        #expect(view.layer !== view.playerLayer)
        #expect(view.playerLayer.superlayer === view.layer)
        #expect(view.playerLayer.bounds == view.bounds)
        #expect(view.playerLayer.position == CGPoint(x: view.bounds.midX, y: view.bounds.midY))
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
        #expect(view.playerLayer.affineTransform() == .identity)

        view.apply(VideoCanvasDisplaySettings(fitMethod: .fill))
        #expect(view.playerLayer.videoGravity == .resizeAspectFill)
        #expect(view.transform == .identity)
        #expect(view.playerLayer.affineTransform() == .identity)

        view.apply(VideoCanvasDisplaySettings(fitMethod: .stretch))
        #expect(view.playerLayer.videoGravity == .resize)
        #expect(view.transform == .identity)
        #expect(view.playerLayer.affineTransform() == .identity)

        view.apply(
            VideoCanvasDisplaySettings(
                fitMethod: .custom,
                linkedScale: 1.2,
                scaleX: 1.1,
                scaleY: 0.9,
                positionX: 0.0625,
                positionY: -0.0625
            )
        )
        #expect(view.playerLayer.videoGravity == .resizeAspect)
        #expect(view.transform == .identity)
        #expect(view.playerLayer.affineTransform() != .identity)
        #expect(view.playerLayer.drawsAsynchronously)
        #expect(view.playerLayer.shouldRasterize == false)
    }

    @Test func customCanvasAdjustmentMovesPlayerLayerWithoutMovingContainerView() {
        let view = LightweightPlayerLayerView()
        view.frame = CGRect(x: 24, y: 40, width: 320, height: 180)
        view.layoutIfNeeded()
        let originalFrame = view.frame
        let originalBounds = view.bounds
        let originalCenter = view.center

        view.apply(
            VideoCanvasDisplaySettings(
                fitMethod: .custom,
                linkedScale: 1.2,
                scaleX: 1.1,
                scaleY: 0.9,
                positionX: 0.0625,
                positionY: -0.0625
            )
        )

        #expect(view.frame == originalFrame)
        #expect(view.bounds == originalBounds)
        #expect(view.center == originalCenter)
        #expect(view.transform == .identity)
        #expect(
            view.playerLayer.affineTransform()
                == CGAffineTransform(translationX: 20, y: -11.25)
                    .scaledBy(x: 1.32, y: 1.08)
        )
    }

    @Test func renderTargetRectMovesPlayerLayerInsideStableHostView() {
        let view = LightweightPlayerLayerView()
        view.frame = CGRect(x: 24, y: 40, width: 320, height: 240)
        view.layoutIfNeeded()
        let originalFrame = view.frame
        let targetRect = CGRect(x: -80, y: 10, width: 480, height: 220)

        view.apply(VideoCanvasDisplaySettings(fitMethod: .stretch), renderTargetRect: targetRect)

        #expect(view.frame == originalFrame)
        #expect(view.bounds == CGRect(x: 0, y: 0, width: 320, height: 240))
        #expect(view.transform == .identity)
        #expect(view.playerLayer.bounds == CGRect(origin: .zero, size: targetRect.size))
        #expect(view.playerLayer.position == CGPoint(x: targetRect.midX, y: targetRect.midY))
        #expect(view.playerLayer.videoGravity == .resize)
        #expect(view.playerLayer.affineTransform() == .identity)
    }

    @Test func retainedCanvasPreviewAppliesBeforeTheInputCallbackReturns() {
        let store = LightweightPlayerLayerViewStore()
        let player = AVPlayer()
        let view = store.acquire(for: player)
        defer { store.release(view) }
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        view.layoutIfNeeded()
        let targetRect = CGRect(x: 14.1, y: 22.4, width: 144, height: 81)

        let applied = store.applyRetainedCanvasPreview(
            displaySettings: VideoCanvasDisplaySettings(fitMethod: .stretch),
            renderTargetRect: targetRect
        )

        #expect(applied)
        #expect(view.playerLayer.bounds == CGRect(origin: .zero, size: targetRect.size))
        #expect(view.playerLayer.position == CGPoint(x: targetRect.midX, y: targetRect.midY))
    }

    /// LAYJMP1127: returning from edit mode, the outgoing edit host may update
    /// the shared surface after the main host mounted it. The main host's
    /// render rect must win, so the video fills the main player at once.
    @Test func lateUpdateFromOutgoingHostDoesNotOverrideIncomingHost() {
        let store = LightweightPlayerLayerViewStore()
        let player = AVPlayer()
        let settings = VideoCanvasDisplaySettings.default
        let editHost = NSObject()
        let mainHost = NSObject()
        let editRect = CGRect(x: 0, y: 0, width: 196, height: 347)
        let mainRect = CGRect(x: 192, y: 0, width: 247, height: 438)

        let view = store.acquire(for: player, host: editHost)
        store.update(view, from: editHost, player: player, displaySettings: settings, renderTargetRect: editRect)
        #expect(view.playerLayer.bounds.size == editRect.size)

        let mainView = store.acquire(for: player, host: mainHost)
        #expect(mainView === view)
        store.update(view, from: mainHost, player: player, displaySettings: settings, renderTargetRect: mainRect)
        store.update(view, from: editHost, player: player, displaySettings: settings, renderTargetRect: editRect)
        store.release(view, host: editHost)

        #expect(view.playerLayer.bounds == CGRect(origin: .zero, size: mainRect.size))
        #expect(view.playerLayer.position == CGPoint(x: mainRect.midX, y: mainRect.midY))
        store.release(view, host: mainHost)
    }

    /// If the newest host leaves first, the remaining host's last request is
    /// applied right away instead of waiting for its next update.
    @Test func releasingTheOwnerAppliesTheRemainingHostsLastRequest() {
        let store = LightweightPlayerLayerViewStore()
        let player = AVPlayer()
        let settings = VideoCanvasDisplaySettings.default
        let mainHost = NSObject()
        let editHost = NSObject()
        let mainRect = CGRect(x: 192, y: 0, width: 247, height: 438)
        let editRect = CGRect(x: 0, y: 0, width: 196, height: 347)

        let view = store.acquire(for: player, host: mainHost)
        store.update(view, from: mainHost, player: player, displaySettings: settings, renderTargetRect: mainRect)
        _ = store.acquire(for: player, host: editHost)
        store.update(view, from: editHost, player: player, displaySettings: settings, renderTargetRect: editRect)
        #expect(view.playerLayer.bounds.size == editRect.size)

        store.release(view, host: editHost)

        #expect(view.playerLayer.bounds == CGRect(origin: .zero, size: mainRect.size))
        #expect(view.playerLayer.position == CGPoint(x: mainRect.midX, y: mainRect.midY))
        store.release(view, host: mainHost)
    }

    @Test func retainedStillPreviewMovesWithoutMutatingThePlayerUntilFinish() throws {
        let store = LightweightPlayerLayerViewStore()
        let player = AVPlayer()
        let view = store.acquire(for: player)
        defer { store.release(view) }
        view.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
        view.layoutIfNeeded()
        let image = try #require(
            UIGraphicsImageRenderer(size: CGSize(width: 32, height: 18))
                .image { context in
                    UIColor.red.setFill()
                    context.cgContext.fill(CGRect(x: 0, y: 0, width: 32, height: 18))
                }
                .cgImage
        )
        view.installCanvasStillFrame(image, identity: "project:item:42")
        let committedPlayerFrame = view.playerLayer.frame
        let previewRect = CGRect(x: -24, y: 18, width: 400, height: 225)

        let applied = store.applyRetainedCanvasStillPreview(
            displaySettings: VideoCanvasDisplaySettings(
                fitMethod: .custom,
                linkedScale: 1.2,
                positionX: 0.05,
                positionY: -0.04
            ),
            renderTargetRect: previewRect
        )

        #expect(applied)
        #expect(view.playerLayer.frame == committedPlayerFrame)
        #expect(view.canvasStillLayer.bounds == CGRect(origin: .zero, size: previewRect.size))
        #expect(view.canvasStillLayer.position == CGPoint(x: previewRect.midX, y: previewRect.midY))
        let sample = try #require(store.canvasPreviewDiagnosticSamples.last)
        #expect(sample.directApplySucceeded)
        #expect(sample.surface == "still")
        #expect(sample.requestedRenderTargetRect == previewRect)

        let finalRect = CGRect(x: -12, y: 9, width: 360, height: 202.5)
        store.finishRetainedCanvasStillFrame(
            displaySettings: VideoCanvasDisplaySettings(fitMethod: .stretch),
            renderTargetRect: finalRect
        )

        #expect(!view.hasCanvasStillFrame)
        #expect(view.playerLayer.bounds == CGRect(origin: .zero, size: finalRect.size))
        #expect(view.playerLayer.position == CGPoint(x: finalRect.midX, y: finalRect.midY))
    }

    @Test func removingStillFrameClearsItsProjectIdentityAndPixels() throws {
        let view = LightweightPlayerLayerView()
        view.frame = CGRect(x: 0, y: 0, width: 160, height: 90)
        view.layoutIfNeeded()
        let image = try #require(
            UIGraphicsImageRenderer(size: CGSize(width: 16, height: 9))
                .image { context in
                    UIColor.blue.setFill()
                    context.cgContext.fill(CGRect(x: 0, y: 0, width: 16, height: 9))
                }
                .cgImage
        )

        view.installCanvasStillFrame(image, identity: "project-a:item-a:7")
        #expect(view.hasCanvasStillFrame)
        #expect(view.canvasStillFrameIdentity == "project-a:item-a:7")

        view.removeCanvasStillFrame()

        #expect(!view.hasCanvasStillFrame)
        #expect(view.canvasStillFrameIdentity == nil)
        #expect(view.canvasStillLayer.contents == nil)
        #expect(view.canvasStillLayer.isHidden)
    }

    @Test func retainedStillCaptureTimeoutIsBoundedAndFailOpenBySourceContract() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/LightweightVideoPlayerView.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains(
            "canvasStillCaptureTimeout: Duration = .milliseconds(750)"
        ))
        #expect(source.contains(
            "Task.sleep(for: Self.canvasStillCaptureTimeout)"
        ))
        #expect(source.contains("activeGenerator.cancelAllCGImageGeneration()"))
        #expect(source.contains("reason: \"capture_timeout\""))
        #expect(source.contains("onReady(false)"))
    }
}
