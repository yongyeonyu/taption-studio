import AVFoundation
import AVKit
import SwiftUI
import UIKit

struct SystemVideoPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> SystemVideoPlayerHostingController {
        let controller = SystemVideoPlayerHostingController()
        controller.configure(player: player)
        return controller
    }

    func updateUIViewController(_ controller: SystemVideoPlayerHostingController, context: Context) {
        if controller.player !== player {
            controller.configure(player: player)
        }
    }

    static func dismantleUIViewController(_ controller: SystemVideoPlayerHostingController, coordinator: ()) {
        controller.player = nil
    }
}

final class SystemVideoPlayerHostingController: AVPlayerViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        applyTaptionConfiguration()
    }

    func configure(player: AVPlayer) {
        self.player = player
        applyTaptionConfiguration()
    }

    private func applyTaptionConfiguration() {
        // AV1 direct playback stays on the original AVAsset, but rendering should
        // use AVKit's system surface instead of Taption's lightweight layer path.
        showsPlaybackControls = false
        videoGravity = .resizeAspect
        allowsPictureInPicturePlayback = false
        canStartPictureInPictureAutomaticallyFromInline = false
        view.backgroundColor = .black
        view.isOpaque = true
        view.isUserInteractionEnabled = false
    }
}

struct LightweightVideoPlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LightweightPlayerLayerView {
        let view = LightweightPlayerLayerView()
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: LightweightPlayerLayerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    static func dismantleUIView(_ uiView: LightweightPlayerLayerView, coordinator: ()) {
        uiView.playerLayer.player = nil
    }
}

final class LightweightPlayerLayerView: UIView {
    override class var layerClass: AnyClass {
        AVPlayerLayer.self
    }

    var playerLayer: AVPlayerLayer {
        layer as! AVPlayerLayer
    }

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
        playerLayer.backgroundColor = UIColor.black.cgColor
        playerLayer.videoGravity = .resizeAspect
        playerLayer.needsDisplayOnBoundsChange = false
        playerLayer.drawsAsynchronously = true
        playerLayer.minificationFilter = .linear
        playerLayer.magnificationFilter = .linear
    }
}
