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
    /// Owner 07-30, after living with the 0.25/0.5/1/2/5/10 log-ish ladder:
    /// "속도 셔틀을 0.5 단위로 하자. 1 -> 1.5 -> 2.0 -> 2.5 -> 3 -> 3.5 -> 4.
    /// 그래서 4배까지만 하자. 역방향도 마찬가지." A linear 0.5-spaced ladder,
    /// top speed lowered to 4x, and — because the owner enumerated the whole
    /// ladder himself — the sub-1x steps (0.25/0.5) that used to precede 1x are
    /// GONE. The first moving step is now 1x, not a slow crawl below it.
    /// Reverse mirrors the same ladder (`rate(forDisplacement:)` already
    /// mirrors by sign for any ladder, unchanged).
    static let speedSteps: [Double] = [1, 1.5, 2, 2.5, 3, 3.5, 4]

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

    /// Width of one speed band past the dead zone.
    ///
    /// Owner 07-30's ladder has 7 steps (6 bands past engagement), so reach to
    /// maximum speed is now 24 + 6 * 26 = 180pt at the shipped 26pt band width
    /// — unchanged from the 07-29/668 ladders, which is deliberate. The owner
    /// asked for FINER speed granularity (0.5x steps instead of the old
    /// 0.25/0.5/1/2/5/10 spread), not a shorter or longer finger travel, so the
    /// band width — the thing that controls how much drag each step actually
    /// costs a finger — stays put. 180pt is still well inside the half-width of
    /// the narrowest shipped trackpad face, so top speed remains reachable in
    /// both directions without running out of glass. (A prior comment on this
    /// constant flagged a 7-band ladder pushing reach to 180pt as an argument
    /// AGAINST adding a band to the old 6x0.25–10 ladder; that reasoning no
    /// longer applies now that the owner has directly specified a 7-step
    /// ladder and 180pt has not been ruled out.)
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
