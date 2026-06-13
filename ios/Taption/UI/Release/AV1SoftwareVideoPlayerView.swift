import SwiftUI
import SwiftVLC

struct AV1SoftwareVideoPlayerView: View {
    let player: SwiftVLC.Player

    var body: some View {
        SwiftVLC.VideoView(player)
            .background(Color.black)
            .clipped()
            .allowsHitTesting(false)
    }
}
