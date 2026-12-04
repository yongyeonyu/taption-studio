import Combine
import Foundation

/// Publication channel for the trackpad modes that reshape the playhead grips
/// and present the fast-search speed guide.
///
/// IMPORTANT!! This is NOT a second copy of either gesture's state. Each flag
/// has exactly ONE writer and no logic of its own:
/// - `isShuttling`  ← `TrackpadShuttleController.begin()`/`end()`
/// - `isPreciseScrubbing` ← the trackpad view's existing
///   `onPlayheadMovementModeChanged` callback, which is itself published from
///   the touch surface's single `setPlayheadMovementModeActive`.
/// - `isFastSearchTailHeld` ← the touch surface's package-owned fast-search
///   engagement/finish transition; pending double taps never publish it.
/// The rendered shape is then derived once by `PlayheadKnobShapePolicy`, so the
/// two modes can never disagree about what the knob looks like.
/// `TrackpadShuttleAudioAndKnobShapeTests` pins the single-writer rule against
/// the source.
///
/// It exists because both gestures live in the touch widget's view subtree
/// while the knob they reshape lives in the timeline overlay subtree. Threading
/// two Bools through the whole editor prop chain for flags that change twice per
/// gesture would touch far more files than it is worth.
///
/// Shape state publishes on engage/release. The rate label publishes only when
/// the finger crosses a 0.5x speed band (plus release), never on display-link
/// ticks, so it stays outside the 240 Hz frame-advance path. Same shape as
/// `NLEClipCutBoundaryDeleteArmingStore`.
@MainActor
final class TimelinePlayheadKnobModeStore: ObservableObject {
    static let shared = TimelinePlayheadKnobModeStore()

    @Published private(set) var playbackSearchMode: PlaybackSearchMode = .normal
    /// Holding Play for a second shows the fast/precise buttons (PLAYRT1129).
    @Published private(set) var isSearchModePickerPresented = false
    @Published private(set) var isShuttling = false
    @Published private(set) var shuttleRate: Double = 0
    @Published private(set) var isPreciseScrubbing = false
    @Published private(set) var isFastSearchTailHeld = false
    @Published private(set) var preciseScrubRate: CGFloat =
        TrackpadPreciseScrubRatePolicy.initialRate

    private init() {}

    func toggleSearchModePicker() {
        isSearchModePickerPresented.toggle()
    }

    /// Picking the lit button again returns to normal search.
    func pickSearchMode(_ mode: PlaybackSearchMode) {
        setPlaybackSearchMode(playbackSearchMode == mode ? .normal : mode)
    }

    func setPlaybackSearchMode(_ mode: PlaybackSearchMode) {
        if mode == .normal, isSearchModePickerPresented {
            isSearchModePickerPresented = false
        }
        guard playbackSearchMode != mode else { return }
        playbackSearchMode = mode
    }

    @discardableResult
    func applyTouchWidgetFastSearchGesture() -> PlaybackSearchMode {
        let destination = playbackSearchMode.touchWidgetFastSearchDestination
        setPlaybackSearchMode(destination)
        return destination
    }

    func setShuttling(_ isShuttling: Bool) {
        if !isShuttling, shuttleRate != 0 {
            shuttleRate = 0
        }
        guard self.isShuttling != isShuttling else { return }
        self.isShuttling = isShuttling
    }

    func setShuttleRate(_ rate: Double) {
        let resolvedRate = isShuttling && rate.isFinite ? rate : 0
        guard shuttleRate != resolvedRate else { return }
        shuttleRate = resolvedRate
    }

    func setFastSearchTailHeld(_ isHeld: Bool) {
        guard isFastSearchTailHeld != isHeld else { return }
        isFastSearchTailHeld = isHeld
    }

    func setPreciseScrubbing(_ isPreciseScrubbing: Bool) {
        let restingRate = resolvedPreciseScrubRate
        if preciseScrubRate != restingRate {
            preciseScrubRate = restingRate
        }
        guard self.isPreciseScrubbing != isPreciseScrubbing else { return }
        self.isPreciseScrubbing = isPreciseScrubbing
    }

    func setPreciseScrubRate(_ rate: CGFloat) {
        let resolvedRate = isPreciseScrubbing && rate.isFinite
            ? max(
                TrackpadPreciseScrubRatePolicy.rates.first
                    ?? TrackpadPreciseScrubRatePolicy.initialRate,
                min(1, rate)
            )
            : resolvedPreciseScrubRate
        guard preciseScrubRate != resolvedRate else { return }
        preciseScrubRate = resolvedRate
    }

    /// The single resolved shape every renderer must use.
    var knobShape: PlayheadKnobShape {
        PlayheadKnobShapePolicy.shape(
            selectedMode: playbackSearchMode,
            isShuttling: isShuttling,
            isPreciseScrubbing: isPreciseScrubbing,
            shuttleRate: shuttleRate,
            preciseScrubRate: preciseScrubRate
        )
    }

    /// Persistent fast/precise modes keep their visual identity after the
    /// gesture ends, while the live rate remains the sole input during motion.
    var renderedShuttleRate: Double {
        if isShuttling, abs(shuttleRate) >= 1 { return shuttleRate }
        return playbackSearchMode == .fast ? 6 : shuttleRate
    }

    var renderedPreciseScrubRate: CGFloat {
        playbackSearchMode == .precise
            ? TrackpadPreciseScrubRatePolicy.selectedModeRate
            : preciseScrubRate
    }

    private var resolvedPreciseScrubRate: CGFloat {
        playbackSearchMode == .precise
            ? TrackpadPreciseScrubRatePolicy.selectedModeRate
            : TrackpadPreciseScrubRatePolicy.initialRate
    }
}

extension TimelinePlayheadKnobModeStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \TimelinePlayheadKnobModeStore.playbackSearchMode,
            \TimelinePlayheadKnobModeStore._playbackSearchMode,
            \TimelinePlayheadKnobModeStore.isSearchModePickerPresented,
            \TimelinePlayheadKnobModeStore._isSearchModePickerPresented,
            \TimelinePlayheadKnobModeStore.isShuttling,
            \TimelinePlayheadKnobModeStore._isShuttling,
            \TimelinePlayheadKnobModeStore.shuttleRate,
            \TimelinePlayheadKnobModeStore._shuttleRate,
            \TimelinePlayheadKnobModeStore.isPreciseScrubbing,
            \TimelinePlayheadKnobModeStore._isPreciseScrubbing,
            \TimelinePlayheadKnobModeStore.isFastSearchTailHeld,
            \TimelinePlayheadKnobModeStore._isFastSearchTailHeld,
            \TimelinePlayheadKnobModeStore.preciseScrubRate,
            \TimelinePlayheadKnobModeStore._preciseScrubRate
        ]
    }
}
