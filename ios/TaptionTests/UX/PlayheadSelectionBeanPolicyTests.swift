import CoreGraphics
import Foundation
import Testing
@testable import Taption

// Owner queue (c) 2026-07-11 — "초록콩 재설계": the green bean rests at the 50%
// midpoint of the selected slice-edit target, snaps there with a strong magnet,
// and one further deliberate push past the magnet deletes the target.
struct PlayheadSelectionBeanPolicyTests {
    @Test func restingBeanCentersOnSelectedTargetBandMidpoint() {
        #expect(
            PlayheadSelectionBeanPolicy.restingCenterY(
                editTarget: .subtitle,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == 150
        )
        #expect(
            PlayheadSelectionBeanPolicy.restingCenterY(
                editTarget: .clip,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == 50
        )
        // Reversed band edges normalize to the same midpoint.
        #expect(
            PlayheadSelectionBeanPolicy.restingCenterY(
                editTarget: .clip,
                clipTopY: 80,
                clipBottomY: 20,
                subtitleTopY: 180,
                subtitleBottomY: 120
            ) == 50
        )
    }

    @Test func magnetStaysInLockstepWithTheSliceDetent() {
        // The bean's strong magnet and the two-finger slice detent must share
        // one "딱" feel: same window, and escaping the magnet IS the delete arm
        // (mirrors detentedActionOffsetY, whose plateau ends exactly at the
        // delete threshold).
        #expect(
            PlayheadSelectionBeanPolicy.magnetSnapWindow
                == SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        )
        #expect(
            PlayheadSelectionBeanPolicy.deletePushTravel
                >= PlayheadSelectionBeanPolicy.magnetSnapWindow
        )
        #expect(
            PlayheadSelectionBeanPolicy.deletePushTravel
                == PlayheadSelectionBeanPolicy.magnetSnapWindow
        )
    }

    @Test func midpointFrameResolvesTemporalCenter() {
        #expect(PlayheadSelectionBeanPolicy.midpointFrame(startFrame: 30, endFrame: 90) == 60)
        #expect(PlayheadSelectionBeanPolicy.midpointFrame(startFrame: 90, endFrame: 30) == 60)
        #expect(PlayheadSelectionBeanPolicy.midpointFrame(startFrame: 0, endFrame: 5) == 2)
        #expect(PlayheadSelectionBeanPolicy.midpointFrame(startFrame: 7, endFrame: 7) == 7)
    }

    @Test func phaseMachineSnapsThenArmsDelete() {
        let deleteTravel = PlayheadSelectionBeanPolicy.deletePushTravel
        // Not dragging → resting, whatever the travel says.
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: 100, isDragging: false)
                == .resting
        )
        // Dragging with no usable band geometry → resting (no magnet to enter).
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: nil, isDragging: true)
                == .resting
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: -1, isDragging: true)
                == .approaching
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: 0, isDragging: true)
                == .magnetSnapped
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: deleteTravel - 1, isDragging: true)
                == .magnetSnapped
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: deleteTravel, isDragging: true)
                == .deleteArmed
        )
    }

    @Test func phaseTransitionLoggingIsTransitionOnly() {
        // Same-phase updates never log (no per-tick spam).
        #expect(
            !PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .magnetSnapped,
                to: .magnetSnapped
            )
        )
        // Churn below the catch point never logs.
        #expect(
            !PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .resting,
                to: .approaching
            )
        )
        #expect(
            !PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .approaching,
                to: .resting
            )
        )
        // Magnet enter/exit and delete arm/release always log.
        #expect(
            PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .approaching,
                to: .magnetSnapped
            )
        )
        #expect(
            PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .magnetSnapped,
                to: .deleteArmed
            )
        )
        #expect(
            PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .magnetSnapped,
                to: .approaching
            )
        )
        #expect(
            PlayheadSelectionBeanPolicy.isLoggablePhaseTransition(
                from: .deleteArmed,
                to: .resting
            )
        )
    }

    @Test func detentTravelDrivesThePhaseMachineEndToEnd() {
        // Integration: the geometric detent's travelPastMidpoint feeds the
        // phase machine so the magnet hold and the delete arm stay aligned
        // with what the knob actually renders and commits.
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band - 1,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(
                travelPastMidpoint: held.travelPastMidpoint,
                isDragging: true
            ) == .magnetSnapped
        )
        let released = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(
            PlayheadSelectionBeanPolicy.phase(
                travelPastMidpoint: released.travelPastMidpoint,
                isDragging: true
            ) == .deleteArmed
        )
        // Delete resolves exactly when the phase machine says armed — the
        // commit and the diagnostics can never disagree.
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: released.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ).action == .subtitleDelete
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: held.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ).action == .subtitleSplit
        )
    }

    @Test func playheadSubtitleIndexPreservesSourceOrderAndInclusiveBoundaries() {
        let first = SubtitleSegment(index: 0, start: 0, end: 3, text: "first")
        let second = SubtitleSegment(index: 1, start: 1, end: 4, text: "second")
        let silence = SubtitleSegment(index: 2, start: 3, end: 5, text: "", isGap: true)
        let index = TimelinePlayheadSubtitleIndex(
            subtitles: [first, second, silence],
            fps: 10
        )

        let overlap = index.targets(playheadFrame: 15)
        #expect(overlap?.slice?.segmentID == first.id)
        #expect(overlap?.silence == nil)

        // Frame 30 is the inclusive end of `first` and inclusive start of
        // `silence`, matching the previous linear-scan behavior.
        let boundary = index.targets(playheadFrame: 30)
        #expect(boundary?.silence?.silenceSegment.id == silence.id)
        #expect(index.segment(id: second.id) == second)
    }
}
