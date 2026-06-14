import SwiftUI
import UIKit
import SwiftVLC

struct AV1SoftwareVideoPlayerRepresentable: UIViewRepresentable {
    let player: SwiftVLC.Player

    func makeUIView(context: Context) -> UIView {
        return player.persistentVideoView
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // No-op to prevent redraw/rebind context recreation overhead
    }
}

struct AV1SoftwareVideoPlayerView: View {
    let player: SwiftVLC.Player

    var body: some View {
        AV1SoftwareVideoPlayerRepresentable(player: player)
            .background(Color.black)
            .clipped()
            .allowsHitTesting(false)
    }
}
