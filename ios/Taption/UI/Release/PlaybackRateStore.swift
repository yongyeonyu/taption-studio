import Combine
import CoreGraphics

/// PLAYRT1129: the playback rate chosen with the transport's faster/slower
/// buttons. It lives for the app session only: a fresh launch starts at 1x,
/// like the playback search mode. `VideoPlaybackUXController` applies it to
/// the player; the transport and trackpad read and change it here.
final class PlaybackRateStore: ObservableObject {
    static let shared = PlaybackRateStore()

    @Published private(set) var rate: Float = PlaybackRatePolicy.normalRate
    @Published private(set) var isSliding = false
    private var slideAnchorRate: Float?

    init() {}

    var direction: PlaybackRateDirection? {
        PlaybackRatePolicy.direction(of: rate)
    }

    func tap(_ direction: PlaybackRateDirection) {
        setRate(PlaybackRatePolicy.rateAfterTapping(direction, current: rate))
    }

    func beginSlide() {
        slideAnchorRate = rate
        isSliding = true
    }

    func updateSlide(translation: CGFloat) {
        guard let slideAnchorRate else { return }
        setRate(PlaybackRatePolicy.rate(afterSliding: translation, from: slideAnchorRate))
    }

    func endSlide(translation: CGFloat) {
        updateSlide(translation: translation)
        slideAnchorRate = nil
        isSliding = false
    }

    func resetToNormal() {
        slideAnchorRate = nil
        isSliding = false
        setRate(PlaybackRatePolicy.normalRate)
    }

    private func setRate(_ newRate: Float) {
        guard rate != newRate else { return }
        rate = newRate
    }
}
