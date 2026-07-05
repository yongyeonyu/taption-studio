import AVFoundation
import SwiftUI
import UIKit

struct LightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer
    var displaySettings: VideoCanvasDisplaySettings = .default

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()
        let view = LightweightPlayerLayerView()
        view.playerLayer.player = player
        view.apply(displaySettings)
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
        uiView.apply(displaySettings)
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }
}

final class LightweightPlayerLayerView: UIView {
    let playerLayer = AVPlayerLayer()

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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.bounds = bounds
        playerLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    func apply(_ displaySettings: VideoCanvasDisplaySettings) {
        transform = .identity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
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
