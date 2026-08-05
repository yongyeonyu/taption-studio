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
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: true,
            now: 100
        )
        #expect(hold.isHolding(now: 100.01))
        // Deceleration after touch-up: still moving, so the hold stays armed
        // well past the moment the finger left the glass.
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: false,
            now: 100.2
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: false,
            now: 100.4
        )
        #expect(hold.isHolding(now: 100.41))
        for index in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(
                owner: "waveform",
                isMoving: false,
                isInteractionActive: false,
                now: 100.5 + Double(index) * 0.01
            )
        }
        #expect(!hold.isHolding(now: 100.6))
    }

    @Test func aStationaryRunInterruptedByMotionRearmsTheHold() {
        let hold = WaveformRetainedPageSettleHold()
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: true,
            now: 0
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: false,
            isInteractionActive: false,
            now: 0.1
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: false,
            isInteractionActive: false,
            now: 0.2
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: false,
            now: 0.3
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: false,
            isInteractionActive: false,
            now: 0.4
        )
        #expect(hold.isHolding(now: 0.5))
    }

    // MARK: - Per-stream runs

    /// Review finding (a): every lane fed ONE pooled stationary counter, so a
    /// stationary run assembled from several lanes' duplicate body evaluations
    /// could release the hold while another lane was still decelerating. Each
    /// stream now owns its run and the aggregate is an OR.
    @Test func oneStreamsStationaryRunCannotReleaseAnotherStreamsHold() {
        let hold = WaveformRetainedPageSettleHold()
        for owner in ["ruler", "waveform"] {
            hold.recordSample(
                owner: owner,
                isMoving: true,
                isInteractionActive: true,
                now: 0
            )
        }
        // The ruler lane settles completely.
        for index in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(
                owner: "ruler",
                isMoving: false,
                isInteractionActive: false,
                now: 0.1 + Double(index) * 0.01
            )
        }
        // The waveform lane is still travelling, so the shared hold stays armed.
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: false,
            now: 0.15
        )
        #expect(
            hold.isHolding(now: 0.16),
            "a settled lane must not release a lane that is still decelerating"
        )
        for index in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(
                owner: "waveform",
                isMoving: false,
                isInteractionActive: false,
                now: 0.2 + Double(index) * 0.01
            )
        }
        #expect(!hold.isHolding(now: 0.3))
    }

    /// The mirror case: one lane's motion must not keep another lane's own
    /// stationary run from completing, and duplicate evaluations of a single
    /// lane still need that lane's full run before it releases.
    @Test func eachStreamCompletesItsOwnStationaryRun() {
        let hold = WaveformRetainedPageSettleHold()
        hold.recordSample(
            owner: "ruler",
            isMoving: true,
            isInteractionActive: true,
            now: 0
        )
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: true,
            now: 0
        )
        var now: TimeInterval = 0.05
        // Interleaved: the waveform lane keeps moving while the ruler lane is
        // stationary. The ruler must still release on its OWN third sample.
        for index in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(
                owner: "ruler",
                isMoving: false,
                isInteractionActive: false,
                now: now
            )
            hold.recordSample(
                owner: "waveform",
                isMoving: true,
                isInteractionActive: false,
                now: now
            )
            now += 0.016
            #expect(
                hold.isHolding(now: now),
                "the moving lane keeps the aggregate armed (sample \(index))"
            )
        }
        for _ in 0..<Policy.stationarySampleCountBeforeRelease {
            hold.recordSample(
                owner: "waveform",
                isMoving: false,
                isInteractionActive: false,
                now: now
            )
            now += 0.016
        }
        #expect(!hold.isHolding(now: now))
    }

    // MARK: - Only a gesture arms the hold

    /// Review finding (b): motion was defined purely as offset travel, so
    /// playback-follow auto-scroll re-armed the hold on every sampled frame and
    /// the wall-clock ceiling — measured from the LAST moving sample — could
    /// never bound it. Adaptive capacity would then stay frozen for the whole
    /// playback, which is exactly what that ceiling exists to prevent.
    @Test func playbackFollowAutoScrollNeverArmsTheHold() {
        let hold = WaveformRetainedPageSettleHold()
        var now: TimeInterval = 0
        for _ in 0..<600 {
            hold.recordSample(
                owner: "waveform",
                isMoving: true,
                isInteractionActive: false,
                now: now
            )
            now += 0.016
            #expect(
                !hold.isHolding(now: now),
                "playback follow must never hold the retained page"
            )
        }
    }

    /// A gesture during playback still holds, and the ceiling is anchored to the
    /// last gesture-driven sample (touch-up) instead of being pushed out by the
    /// playback motion that follows it.
    @Test func theCeilingIsAnchoredToTouchUpNotToLaterMotion() {
        let hold = WaveformRetainedPageSettleHold()
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: true,
            now: 10
        )
        var now: TimeInterval = 10
        // Motion continues without a finger for longer than the ceiling.
        while now < 10 + Policy.maximumHoldSeconds {
            hold.recordSample(
                owner: "waveform",
                isMoving: true,
                isInteractionActive: false,
                now: now
            )
            #expect(hold.isHolding(now: now))
            now += 0.1
        }
        hold.recordSample(
            owner: "waveform",
            isMoving: true,
            isInteractionActive: false,
            now: 10 + Policy.maximumHoldSeconds
        )
        #expect(
            !hold.isHolding(now: 10 + Policy.maximumHoldSeconds),
            "motion with no gesture behind it must not extend the ceiling"
        )
    }

    @Test func onlyGestureDrivenMotionArmsTheHold() {
        #expect(Policy.armsHold(isMoving: true, isInteractionActive: true))
        #expect(!Policy.armsHold(isMoving: true, isInteractionActive: false))
        #expect(!Policy.armsHold(isMoving: false, isInteractionActive: true))
        #expect(!Policy.armsHold(isMoving: false, isInteractionActive: false))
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

    /// The direction signal keeps the PHYSICAL gate: sustained travel must still
    /// be able to commit a direction, otherwise directional refill could only
    /// ever act after the motion it exists to run ahead of. Ungated travel is
    /// playback follow, so it commits a direction WITHOUT arming the settle
    /// hold; the same travel under the physical gate arms it.
    @Test func sustainedTravelCommitsADirectionAndOnlyAGestureArmsTheHold() {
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
            !hold.isHolding(now: now + 0.01),
            "playback-follow travel must not freeze adaptive capacity"
        )

        let gestured = WaveformRetainedPageRefillDirectionTracker()
        for _ in 0..<6 {
            offset -= 300
            now += 0.016
            _ = gestured.direction(
                contentOffsetX: offset,
                viewportWidth: Self.viewportWidth,
                contentWidth: Self.contentWidth,
                isInteractionActive: true,
                settleHold: hold,
                now: now
            )
        }
        #expect(
            hold.isHolding(now: now + 0.01),
            "the same travel under the physical gate must arm the capacity hold"
        )
    }

    /// Each tracker feeds its own stream, so two lanes cannot share — or
    /// prematurely complete — one stationary run.
    @Test func eachTrackerOwnsItsOwnSettleHoldStream() {
        let first = WaveformRetainedPageRefillDirectionTracker()
        let second = WaveformRetainedPageRefillDirectionTracker()
        #expect(first.settleHoldOwnerKey != second.settleHoldOwnerKey)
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
