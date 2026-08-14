import CoreGraphics
import Foundation

/// The fixed points-per-frame trackpad mapping, as numbers.
///
/// Every presentation-scoped pad gate steps on the same physical interval, so
/// the interval, the detent count and the discrete step mapping live in exactly
/// one place. The runtime A/B flag, the haptic engine and the zoom-dependent
/// fallback path stay in the app: this owner only converts travel into steps.
public enum TrackpadFrameDetentMetrics {
    /// One frame per this many points of viewport-space travel, independent of
    /// zoom. The base unit of the whole mapping.
    public static let pointsPerFrame: CGFloat = 8

    /// Precise scrub widens the interval rather than adding another sensitivity
    /// multiplier, which keeps the frame/detent relationship exact: detents are
    /// counted from PUBLISHED frames, only spaced further apart.
    public static let preciseScrubSlowdownFactor: CGFloat = 2

    /// Points-per-frame actually used by the precise scrub, and therefore by
    /// every presentation-scoped pad gate that steps a discrete value.
    public static var preciseScrubPointsPerFrame: CGFloat {
        pointsPerFrame * max(1, preciseScrubSlowdownFactor)
    }

    /// Above this many frames in a single input event the finger is flicking,
    /// not stepping. Frames still move exactly; only the haptic collapses.
    public static let maximumDetentBurst = 8

    /// Number of frame boundaries crossed between two published frames.
    ///
    /// Invariant: exactly `|to - from|`. The detent count and the number of
    /// frames the timeline moved are the same number by construction.
    public static func detentCount(fromFrame: Int, toFrame: Int) -> Int {
        let (delta, overflow) = toFrame.subtractingReportingOverflow(fromFrame)
        guard !overflow, delta != Int.min else { return Int.max }
        return abs(delta)
    }

    /// How many physical ticks to emit for a crossing of `detentCount` frames.
    public static func hapticTickCount(
        detentCount: Int,
        maximumDetentBurst: Int = Self.maximumDetentBurst
    ) -> Int {
        guard detentCount > 0 else { return 0 }
        guard detentCount <= max(1, maximumDetentBurst) else { return 1 }
        return detentCount
    }

    /// Discrete steps for a continuous translation.
    ///
    /// Truncates toward zero, so travel that has not yet paid a full interval
    /// moves nothing, and `nil` (rather than a guessed `0`) marks an input that
    /// cannot be trusted.
    public static func stepDelta(
        translation: CGFloat,
        pointsPerStep: CGFloat = preciseScrubPointsPerFrame
    ) -> Int? {
        guard translation.isFinite,
              pointsPerStep.isFinite,
              pointsPerStep > 0 else {
            return nil
        }
        let rawSteps = translation / pointsPerStep
        guard rawSteps.isFinite, abs(rawSteps) < CGFloat(Int.max / 2) else {
            return nil
        }
        return Int(rawSteps.rounded(.towardZero))
    }

    /// `anchor` advanced by the drag's discrete steps, clamped to an inclusive
    /// range. `nil` means the caller must leave the value where it is.
    ///
    /// The range is the caller's: each gate clamps to the bounds its own
    /// control advertises, and each keeps its own domain precondition (a
    /// non-empty frame count, a non-empty text) before asking.
    public static func steppedValue(
        anchor: Int,
        translation: CGFloat,
        lowerBound: Int,
        upperBound: Int,
        pointsPerStep: CGFloat = preciseScrubPointsPerFrame
    ) -> Int? {
        guard let steps = stepDelta(
            translation: translation,
            pointsPerStep: pointsPerStep
        ) else {
            return nil
        }
        let (candidate, overflow) = anchor.addingReportingOverflow(steps)
        if overflow {
            return steps < 0 ? lowerBound : upperBound
        }
        return max(lowerBound, min(upperBound, candidate))
    }
}
