import CoreGraphics
import Foundation
import Testing

@testable import Taption

/// Build-36 device defect ("드래그 중 웨이브폼이 사라짐"), session `A028F4BB-…`:
/// 30 of the 36 `waveform_surface_state` `page_replaced` rows carry
/// `interaction_active=false`, i.e. the retained page was re-placed — and its
/// 4-10 viewport Canvas re-rastered — AFTER touch-up but while the scroll was
/// still decelerating.
///
/// `BackgroundAnalysisInteractionGate` reports the finger, not the motion. These
/// tests pin the settle hold that closes the gap between the two.
struct WaveformRetainedPageSettleHoldPolicyTests {
    private typealias Policy = WaveformRetainedPageSettleHoldPolicy

    private static let viewportWidth: CGFloat = 1_000
    private static let contentWidth: CGFloat = 100_000

    // MARK: - Pure decision table

    @Test func noMotionYetObservedNeverHolds() {
        #expect(
            !Policy.isHolding(
                lastMotionAt: nil,
                stationarySampleCount: 0,
                now: 10
            )
        )
    }

    @Test func holdsWhileTheStationaryRunIsShorterThanTheReleaseThreshold() {
        for stationarySampleCount in 0..<Policy.stationarySampleCountBeforeRelease {
            #expect(
                Policy.isHolding(
                    lastMotionAt: 10,
                    stationarySampleCount: stationarySampleCount,
                    now: 10.1
                ),
                "stationary run \(stationarySampleCount) must still hold"
            )
        }
    }

    @Test func releasesOnTheFullStationaryRun() {
        #expect(
            !Policy.isHolding(
                lastMotionAt: 10,
                stationarySampleCount: Policy.stationarySampleCountBeforeRelease,
                now: 10.1
            )
        )
    }

    /// Fail-safe: sampling can stop entirely (the last body evaluation of a
    /// fling), and a hold that outlived its motion would freeze adaptive
    /// capacity for the rest of the session.
    @Test func releasesAfterTheWallClockCeilingEvenWithoutStationarySamples() {
        #expect(
            Policy.isHolding(
                lastMotionAt: 10,
                stationarySampleCount: 0,
                now: 10 + Policy.maximumHoldSeconds - 0.01
            )
        )
        #expect(
            !Policy.isHolding(
                lastMotionAt: 10,
                stationarySampleCount: 0,
                now: 10 + Policy.maximumHoldSeconds
            )
        )
    }

    @Test func nonFiniteClockNeverHolds() {
        #expect(
            !Policy.isHolding(
                lastMotionAt: 10,
                stationarySampleCount: 0,
                now: .nan
            )
        )
    }

    // MARK: - Shared hold

    @Test func movingSamplesHoldAndAStationaryRunReleases() {
        let hold = WaveformRetainedPageSettleHold()
        hold.recordSample(isMoving: true, now: 100)
        #expect(hold.isHolding(now: 100.01))
        // Deceleration: still moving, so the hold stays armed well past the
        // moment the finger left the glass.
        hold.recordSample(isMoving: true, now: 100.2)
        hold.recordSample(isMoving: true, now: 100.4)
        #expect(hold.isHolding(now: 100.41))
        for index in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(isMoving: false, now: 100.5 + Double(index) * 0.01)
        }
        #expect(!hold.isHolding(now: 100.6))
    }

    @Test func aStationaryRunInterruptedByMotionRearmsTheHold() {
        let hold = WaveformRetainedPageSettleHold()
        hold.recordSample(isMoving: true, now: 0)
        hold.recordSample(isMoving: false, now: 0.1)
        hold.recordSample(isMoving: false, now: 0.2)
        hold.recordSample(isMoving: true, now: 0.3)
        hold.recordSample(isMoving: false, now: 0.4)
        #expect(hold.isHolding(now: 0.5))
    }

    // MARK: - Tracker wiring

    /// The tracker measures motion against its OWN previous sample, so the
    /// physical interaction hold — which consumes the policy anchor — cannot
    /// hide the travel from the settle hold.
    @Test func trackerPublishesMotionIntoTheHoldEvenDuringThePhysicalGate() {
        let hold = WaveformRetainedPageSettleHold()
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        var offset: CGFloat = 0
        var now: TimeInterval = 0
        for _ in 0..<5 {
            offset -= 200
            now += 0.016
            _ = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: true,
                settleHold: hold,
                now: now
            )
        }
        // Finger up here. The physical gate is false from this point on, but the
        // content offset keeps travelling.
        #expect(hold.isHolding(now: now + 0.01))
        for _ in 0..<3 {
            offset -= 60
            now += 0.016
            _ = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false,
                settleHold: hold,
                now: now
            )
        }
        #expect(
            hold.isHolding(now: now + 0.01),
            "Momentum after touch-up must keep the retained page held"
        )
        // Motion stops.
        for _ in 0..<Policy.stationarySampleCountBeforeRelease {
            now += 0.016
            _ = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false,
                settleHold: hold,
                now: now
            )
        }
        #expect(
            !hold.isHolding(now: now + 0.01),
            "A settled viewport must release the hold so capacity can be adopted"
        )
    }

    /// The direction signal keeps the PHYSICAL gate: a sustained pan must still
    /// be able to commit a direction, otherwise directional refill could only
    /// ever act after the motion it exists to run ahead of.
    @Test func aSustainedPanStillCommitsADirectionWhileTheSettleHoldIsArmed() {
        let hold = WaveformRetainedPageSettleHold()
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        var offset: CGFloat = 0
        var now: TimeInterval = 0
        var committed = SubtitleSegmentMaterializationDirection.stationary
        for _ in 0..<6 {
            offset -= 300
            now += 0.016
            committed = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false,
                settleHold: hold,
                now: now
            )
        }
        #expect(committed == .towardLaterFrames)
        #expect(
            hold.isHolding(now: now + 0.01),
            "the same samples must still arm the capacity hold"
        )
    }

    /// An explicitly held sample (physical gesture) still freezes the committed
    /// direction, which is the shipped mid-gesture contract.
    @Test func heldDirectionSurvivesMomentumThenCommitsOnceSettled() {
        let hold = WaveformRetainedPageSettleHold()
        let tracker = WaveformRetainedPageRefillDirectionTracker()
        var now: TimeInterval = 0
        var offset: CGFloat = 0
        // Establish a committed direction while nothing holds.
        for _ in 0..<3 {
            offset -= 300
            now += 0.016
            _ = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: false,
                settleHold: hold,
                now: now
            )
        }
        #expect(tracker.currentDirection == .towardLaterFrames)
        // Reversal arriving while the hold is armed must not re-place the page.
        for _ in 0..<3 {
            offset += 300
            now += 0.016
            _ = tracker.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: true,
                settleHold: hold,
                now: now
            )
        }
        #expect(tracker.currentDirection == .towardLaterFrames)
    }

    // MARK: - Capacity hold consumes the same gate

    /// The capacity hold's whole purpose is that a changed grant may not fail
    /// `geometryMatches` mid-motion. Touch-up alone must not be enough to adopt
    /// a new grant.
    @Test func capacityStaysHeldWhileTheSettleHoldIsArmed() {
        let hold = AdaptiveRetainedPageCapacityHold()
        let firstResolve = hold.resolvedResidentViewportCount(
            grantedCount: 10,
            isInteractionActive: false,
            isShedding: false
        )
        #expect(firstResolve == 10)
        // Momentum: physical gate released, settle hold still armed, so the
        // published capacity stays the one the resident pixels were baked for.
        let held = hold.resolvedResidentViewportCount(
            grantedCount: 6,
            isInteractionActive: true,
            isShedding: false
        )
        #expect(held == 10)
        // Settled: the deferred grant is adopted on the very next resolve.
        let adopted = hold.resolvedResidentViewportCount(
            grantedCount: 6,
            isInteractionActive: false,
            isShedding: false
        )
        #expect(adopted == 6)
    }
}
