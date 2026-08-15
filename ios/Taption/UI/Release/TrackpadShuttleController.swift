import CoreGraphics
import Foundation
import QuartzCore
import TaptionCoreEngine

/// Gesture-scoped driver for the trackpad shuttle.
///
/// IMPORTANT!! No new timer type is introduced. This rides
/// `TimelineDragEdgeAutoScrollClock`, the repository's existing
/// begin/end-scoped display-link driver (the same one boundary/segment drags
/// already use), so the shuttle's tick has the same lifetime rules and the same
/// `dt` clamping as a shipped drag.
///
/// Deliberately NOT `TimelineRenderClock`. That clock only mounts its link from
/// an `isPlaying: true` caller, so driving the shuttle from it would require
/// claiming playback while the user is scrubbing — polluting exactly the
/// playback state the shuttle must not touch — and would add another instance
/// to the idle-tick population already under investigation. This driver is
/// parked whenever no finger is shuttling, which is the property that actually
/// matters for battery.
///
/// IMPORTANT!! The shuttle's project frame lives HERE, in a reference type, not
/// in SwiftUI `@State`. A per-tick `@State` write would re-evaluate this view's
/// body at display rate, which is exactly the cost the retained render spine
/// exists to avoid.
///
/// Wake/park pairing is observable: `activationCount == deactivationCount`
/// whenever `isActive` is false, and tests assert that.
@MainActor
final class TrackpadShuttleController {
    private let clock = TimelineDragEdgeAutoScrollClock()
    private var session = TouchWidgetTrackpadShuttleSession()
    private var onAdvance: ((Int) -> Void)?
    private var onDetent: (() -> Void)?

    /// Owner 668: the shuttle makes sound. Subordinate surface only — it never
    /// publishes a frame and never enters the playback state machine.
    private let audio: TrackpadShuttleAudioDriving?
    /// Last rate handed to `audio`, so a 240 Hz tick re-issues nothing.
    private var lastAudioRate: Double = 0

    init(audio: TrackpadShuttleAudioDriving? = TrackpadShuttleAudioPlayer.shared) {
        self.audio = audio
    }

    func configure(
        onAdvance: @escaping (Int) -> Void,
        onDetent: @escaping () -> Void
    ) {
        self.onAdvance = onAdvance
        self.onDetent = onDetent
        clock.configure { [weak self] deltaTime in
            self?.tick(deltaTime: deltaTime)
        }
    }

    /// Wakes the tick. Idempotent: a second begin on an already-active shuttle
    /// is not a second activation, so the wake/park counts stay paired.
    func begin(
        fromFrame: Int,
        fps: Double,
        totalFrames: Int,
        maximumRate: Double = Double(
            TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate
        )
    ) {
        let transition = session.begin(
            fromFrame: fromFrame,
            fps: fps,
            totalFrames: totalFrames,
            maximumRate: maximumRate
        )
        guard transition.didActivate else { return }
        lastAudioRate = 0
        // Single writer for the knob-shape publication. The controller already
        // owns `isActive`; this only mirrors that one transition outwards.
        TimelinePlayheadKnobModeStore.shared.setShuttling(true)
        clock.start()
    }

    func update(displacement: CGFloat) {
        let transition = session.update(displacement: displacement)
        guard session.isActive else { return }
        TimelinePlayheadKnobModeStore.shared.setShuttleRate(
            transition.rate
        )
        if let frame = transition.frameToPublish {
            onAdvance?(frame)
        }
        if transition.didCrossDetent {
            onDetent?()
        }
        // A speed step change is the only input event that can change the audio
        // rate, so this is the whole audio input path from the finger.
        synchronizeAudio()
    }

    /// Parks the tick and clears every scrap of velocity, then reports the
    /// exact frame the shuttle settled on. Idempotent for the same reason
    /// `begin` is.
    ///
    /// Returns the settle frame so the caller can commit it once, or `nil` when
    /// there was no active shuttle to end.
    @discardableResult
    func end() -> Int? {
        guard session.isActive else { return nil }
        // Order matters: park the link BEFORE clearing, so no tick can observe
        // a half-cleared state and publish one more frame after release.
        clock.stop()
        guard let transition = session.end() else { return nil }
        // Sound stops on the same event that stops the frame advance, before
        // the settle frame is handed back for the single release commit. The
        // picture never moved off the shuttle's frame, so the shipped
        // "stop + frame snap" needs no correction seek.
        audio?.endShuttleAudio()
        lastAudioRate = 0
        TimelinePlayheadKnobModeStore.shared.setShuttling(false)
        return transition.settledFrame
    }

