import AVFoundation
import Testing
@testable import Taption

/// SPDSLD1205: the speed chosen on the slider reaches the player, live and on
/// the next play, with speech pitch kept.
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

    @Test func storedSpeedIsTheDefaultRateOfANewPlayer() {
        let store = PlaybackRateStore()
        store.setRate(0.5)
        let (_, player) = makeController(store: store)
        #expect(player.defaultRate == 0.5)
    }

    @Test func changingTheSpeedUpdatesThePlayerAtOnce() {
        let store = PlaybackRateStore()
        let (controller, player) = makeController(store: store)
        #expect(player.defaultRate == 1)
        store.setRate(1.5)
        #expect(controller.playbackRate == 1.5)
        #expect(player.defaultRate == 1.5)
        store.resetToNormal()
        #expect(player.defaultRate == 1)
    }

    /// The default algorithm (time-domain) only covers 0.5x to 2x.
    @Test func playerItemKeepsSpeechPitchOverTheWholeRange() {
        let (_, player) = makeController(store: PlaybackRateStore())
        #expect(player.currentItem?.audioTimePitchAlgorithm == .spectral)
    }
}
