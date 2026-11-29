import AVFoundation
import Testing
@testable import Taption

/// PLAYRT1129: the chosen playback rate reaches the player, live and on the
/// next play, with speech pitch kept.
@MainActor
@Suite struct VideoPlaybackUXControllerRateTests {
    private func makeController(store: PlaybackRateStore) -> (VideoPlaybackUXController, AVPlayer) {
        let controller = VideoPlaybackUXController(rateStore: store)
        let player = controller.preparePlayer(
            for: AVMutableComposition(),
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )
        return (controller, player!)
    }

    @Test func storedRateIsTheDefaultRateOfANewPlayer() {
        let store = PlaybackRateStore()
        store.tap(.slower)
        let (_, player) = makeController(store: store)
        #expect(player.defaultRate == 0.5)
    }

    @Test func changingTheRateUpdatesThePlayerAtOnce() {
        let store = PlaybackRateStore()
        let (controller, player) = makeController(store: store)
        #expect(player.defaultRate == 1)
        store.tap(.faster)
        #expect(controller.playbackRate == 1.5)
        #expect(player.defaultRate == 1.5)
        store.tap(.faster)
        #expect(player.defaultRate == 1)
    }

    @Test func playerItemKeepsSpeechPitch() {
        let (_, player) = makeController(store: PlaybackRateStore())
        #expect(player.currentItem?.audioTimePitchAlgorithm == .timeDomain)
    }
}