    /// Current signed rate, for diagnostics and tests.
    var isActive: Bool { session.isActive }
    var activationCount: Int { session.activationCount }
    var deactivationCount: Int { session.deactivationCount }
    var displacement: CGFloat { session.displacement }
    var frame: Int { session.frame }
    var signedStep: Int { session.signedStep }
    var rate: Double { session.rate }

#if DEBUG
    func tickForTesting(deltaTime: TimeInterval) {
        tick(deltaTime: deltaTime)
    }
#endif

    private func tick(deltaTime: TimeInterval) {
        guard session.isActive else { return }
        let transition = session.tick(deltaTime: deltaTime)
        if let frame = transition.frameToPublish {
            onAdvance?(frame)
        }
        // When the package session reaches a timeline end its effective audio
        // rate becomes zero. The equality guard parks it once, not per tick.
        synchronizeAudio()
    }

    /// The shuttle's single audio decision point.
    ///
    /// Every caller re-derives the rate from the same displacement/frame the
    /// picture is using, and the equality guard means a 240 Hz tick that
    /// changes nothing costs one `Double` comparison.
    private func synchronizeAudio() {
        let effectiveRate = session.effectiveAudioRate
        guard effectiveRate != lastAudioRate else { return }
        lastAudioRate = effectiveRate
        audio?.setShuttleAudio(
            rate: effectiveRate,
            frame: session.frame,
            fps: session.fps
        )
    }
}

/// Emits one haptic tick per crossed frame boundary during the fixed-mapping
/// precise scrub.
///
/// Lives in a reference type for the same reason the shuttle frame does: the
/// precise-scrub callback runs on every input frame and must not add a SwiftUI
/// `@State` write to that path.
@MainActor
final class TrackpadFrameDetentEmitter {
    private var session = TouchWidgetTrackpadFrameDetentSession()
    private(set) var emittedTickCount = 0
    private var isHapticsEnabled = true
    private let haptics: HapticFeedbackProviding

    init(haptics: HapticFeedbackProviding = EditorHaptics.sharedProvider) {
        self.haptics = haptics
    }

    func begin(atFrame frame: Int) {
        session.begin(atFrame: frame)
        emittedTickCount = 0
    }

    func setHapticsEnabled(_ enabled: Bool) {
        isHapticsEnabled = enabled
    }

    /// Fires detents for the boundaries crossed since the previous published
    /// frame. Returns the number of physical ticks emitted.
    @discardableResult
    func note(frame: Int) -> Int {
        let ticks = session.note(frame: frame).hapticTickCount
        guard isHapticsEnabled, ticks > 0 else { return 0 }
        for _ in 0..<ticks {
            haptics.triggerLightFeedback()
        }
        emittedTickCount += ticks
        return ticks
    }

    func end() {
        session.end()
    }
}

/// One medium haptic when a canonical touch-widget navigation crosses any
/// subtitle or clip edge. The immutable sorted index is built outside the
/// gesture; each input-frame callback performs only package binary searches.
@MainActor
final class TrackpadSegmentBoundaryHapticEmitter {
    private var session = TouchWidgetTrackpadBoundarySession()
    private var isHapticsEnabled = true
    private let haptics: HapticFeedbackProviding

    private(set) var emittedTickCount = 0
    private(set) var latestCrossing: TouchWidgetSegmentBoundaryCrossing = []

    init(haptics: HapticFeedbackProviding = EditorHaptics.sharedProvider) {
        self.haptics = haptics
    }

    func begin(
        atFrame frame: Int,
        index: TouchWidgetSegmentBoundaryIndex,
        hapticsEnabled: Bool
    ) {
        session.begin(atFrame: frame, index: index)
        isHapticsEnabled = hapticsEnabled
        emittedTickCount = 0
        latestCrossing = []
    }

    @discardableResult
    func note(frame: Int) -> TouchWidgetSegmentBoundaryCrossing {
        let crossing = session.note(frame: frame)
        latestCrossing = crossing
        guard isHapticsEnabled, !crossing.isEmpty else { return crossing }
        // A frame shared by subtitle and clip edges is one physical crossing,
        // so emit one unambiguous tick instead of two overlapping impacts.
        haptics.triggerMediumFeedback()
        emittedTickCount += 1
        return crossing
    }

    func end() {
        session.end()
        latestCrossing = []
    }
}
