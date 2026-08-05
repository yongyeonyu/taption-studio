import Foundation

/// The pure half of the retained-page SETTLE hold.
///
/// The physical interaction gate releases on TOUCH-UP, but an iOS scroll keeps
/// travelling through deceleration. Without a second signal the retained-page
/// direction hold and the capacity hold both disarm while the content offset is
/// still moving, and the very next resolve re-places and re-rasterizes a
/// multi-viewport page in the middle of visible motion.
///
/// This owner is the decision only. It is derived from the sampled content
/// offset alone: no clock ownership, no lock, no interaction-gate singleton and
/// no per-stream storage — those stay in the app's `WaveformRetainedPageSettleHold`
/// store, which feeds this function one sample at a time.
///
/// - `armsHold` is what makes a hold possible: only motion observed while the
///   physical gate is active may START one. Playback follow and programmatic
///   scrolling move the offset without a gesture and must never arm it, or the
///   wall-clock ceiling — measured from the last moving sample — could be pushed
///   out forever.
/// - `isHolding` releases after `stationarySampleCountBeforeRelease` consecutive
///   stationary samples, and independently after `maximumHoldSeconds` measured
///   from the last gesture-driven sample (i.e. from touch-up), so a hold can
///   never outlive the motion it protects.
public enum WaveformRetainedPageSettleHoldRule {
    /// Consecutive stationary samples before the settle hold releases.
    ///
    /// Above one on purpose: a retained lane's body may be evaluated more than
    /// once for the same input frame, and a duplicate evaluation must not read
    /// as "the user stopped". Callers that own an equivalent idle-run constant
    /// pass it explicitly so the two cannot drift.
    public static let defaultStationarySampleCountBeforeRelease = 3

    /// Fail-safe ceiling, measured from the last GESTURE-DRIVEN motion sample.
    /// iOS scroll deceleration is well under this, so a real fling always
    /// releases through the sample rule; this only bounds the case where
    /// sampling stops entirely.
    public static let defaultMaximumHoldSeconds: TimeInterval = 1.5

    /// Which samples may ARM the hold. Gesture-driven motion only.
    public static func armsHold(isMoving: Bool, isInteractionActive: Bool) -> Bool {
        isMoving && isInteractionActive
    }

    /// Pure decision: `(last motion, stationary run, now) -> still settling?`.
    public static func isHolding(
        lastMotionAt: TimeInterval?,
        stationarySampleCount: Int,
        now: TimeInterval,
        stationarySampleCountBeforeRelease: Int =
            defaultStationarySampleCountBeforeRelease,
        maximumHoldSeconds: TimeInterval = defaultMaximumHoldSeconds
    ) -> Bool {
        guard let lastMotionAt else { return false }
        guard stationarySampleCount < stationarySampleCountBeforeRelease else {
            return false
        }
        guard now.isFinite, lastMotionAt.isFinite else { return false }
        return now - lastMotionAt < maximumHoldSeconds
    }
}
