import Combine
import CoreGraphics

/// SPDSLD1205: the playback speed chosen on the transport's speed slider, and
/// whether that slider is showing. Both live for the app session only: a fresh
/// launch starts at 1x with the slider hidden. `VideoPlaybackUXController`
/// applies the rate to the player; the slider reads and changes it here.
final class PlaybackRateStore: ObservableObject {
    static let shared = PlaybackRateStore()

    @Published private(set) var rate: Float = PlaybackSpeedSliderPolicy.normalRate
    /// Holding Play for a second shows or hides the slider.
    @Published private(set) var isSliderPresented = false

    init() {}

    func toggleSlider() {
        isSliderPresented.toggle()
    }

    func hideSlider() {
        guard isSliderPresented else { return }
        isSliderPresented = false
    }

    /// Stores the nearest supported stop.
    func setRate(_ newRate: Float) {
        let snapped = PlaybackSpeedSliderPolicy.snapped(newRate)
        guard rate != snapped else { return }
        rate = snapped
    }

    func resetToNormal() {
        setRate(PlaybackSpeedSliderPolicy.normalRate)
    }
}

extension PlaybackRateStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \PlaybackRateStore.rate,
            \PlaybackRateStore._rate,
            \PlaybackRateStore.isSliderPresented,
            \PlaybackRateStore._isSliderPresented
        ]
    }
}
