import AVFoundation
import SwiftUI
import UIKit

struct LightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer
    var displaySettings: VideoCanvasDisplaySettings = .default
    var renderTargetRect: CGRect? = nil

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        let view = LightweightPlayerLayerView()
        view.playerLayer.player = player
        view.apply(displaySettings, renderTargetRect: renderTargetRect)
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.apply(displaySettings, renderTargetRect: renderTargetRect)
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }
}

final class LightweightPlayerLayerView: UIView {
    let playerLayer = AVPlayerLayer()
    private var renderTargetRect: CGRect?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        isOpaque = true
        isUserInteractionEnabled = false  // Let SwiftUI overlays (volume slider, play toggle) handle all touches
        backgroundColor = .black
        contentMode = .scaleAspectFit
        clipsToBounds = true
        layer.backgroundColor = UIColor.black.cgColor
        layer.masksToBounds = true
        playerLayer.backgroundColor = UIColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        playerLayer.isOpaque = true
        playerLayer.needsDisplayOnBoundsChange = false
        playerLayer.drawsAsynchronously = true
        playerLayer.allowsEdgeAntialiasing = false
        playerLayer.shouldRasterize = false
        playerLayer.contentsScale = UIScreen.main.scale
        playerLayer.rasterizationScale = UIScreen.main.scale
        playerLayer.minificationFilter = .linear
        playerLayer.magnificationFilter = .linear
        playerLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.addSublayer(playerLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePlayerLayerGeometry()
    }

    private var lastAppliedDisplaySettings: VideoCanvasDisplaySettings?
    private var lastAppliedRenderTargetRect: CGRect?
    private var lastAppliedBounds: CGRect = .null

    func apply(_ displaySettings: VideoCanvasDisplaySettings, renderTargetRect: CGRect? = nil) {
        // updateUIView re-invokes this on every unrelated SwiftUI pass (playback
        // ticks included); skip the CATransaction when nothing it reads changed.
        let standardizedTarget = renderTargetRect?.standardized
        if displaySettings == lastAppliedDisplaySettings,
           standardizedTarget == lastAppliedRenderTargetRect,
           bounds == lastAppliedBounds {
            return
        }
        lastAppliedDisplaySettings = displaySettings
        lastAppliedRenderTargetRect = standardizedTarget
        lastAppliedBounds = bounds
        self.renderTargetRect = standardizedTarget
        transform = .identity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        updatePlayerLayerGeometry()
        playerLayer.videoGravity = Self.videoGravity(for: displaySettings.fitMethod)
        switch displaySettings.fitMethod {
        case .fit, .actual, .stretch:
            playerLayer.setAffineTransform(.identity)
        case .fill, .custom:
            let scaleX = displaySettings.effectiveScaleX
            let scaleY = displaySettings.effectiveScaleY
            let position = displaySettings.effectivePosition
            playerLayer.setAffineTransform(CGAffineTransform(
                translationX: position.x,
                y: position.y
            )
            .scaledBy(x: scaleX, y: scaleY))
        }
    }

    private func updatePlayerLayerGeometry() {
        let targetRect = resolvedRenderTargetRect
        playerLayer.bounds = CGRect(origin: .zero, size: targetRect.size)
        playerLayer.position = CGPoint(x: targetRect.midX, y: targetRect.midY)
    }

    private var resolvedRenderTargetRect: CGRect {
        guard let renderTargetRect,
              renderTargetRect.width.isFinite,
              renderTargetRect.height.isFinite,
              renderTargetRect.width > 0,
              renderTargetRect.height > 0 else {
            return bounds
        }
        return renderTargetRect
    }

    static func videoGravity(for fitMethod: VideoCanvasFitMethod) -> AVLayerVideoGravity {
        switch fitMethod {
        case .fit, .actual, .custom:
            return .resizeAspect
        case .fill:
            return .resizeAspectFill
        case .stretch:
            return .resize
        }
    }
}
