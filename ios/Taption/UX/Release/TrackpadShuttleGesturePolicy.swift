import CoreGraphics
import Foundation

/// Owner 07-29 (Q1/Q2/Q3/Q6/Q7): the touch widget's blank face gets a
/// broadcast-style SHUTTLE — displacement from the engagement anchor selects a
/// playback SPEED, not a position, so a finger parked off-centre keeps moving
/// the timeline at that speed for as long as it is held.
///
/// Entry is `double tap -> keep the finger down -> drag horizontally`. That
/// sequence is the only genuinely free single-finger slot on this surface: the
/// second touch-DOWN already fires `onDoubleTap` (seek) and then latches
/// `SuppressedTouchSequence.doubleTap`, after which every move/end event is
/// currently discarded. The seek is untouched; only the discarded tail is
/// claimed here.
///
/// IMPORTANT!! The step ladder is the owner's decision. It is deliberately
/// STEPPED rather than continuous so the user can name the speed they are in,
/// and every step boundary is a detent the caller turns into one haptic tick.
nonisolated enum TrackpadShuttleGesturePolicy {
    /// Owner-confirmed ladder. Index 0 of `speedSteps` is the FIRST moving
    /// step; "stopped" is represented by `step == 0` and is not in this array.
    ///
    /// Owner 668, after using the 8x ladder on device: top speed is 10x.
    /// (07-29 shipped 8x → briefly 32x → final 10x.)
    ///
    /// Why 0.25/0.5/1/2/5/10 and not 0.25/0.5/1/2/4/10:
    /// - The BAND COUNT is unchanged at 6, which is the load-bearing property:
    ///   `stepBandWidth` is unchanged too, so maximum speed is still reached at
    ///   24 + 5 * 26 = 154pt. The owner's constraint — "최고속 도달 거리가
    ///   지금보다 멀어지면 안 된다" — is met exactly, not approximately. A
    ///   seven-band ladder would have pushed that reach to 180pt.
    /// - 10 is not a power of two, so one ratio in the ladder must be 2.5x
    ///   whichever way it is arranged. Putting it at 2 → 5 leaves the TOP step
    ///   a clean 2x (5 → 10), where the finger has the least discrimination and
    ///   a large jump reads as "확 튄다". `...2/4/10` instead puts the 2.5x jump
    ///   at the fast end, which is the worse place for it.
    /// - 5 is also within 12% of the geometric midpoint of 2 and 10 (√20 ≈
    ///   4.47), so the ladder stays close to evenly spaced in log-speed, which
    ///   is what a stepped shuttle actually needs to feel regular.
    static let speedSteps: [Double] = [0.25, 0.5, 1, 2, 5, 10]

    static var maximumRate: Double { speedSteps.last ?? 1 }

    /// Travel required before the shuttle engages at all.
    ///
    /// The whole risk of this entry point is that a double-tap seek — the
    /// gesture the owner uses most on this surface — ends with the finger
    /// drifting a millimetre or two before it lifts. Below this the sequence
    /// stays exactly what it shipped as: a seek and nothing else.
    ///
    /// Derived, not invented: it is exactly the double-tap recognizer's own
    /// positional tolerance. Any drift small enough for the recognizer to have
    /// accepted as "the same spot" is by definition too small to mean "shuttle",
    /// so this bar can never be crossed by a slip the seek itself tolerated.
    /// It also lands far above the surface's 4.5pt pan-intent bar and its 12pt
    /// playhead-hold dead zone, which arbitrate between gestures the user
    /// already meant to start.
    static let engagementDeadZone: CGFloat =
        TimelineTrackpadGesturePolicy.doubleTapMaximumDistance

    /// Width of one speed band past the dead zone. 24 + 5 * 26 = 154pt reaches
    /// maximum rate, which is well inside the half-width of the narrowest
    /// shipped trackpad face, so top speed is reachable in both directions
    /// without running out of glass.
    ///
    /// IMPORTANT!! This is unchanged by the 8x → 10x raise on purpose: the band
    /// COUNT was held at 6, so the travel to maximum speed is byte-identical to
    /// the ladder the owner validated on 668. Adding a band here would move that
    /// reach, which the owner explicitly ruled out.
    static let stepBandWidth: CGFloat = 26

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
