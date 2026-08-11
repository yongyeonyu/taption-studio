import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Owner 07-29 (Q1/Q2/Q3/Q6/Q7): the touch widget's blank face gets a
/// broadcast-style SHUTTLE — displacement from the engagement anchor selects a
/// playback SPEED, not a position, so a finger parked off-centre keeps moving
/// the timeline at that speed for as long as it is held.
///
/// Entry is `double tap -> keep the finger down -> drag horizontally`. That
/// sequence is the only genuinely free single-finger slot on this surface: the
/// second touch-DOWN latches `SuppressedTouchSequence.doubleTap`. A simple
/// release runs the transport I-button alignment; horizontal travel claims
/// that held tail for shuttle playback and suppresses the alignment action.
///
/// IMPORTANT!! The step ladder is the owner's decision. It is deliberately
/// STEPPED rather than continuous so the user can name the speed they are in,
/// and every step boundary is a detent the caller turns into one haptic tick.
nonisolated enum TrackpadShuttleGesturePolicy {
    /// Owner-confirmed ladder. Index 0 of `speedSteps` is the FIRST moving
    /// step; "stopped" is represented by `step == 0` and is not in this array.
    ///
    /// The first moving step is 1x and every following detent adds 0.5x up to
    /// the owner's current 6x ceiling. Reverse mirrors the same ladder.
    static let speedSteps = TouchWidgetTrackpadShuttlePolicy.speedSteps

    static var maximumRate: Double {
        TouchWidgetTrackpadShuttlePolicy.maximumRate
    }

    /// Travel required before the shuttle engages at all.
    ///
    /// The whole risk of this entry point is that a double-tap I action — the
    /// gesture the owner uses most on this surface — ends with the finger
    /// drifting a millimetre or two before it lifts. Below this the sequence
    /// stays a simple I-alignment action and nothing else.
    ///
    /// Derived, not invented: it is exactly the double-tap recognizer's own
    /// positional tolerance. Any drift small enough for the recognizer to have
    /// accepted as "the same spot" is by definition too small to mean "shuttle",
    /// so this bar can never be crossed by a slip the tap itself tolerated.
    /// It also lands far above the surface's 4.5pt pan-intent bar and its 12pt
    /// playhead-hold dead zone, which arbitrate between gestures the user
    /// already meant to start.
    static let engagementDeadZone =
        TouchWidgetTrackpadShuttlePolicy.engagementDeadZone

    /// Previous shipping band width, retained only as the explicit basis for
    /// the owner's 30% longer shuttle drag range.
    static let previousStepBandWidth =
        TouchWidgetTrackpadShuttlePolicy.previousStepBandWidth
    static let dragRangeScale = TouchWidgetTrackpadShuttlePolicy.dragRangeScale

    /// Width of one speed band past the unchanged double-tap dead zone.
    /// The selectable 1x...6x portion is exactly 30% longer than before while
    /// the marker/memo slip tolerance remains untouched.
    static let stepBandWidth = TouchWidgetTrackpadShuttlePolicy.stepBandWidth

    /// Travel from the engagement bar to the top step. Pinned by test.
    static var maximumRateReachTravel: CGFloat {
        TouchWidgetTrackpadShuttlePolicy.maximumRateReachTravel
    }

    /// Largest per-tick frame advance the shuttle is allowed to publish.
    ///
    /// Fail-closed guard, not a feature: a starved main actor can hand the tick
    /// a multi-second `dt`. Advancing thousands of frames in one visible update
    /// would look like a teleport, so an implausible delta is clamped and the
    /// remainder is dropped rather than banked.
    static let maximumFrameAdvancePerTick =
        TouchWidgetTrackpadShuttlePolicy.maximumFrameAdvancePerTick

    /// Whether the finger has travelled far enough to claim the discarded
    /// double-tap tail.
    static func isEngaged(displacement: CGFloat) -> Bool {
        TouchWidgetTrackpadShuttlePolicy.isEngaged(displacement: displacement)
    }

    /// Speed-ladder index for a displacement. `0` means stopped; `1...count`
    /// index into `speedSteps`.
    static func step(forDisplacement displacement: CGFloat) -> Int {
        TouchWidgetTrackpadShuttlePolicy.step(forDisplacement: displacement)
    }

    /// Direction-carrying ladder index, so that reversing across the dead zone
    /// (`-1 -> +1`) is a detent even though both sides sit on step 1.
    static func signedStep(forDisplacement displacement: CGFloat) -> Int {
        TouchWidgetTrackpadShuttlePolicy.signedStep(
            forDisplacement: displacement
        )
    }

    /// Signed playback rate for a displacement. Positive is forward.
    static func rate(forDisplacement displacement: CGFloat) -> Double {
        TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: displacement)
    }

    /// Whole frames to advance this tick plus the fractional remainder to carry.
    ///
    /// The remainder is carried so that a 0.25x shuttle really does advance one
    /// frame every four source frames instead of rounding to zero forever.
    static func frameAdvance(
        rate: Double,
        fps: Double,
        deltaTime: TimeInterval,
        accumulator: Double
    ) -> (frames: Int, accumulator: Double) {
        TouchWidgetTrackpadShuttlePolicy.frameAdvance(
            rate: rate,
            fps: fps,
            deltaTime: deltaTime,
            accumulator: accumulator
        )
    }

    /// Project frame after one shuttle tick, clamped into the timeline.
    static func advancedFrame(
        currentFrame: Int,
        frameAdvance: Int,
        totalFrames: Int
    ) -> Int {
        TouchWidgetTrackpadShuttlePolicy.advancedFrame(
            currentFrame: currentFrame,
            frameAdvance: frameAdvance,
            totalFrames: totalFrames
        )
    }

    /// One detent whenever the SIGNED speed step changes, including the
    /// stopped -> first-step engagement and every direction reversal.
    static func crossesDetent(previousSignedStep: Int, currentSignedStep: Int) -> Bool {
        TouchWidgetTrackpadShuttlePolicy.crossesDetent(
            previousSignedStep: previousSignedStep,
            currentSignedStep: currentSignedStep
        )
    }
}
