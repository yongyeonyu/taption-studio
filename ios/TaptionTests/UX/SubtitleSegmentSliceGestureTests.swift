import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct SubtitleSegmentSliceGestureTests {
    @Test func downwardBodyDragIsIgnoredBecauseSplitStartsFromPlayheadHandle() {
        let translation = CGSize(width: 4, height: 48)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func horizontalSegmentDragStaysMoveInsteadOfSlice() {
        let translation = CGSize(width: 80, height: 12)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .move
        )
    }

    @Test func shortVerticalTouchDoesNotTriggerSlice() {
        let translation = CGSize(width: 2, height: 12)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func diagonalScrollLikeDragDoesNotTriggerSlice() {
        let translation = CGSize(width: 44, height: 50)

        #expect(
            SubtitleSegmentSliceGesture.intentForChanged(
                translation: translation
            ) == .none
        )
    }

    @Test func playheadSliceCommitsWhenRectHandleIsDraggedDownIntoSegment() {
        #expect(
            SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 2, height: 46),
                startY: 14,
                currentY: 60,
                segmentTopY: 24
            )
        )
        #expect(
            !SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 50, height: 40),
                startY: 14,
                currentY: 54,
                segmentTopY: 24
            )
        )
    }

    @Test func playheadSliceUsesCurrentFrameInsideSubtitleBounds() {
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 45,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == 45
        )
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 31,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == nil
        )
        #expect(
            SubtitleSegmentSliceGesture.playheadSplitFrame(
                currentFrame: 88,
                segmentStartFrame: 30,
                segmentEndFrame: 90,
                minimumSideFrames: 3
            ) == nil
        )
    }

    @Test func playheadSliceDragOffsetIsClampedToSegmentCenter() {
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -8, maxOffsetY: 40) == -8)
        #expect(
            SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -130, maxOffsetY: 40)
                == -SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
        )
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 24, maxOffsetY: 40) == 24)
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 80, maxOffsetY: 40) == 40)
    }

    // Owner 2026-07-11: the downward slice knob must catch at the band's true
    // 50% midpoint (`maxOffsetY` = grip→midpoint travel), NOT at the old fixed
    // 34pt threshold that landed at ~35%.
    @Test func playheadSliceCatchesAtGeometricMidpointNotFixedThreshold() {
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        // maxOffsetY 70 (≠ split): a drag of split+4 follows the finger toward
        // the midpoint instead of catching early at the fixed split.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: split + 4, maxOffsetY: 70) == split + 4)
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: split + 4, maxOffsetY: 70) != split)
        // At and past the midpoint travel the knob holds exactly at the midpoint.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 70, maxOffsetY: 70) == 70)
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 200, maxOffsetY: 70) == 70)
        // Below the midpoint the knob follows the finger 1:1.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: 20, maxOffsetY: 70) == 20)
        // Upward (clip) keeps the legacy fixed finger-travel detent for the
        // diagnostic grip helpers; the production clip catch is geometric via
        // geometricTwoFingerVisualOffsetY / handleDragDetentResolution.
        #expect(SubtitleSegmentSliceGesture.playheadSliceOffsetY(translationY: -(split + 4), maxOffsetY: 200) == -split)
    }

    // Owner 2026-07-11: the two-finger slice must catch at EXACTLY the 50%
    // midpoint of the band, not the old fixed 34pt (~35%). Subtitle band
    // [120, 260] (H = 140) with the grip resting at 100 → midpoint 190
    // (= top + H/2), 90pt of travel; the old fixed catch would sit at 134.
    @Test func twoFingerVisualCatchesAtSubtitleBandMidpoint() {
        let resting: CGFloat = 100
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        // The caught plateau input (finger-travel split) maps to the geometric
        // midpoint travel, so the knob sits at the band's 50% point.
        let caughtOffset = SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
            fingerTravelDetentedOffsetY: split,
            restingY: resting,
            clipTopY: 20,
            clipBottomY: 80,
            subtitleTopY: 120,
            subtitleBottomY: 260
        )
        #expect(caughtOffset == 90)
        #expect(resting + caughtOffset == 190)              // == segmentTop 120 + H/2 70
        #expect(resting + caughtOffset != resting + split)  // NOT the old ~35% catch (134)
    }

    // Upward (clip) two-finger slice catches at the clip band's 50% midpoint.
    @Test func twoFingerVisualCatchesAtClipBandMidpoint() {
        let resting: CGFloat = 100
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let caughtOffset = SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
            fingerTravelDetentedOffsetY: -split,
            restingY: resting,
            clipTopY: 20,
            clipBottomY: 80,
            subtitleTopY: 120,
            subtitleBottomY: 260
        )
        #expect(caughtOffset == -50)
        #expect(resting + caughtOffset == 50)               // clip band [20, 80] midpoint
        #expect(resting + caughtOffset != resting - split)  // NOT the old fixed catch (66)
    }

    // Pushing clearly past the band (finger-travel delete threshold) drives the
    // two-finger knob to the band's far delete edge, resolving delete.
    @Test func twoFingerVisualReachesDeleteEdgeWhenPushedPastTheBand() {
        let resting: CGFloat = 100
        let delete = SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
        let deleteOffset = SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
            fingerTravelDetentedOffsetY: delete,
            restingY: resting,
            clipTopY: 20,
            clipBottomY: 80,
            subtitleTopY: 120,
            subtitleBottomY: 260
        )
        #expect(resting + deleteOffset == 260)              // subtitle band far (delete) edge
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: resting,
                dragOffsetY: deleteOffset,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 260
            ).action == .subtitleDelete
        )
    }

    // A single continuous two-finger pull firmly STOPS at the 50% midpoint
    // (owner "그냥 딱 걸려야 함") through the whole detent band, and only reaches
    // delete once it is pushed past it. Chained through the real finger-travel
    // action detent so the visual and the committed action stay in phase.
    @Test func twoFingerVisualHoldsAtMidpointUntilPushedPastDetentBand() {
        let resting: CGFloat = 100
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        func visualOffset(rawFingerTravel: CGFloat) -> CGFloat {
            SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
                fingerTravelDetentedOffsetY:
                    SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: rawFingerTravel),
                restingY: resting,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 260
            )
        }
        // Anywhere inside the detent band the knob holds at the 50% midpoint.
        #expect(resting + visualOffset(rawFingerTravel: split + 1) == 190)
        #expect(resting + visualOffset(rawFingerTravel: split + band - 1) == 190)
        // One more push past the band jumps to the delete edge.
        #expect(resting + visualOffset(rawFingerTravel: split + band) == 260)
    }

    // Handle drag, two-finger slice, and the resting green bean must all catch
    // at the SAME 50% midpoint for a given band, so they can never drift.
    @Test func handleTwoFingerAndBeanCatchAtSameBandMidpoint() {
        let resting: CGFloat = 100
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        // Subtitle band [120, 180] → midpoint 150.
        let handleCatchY = resting + SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50,
            restingY: resting,
            bandTopY: 120,
            bandBottomY: 180
        ).detentedOffsetY
        let twoFingerCatchY = resting + SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
            fingerTravelDetentedOffsetY: split,
            restingY: resting,
            clipTopY: 20,
            clipBottomY: 80,
            subtitleTopY: 120,
            subtitleBottomY: 180
        )
        let beanCatchY = PlayheadSelectionBeanPolicy.restingCenterY(playheadCenterY: resting)
        #expect(handleCatchY == 150)
        #expect(twoFingerCatchY == 150)
        #expect(beanCatchY == resting)
        #expect(handleCatchY == twoFingerCatchY)
    }

    // Degenerate geometry (band not on the drag's side of the resting point)
    // passes the finger-travel offset through unchanged.
    @Test func twoFingerVisualPassesThroughDegenerateGeometry() {
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        // Subtitle band sits ABOVE the resting point → no usable downward catch.
        #expect(
            SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
                fingerTravelDetentedOffsetY: split,
                restingY: 200,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == split
        )
        // Zero offset stays zero.
        #expect(
            SubtitleSegmentSliceGesture.geometricTwoFingerVisualOffsetY(
                fingerTravelDetentedOffsetY: 0,
                restingY: 100,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == 0
        )
    }

    @Test func deleteSliceCommitDetectsUpwardDrag() {
        #expect(SubtitleSegmentSliceGesture.isCommittedPlayheadDeleteSlice(translation: CGSize(width: 0, height: -35)))
        #expect(!SubtitleSegmentSliceGesture.isCommittedPlayheadDeleteSlice(translation: CGSize(width: 10, height: -20)))
    }

    @Test func playheadSliceCommitCanStartFromOvalHandleCenter() {
        #expect(
            SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                translation: CGSize(width: 0, height: 42),
                startY: 52,
                currentY: 94,
                segmentTopY: 86
            )
        )
    }

    @Test func trackpadActionSeparatesSplitAndDeleteThresholdsByDirection() {
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -33) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -34) == .clipSplit)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -55) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: -114) == .clipBoundaryDelete)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 33) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 34) == .subtitleSplit)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 55) == nil)
        #expect(SubtitleSegmentSliceGesture.trackpadAction(offsetY: 114) == .subtitleDelete)
    }

    @Test func detentedActionOffsetHoldsAtSplitThenReleasesToDelete() {
        let split = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        // Within the band the action offset holds at the split — the committed
        // action stays split, not delete, even as the raw drag keeps growing.
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + 4) == split)
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + band - 1) == split)
        #expect(SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: -(split + 4)) == -split)
        // A pull well past the band reaches the delete threshold.
        #expect(
            SubtitleSegmentSliceGesture.trackpadAction(
                offsetY: SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: 120)
            ) == .subtitleDelete
        )
        // A pull that only reaches the split plateau commits split, never delete.
        #expect(
            SubtitleSegmentSliceGesture.trackpadAction(
                offsetY: SubtitleSegmentSliceGesture.detentedActionOffsetY(rawOffsetY: split + 10)
            ) == .subtitleSplit
        )
    }

    // Owner queue (b) 2026-07-11: the playhead-HANDLE downward drag must catch
    // at the 50% midpoint of the subtitle band like the two-finger detent.
    // Geometry mirrors the guideResolution tests: resting 100, clip band
    // 20...80, subtitle band 120...180 → subtitle catch at 50pt of travel,
    // delete edge at 80pt; clip catch at -50, delete edge at -80.
    @Test func handleDragDetentCatchesAtSubtitleBandMidpoint() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        // Before the midpoint the knob follows the finger.
        let approaching = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 40,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(approaching.detentedOffsetY == 40)
        #expect(approaching.travelPastMidpoint == -10)
        // At and past the midpoint the magnet holds for the whole detent band.
        let caught = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(caught.detentedOffsetY == 50)
        #expect(caught.travelPastMidpoint == 0)
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band - 1,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(held.detentedOffsetY == 50)
        #expect(held.travelPastMidpoint == band - 1)
    }

    @Test func handleDragDetentJumpsToDeleteEdgePastTheMagnetWindow() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let released = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(released.travelPastMidpoint == band)
        // The released offset reaches (or passes) the delete edge (80pt), so
        // the guide resolves subtitleDelete — "one more push deletes".
        #expect(released.detentedOffsetY >= 80)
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
        // A tall band still jumps to the delete edge even when the finger has
        // not travelled that far yet: midpoint 260 → catch at 160, edge at 300.
        let tallBand = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 160 + band,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 400
        )
        #expect(tallBand.detentedOffsetY == 300)
    }

    @Test func handleDragDetentHoldResolvesSplitNotDelete() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 50 + band - 1,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: held.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 150)
        )
    }

    @Test func handleDragDetentMirrorsUpwardIntoClipBand() {
        let band = SubtitleSegmentSliceGesture.playheadSliceSplitDetentBand
        let approaching = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -49,
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(approaching.detentedOffsetY == -49)
        #expect(approaching.travelPastMidpoint == -1)
        let held = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -55,
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(held.detentedOffsetY == -50)
        #expect(held.travelPastMidpoint == 5)
        let released = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: -(50 + band),
            restingY: 100,
            bandTopY: 20,
            bandBottomY: 80
        )
        #expect(released.detentedOffsetY <= -80)
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: released.detentedOffsetY,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ).action == .clipBoundaryDelete
        )
    }

    @Test func handleDragDetentPassesThroughDegenerateGeometry() {
        // Resting point already below the band midpoint: no usable catch.
        let inverted = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 30,
            restingY: 160,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(inverted.detentedOffsetY == 30)
        #expect(inverted.travelPastMidpoint == nil)
        // Zero offset passes through untouched.
        let idle = SubtitleSegmentSliceGesture.handleDragDetentResolution(
            rawOffsetY: 0,
            restingY: 100,
            bandTopY: 120,
            bandBottomY: 180
        )
        #expect(idle.detentedOffsetY == 0)
        #expect(idle.travelPastMidpoint == nil)
    }

    @Test func guideResolutionUsesFirstEightyPercentForSplitAndEdgeOnlyForDelete() {
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -25,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipSplit, centerY: 75)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -60,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipSplit, centerY: 40)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -70,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: nil, centerY: 30)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: -90,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .clipBoundaryDelete, centerY: 20)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 25,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 125)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 60,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleSplit, centerY: 160)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 70,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: nil, centerY: 170)
        )
        #expect(
            SubtitleSegmentSliceGesture.guideResolution(
                restingY: 100,
                dragOffsetY: 90,
                clipTopY: 20,
                clipBottomY: 80,
                subtitleTopY: 120,
                subtitleBottomY: 180
            ) == PlayheadSliceGuideResolution(action: .subtitleDelete, centerY: 180)
        )
    }

    @Test func temporalDetentPinsAtSplitThroughDwellThenEscalatesToDeleteStage() {
        var state = PlayheadSliceTemporalDetentState()
        // Caught at the split; even a hard first sweep stays pinned pre-dwell.
        #expect(state.resolve(rawOffsetY: 200, splitOffsetY: 34, deleteOffsetY: 114, now: 10) == 34)
        #expect(state.resolve(rawOffsetY: 220, splitOffsetY: 34, deleteOffsetY: 114, now: 10.49) == 34)
        // Holding through the 0.5 s dwell escalates to the delete stage with NO
        // extra travel required — a barely-past-split hold resolves as if the
        // drag traveled the full 100%.
        #expect(state.resolve(rawOffsetY: 40, splitOffsetY: 34, deleteOffsetY: 114, now: 10.5) == 114)
        // Raw travel beyond the delete offset passes through after the dwell.
        #expect(state.resolve(rawOffsetY: 220, splitOffsetY: 34, deleteOffsetY: 114, now: 10.6) == 220)
        // Pulling back above the catch cancels and resets the latch.
        #expect(state.resolve(rawOffsetY: 20, splitOffsetY: 34, deleteOffsetY: 114, now: 10.7) == 20)
        #expect(state.resolve(rawOffsetY: 40, splitOffsetY: 34, deleteOffsetY: 114, now: 10.8) == 34)
    }

    @Test func temporalDetentIsSymmetricAndCatchesAtCenterOnReverse() {
        var state = PlayheadSliceTemporalDetentState()
        #expect(state.resolve(rawOffsetY: -180, splitOffsetY: -30, deleteOffsetY: -110, now: 20) == -30)
        #expect(state.resolve(rawOffsetY: -180, splitOffsetY: -30, deleteOffsetY: -110, now: 20.49) == -30)
        // 0.5 s hold on the clip side escalates to the clip delete stage.
        #expect(state.resolve(rawOffsetY: -35, splitOffsetY: -30, deleteOffsetY: -110, now: 20.5) == -110)
        // Reversing direction catches at the common center. Even a hard sweep
        // cannot enter the opposite edit during the center dwell.
        #expect(state.resolve(rawOffsetY: 180, splitOffsetY: 30, deleteOffsetY: 110, now: 20.6) == 0)
        #expect(state.centerDwellRemaining(at: 20.6) == 0.5)
        #expect(state.activeDwellRemaining(at: 20.6) == 0.5)
        #expect(state.resolve(rawOffsetY: 180, splitOffsetY: 30, deleteOffsetY: 110, now: 21.09) == 0)
        // After the center dwell the opposite side starts at its own 50% catch,
        // then needs its own dwell before destructive promotion.
        #expect(state.resolve(rawOffsetY: 180, splitOffsetY: 30, deleteOffsetY: 110, now: 21.1) == 30)
        #expect(state.resolve(rawOffsetY: 180, splitOffsetY: 30, deleteOffsetY: 110, now: 21.59) == 30)
        #expect(state.resolve(rawOffsetY: 35, splitOffsetY: 30, deleteOffsetY: 110, now: 21.61) == 110)
    }

    @Test func temporalDetentReleaseAtReversalCenterIsNoOp() {
        var state = PlayheadSliceTemporalDetentState()
        #expect(state.resolve(rawOffsetY: 80, splitOffsetY: 34, deleteOffsetY: 114, now: 1) == 34)
        #expect(state.resolve(rawOffsetY: 0, splitOffsetY: 34, deleteOffsetY: 114, now: 1.1) == 0)
        #expect(state.isCenterDwellActive)
        #expect(
            SubtitleSegmentSliceGesture.trackpadAction(
                offsetY: state.resolve(
                    rawOffsetY: 0,
                    splitOffsetY: 34,
                    deleteOffsetY: 114,
                    now: 1.7
                )
            ) == nil
        )
    }
}
