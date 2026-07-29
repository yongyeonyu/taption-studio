import Combine
import Foundation

/// Publication channel for the two trackpad modes that reshape the red playhead
/// grip: the shuttle and the precise scrub.
///
/// IMPORTANT!! This is NOT a second copy of either gesture's state. Each flag
/// has exactly ONE writer and no logic of its own:
/// - `isShuttling`  ← `TrackpadShuttleController.begin()`/`end()`
/// - `isPreciseScrubbing` ← the trackpad view's existing
///   `onPlayheadMovementModeChanged` callback, which is itself published from
///   the touch surface's single `setPlayheadMovementModeActive`.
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
/// Publishes twice per gesture (engage + release) — never per tick, never per
/// input frame — so it costs nothing against the 240 Hz budget. Same shape as
/// `NLEClipCutBoundaryDeleteArmingStore`.
@MainActor
final class TimelinePlayheadKnobModeStore: ObservableObject {
    static let shared = TimelinePlayheadKnobModeStore()

    @Published private(set) var isShuttling = false
    @Published private(set) var isPreciseScrubbing = false

    private init() {}

    func setShuttling(_ isShuttling: Bool) {
        guard self.isShuttling != isShuttling else { return }
        self.isShuttling = isShuttling
    }

    func setPreciseScrubbing(_ isPreciseScrubbing: Bool) {
        guard self.isPreciseScrubbing != isPreciseScrubbing else { return }
        self.isPreciseScrubbing = isPreciseScrubbing
    }

    /// The single resolved shape every renderer must use.
    var knobShape: PlayheadKnobShape {
        PlayheadKnobShapePolicy.shape(
            isShuttling: isShuttling,
            isPreciseScrubbing: isPreciseScrubbing
        )
    }
}
