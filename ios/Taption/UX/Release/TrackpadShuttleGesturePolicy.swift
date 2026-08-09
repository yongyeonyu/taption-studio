import CoreGraphics
import Foundation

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
    static let speedSteps: [Double] = [1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6]

    static var maximumRate: Double { speedSteps.last ?? 1 }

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
    static let engagementDeadZone: CGFloat =
        TimelineTrackpadGesturePolicy.doubleTapMaximumDistance

    /// Previous shipping band width, retained only as the explicit basis for
    /// the owner's 30% longer shuttle drag range.
    static let previousStepBandWidth: CGFloat = 16
    static let dragRangeScale: CGFloat = 1.30

    /// Width of one speed band past the unchanged double-tap dead zone.
    /// The selectable 1x...6x portion is exactly 30% longer than before while
    /// the marker/memo slip tolerance remains untouched.
    static let stepBandWidth: CGFloat = previousStepBandWidth * dragRangeScale

    /// Travel from the engagement bar to the top step. Pinned by test.
    static var maximumRateReachTravel: CGFloat {
        engagementDeadZone + CGFloat(max(0, speedSteps.count - 1)) * stepBandWidth
    }

    /// Largest per-tick frame advance the shuttle is allowed to publish.
    ///
    /// Fail-closed guard, not a feature: a starved main actor can hand the tick
    /// a multi-second `dt`. Advancing thousands of frames in one visible update
    /// would look like a teleport, so an implausible delta is clamped and the
    /// remainder is dropped rather than banked.
    static let maximumFrameAdvancePerTick = 240

    /// Whether the finger has travelled far enough to claim the discarded
    /// double-tap tail.
    static func isEngaged(displacement: CGFloat) -> Bool {
        guard displacement.isFinite else { return false }
        return abs(displacement) >= engagementDeadZone
    }

    /// Speed-ladder index for a displacement. `0` means stopped; `1...count`
    /// index into `speedSteps`.
    static func step(forDisplacement displacement: CGFloat) -> Int {
        guard isEngaged(displacement: displacement) else { return 0 }
        let travel = abs(displacement) - engagementDeadZone
        let band = max(1, stepBandWidth)
        let index = Int(floor(travel / band)) + 1
        return min(index, speedSteps.count)
    }

    /// Direction-carrying ladder index, so that reversing across the dead zone
    /// (`-1 -> +1`) is a detent even though both sides sit on step 1.
    static func signedStep(forDisplacement displacement: CGFloat) -> Int {
        let magnitude = step(forDisplacement: displacement)
        guard magnitude > 0 else { return 0 }
        return displacement < 0 ? -magnitude : magnitude
    }

    /// Signed playback rate for a displacement. Positive is forward.
    static func rate(forDisplacement displacement: CGFloat) -> Double {
        let step = step(forDisplacement: displacement)
        guard step > 0 else { return 0 }
        let magnitude = speedSteps[step - 1]
        return displacement < 0 ? -magnitude : magnitude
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
        guard rate.isFinite, rate != 0,
              fps.isFinite, fps > 0,
              deltaTime.isFinite, deltaTime > 0,
              accumulator.isFinite else {
            // Fail closed: an unusable sample advances nothing and keeps the
            // carry it already had (or drops a poisoned one).
            return (0, accumulator.isFinite ? accumulator : 0)
        }
        let total = accumulator + rate * fps * deltaTime
        let whole = total < 0 ? total.rounded(.up) : total.rounded(.down)
        let clampedWhole = max(
            Double(-maximumFrameAdvancePerTick),
            min(Double(maximumFrameAdvancePerTick), whole)
        )
        let frames = Int(clampedWhole)
        // A clamped tick drops its overflow instead of banking it, so a single
        // stall can never be paid back as a burst on the next tick.
        let carry = clampedWhole == whole ? total - whole : 0
        return (frames, carry)
    }

    /// Project frame after one shuttle tick, clamped into the timeline.
    static func advancedFrame(
        currentFrame: Int,
        frameAdvance: Int,
        totalFrames: Int
    ) -> Int {
        let lastFrame = max(0, max(1, totalFrames) - 1)
        return max(0, min(lastFrame, currentFrame + frameAdvance))
    }

    /// One detent whenever the SIGNED speed step changes, including the
    /// stopped -> first-step engagement and every direction reversal.
    static func crossesDetent(previousSignedStep: Int, currentSignedStep: Int) -> Bool {
        previousSignedStep != currentSignedStep
    }
}
