import CoreGraphics
import Testing
@testable import Taption

struct TimelineViewportStateTests {
    @Test func contentOffsetClampsToTimelineBoundsWhenVisibilityIsNotRequired() {
        let offset = TimelineViewportState.resolvedContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            requestedContentOffsetX: -5_000,
            playheadContentX: 2_000,
            keepsPlayheadVisible: false
        )

        #expect(offset == -3_500)
    }

    @Test func contentOffsetKeepsPlayheadVisibleWithoutCenteringIt() {
        let offset = TimelineViewportState.resolvedContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            requestedContentOffsetX: -5_000,
            playheadContentX: 2_000
        )

        #expect(offset == -1_964)
        #expect(CGFloat(2_000) + offset == 36)
    }

    @Test func panStartsFromReleasedVisualOffset() {
        var state = TimelineViewportState(contentOffsetX: -3_000)
        let resolvedOffset = TimelineViewportState.resolvedContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            requestedContentOffsetX: state.contentOffsetX,
            playheadContentX: 1_000,
            keepsPlayheadVisible: false
        )

        state.beginPan(resolvedContentOffsetX: resolvedOffset)
        #expect(state.isPanInteractionActive)
        state.updatePan(
            translationX: 100,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_000
        )

        #expect(state.contentOffsetX == -2_900)
        state.cancelPan()
        #expect(!state.isPanInteractionActive)
    }

    @Test func completedPanClearsMaterializationMovementSignal() {
        var state = TimelineViewportState(contentOffsetX: -500)
        state.beginPan(resolvedContentOffsetX: state.contentOffsetX)
        #expect(state.isPanInteractionActive)

        state.endPan(
            translationX: -100,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 2_000
        )

        #expect(!state.isPanInteractionActive)
        #expect(state.contentOffsetX == -600)
    }

    @Test func panCanRestartFromPlaybackCenteredVisualOffset() {
        var state = TimelineViewportState(contentOffsetX: 0)
        let centeredOffset = TimelineViewportState.centeredPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_000
        )

        state.beginPan(resolvedContentOffsetX: centeredOffset)
        state.updatePan(
            translationX: 120,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_000
        )

        #expect(centeredOffset == -500)
        #expect(state.contentOffsetX == -380)
    }

    @Test func trackpadPanInvertsTouchTranslationForNaturalControl() {
        var state = TimelineViewportState(contentOffsetX: -1_000)
        state.beginPan(resolvedContentOffsetX: state.contentOffsetX)
        state.updatePan(
            translationX: TimelineTrackpadPanDirection.viewportTranslation(forTouchTranslation: 120),
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 2_000
        )

        #expect(TimelineTrackpadPanDirection.viewportTranslation(forTouchTranslation: 120) == -120)
        #expect(state.contentOffsetX == -1_120)
    }

    @Test func trackpadPanCanFlipDirectionFromSettings() {
        #expect(
            TimelineTrackpadPanDirection.viewportTranslation(
                forTouchTranslation: 120,
                isInverted: true
            ) == 120
        )
    }

    @Test func trackpadTouchViewportXIgnoresInvertedDirectionForDirectTouch() {
        #expect(
            TimelineTrackpadPanDirection.viewportX(
                forTouchX: 20,
                viewportWidth: 240,
                isInverted: true
            ) == 20
        )
        #expect(
            TimelineTrackpadPanDirection.viewportX(
                forTouchX: 0,
                viewportWidth: 240,
                isInverted: true
            ) == 0
        )
        #expect(
            TimelineTrackpadPanDirection.viewportX(
                forTouchX: 240,
                viewportWidth: 240,
                isInverted: true
            ) == 240
        )
        #expect(
            TimelineTrackpadPanDirection.viewportX(
                forTouchX: 20,
                viewportWidth: 240,
                isInverted: false
            ) == 20
        )
    }

    @Test func trackpadPlayheadViewportXScalesToSharedTimelineWidth() {
        let scaled = TimelineTrackpadPanDirection.viewportX(
            forTouchX: 436,
            touchWidth: 872,
            viewportWidth: 1_016,
            isInverted: false
        )

        #expect(abs(scaled - 508) < 0.0001)
    }

    @Test func trackpadPanTranslationScalesToSharedTimelineWidth() {
        let translated = TimelineTrackpadPanDirection.logicalTranslation(
            forTouchTranslation: 100,
            touchWidth: 872,
            viewportWidth: 1_016
        )

        let expected = CGFloat(100) * (CGFloat(1_016) / CGFloat(872))
        #expect(abs(translated - expected) < 0.0001)
    }

    @Test func trackpadPanViewportDeltaPreservesPendingCarryoverForFirstVisualMove() {
        let delta = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: 13.5,
            touchWidth: 146.2,
            viewportWidth: 1_016,
            isInverted: false
        )

        let expected = CGFloat(13.5) * (CGFloat(1_016) / CGFloat(146.2))
        #expect(abs(delta - expected) < 0.0001)
    }

    @Test func trackpadPanViewportDeltaFlipsWithInvertedDirection() {
        let normal = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: 13.5,
            touchWidth: 146.2,
            viewportWidth: 1_016,
            isInverted: false
        )
        let inverted = TimelineTrackpadPanDirection.viewportDelta(
            forTouchTranslation: 13.5,
            touchWidth: 146.2,
            viewportWidth: 1_016,
            isInverted: true
        )

        #expect(inverted == -normal)
    }

    @Test func trackpadPlayheadDetailDragUsesOneThirdSensitivity() {
        let fullSensitivityFrame = TimelineTrackpadPanDirection.detailPlayheadFrame(
            anchorFrame: 600,
            viewportTranslationX: 90,
            contentWidth: 1_200,
            totalFrames: 1_200,
            sensitivity: 1
        )
        let detailFrame = TimelineTrackpadPanDirection.detailPlayheadFrame(
            anchorFrame: 600,
            viewportTranslationX: 90,
            contentWidth: 1_200,
            totalFrames: 1_200,
            sensitivity: 1.0 / 3.0
        )

        #expect(fullSensitivityFrame == 690)
        #expect(detailFrame == 630)
        #expect(NLEDragSkimmingPolicy.widgetPlayheadFrame(
            anchorFrame: 600,
            viewportTranslationX: 90,
            contentWidth: 1_200,
            totalFrames: 1_200,
            sensitivity: 1.0 / 3.0
        ) == 630)
    }

    @Test func trackpadNavigationFractionDeltaUsesQuarterWidthSensitivity() {
        let delta = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: 0.25
        )

        #expect(abs(delta - 0.0625) < 0.0001)
    }

    @Test func trackpadNavigationFractionDeltaScalesLinearlyWithTouchWidth() {
        let narrow = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: 0.25
        )
        let wide = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 800,
            sensitivity: 0.25
        )

        #expect(wide < narrow)
        #expect(abs(wide - 0.03125) < 0.0001)
    }

    @Test func trackpadNavigationSensitivitySettingScalesOnlyHorizontalPanMultiplier() {
        let baseSettings = EditorInterfaceSettings()
        let slowSettings = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: -16)
        let fastSettings = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: 16)
        let halfSpeedSettings = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: -4)
        let doubleSpeedSettings = EditorInterfaceSettings(trackpadHorizontalSensitivityStep: 8)
        let base = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * baseSettings.trackpadHorizontalSensitivityMultiplier
        )
        let slow = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * slowSettings.trackpadHorizontalSensitivityMultiplier
        )
        let fast = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * fastSettings.trackpadHorizontalSensitivityMultiplier
        )
        let halfSpeed = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * halfSpeedSettings.trackpadHorizontalSensitivityMultiplier
        )
        let doubleSpeed = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * doubleSpeedSettings.trackpadHorizontalSensitivityMultiplier
        )

        #expect(abs(base - 0.08) < 0.0001)
        #expect(abs(slow - base * slowSettings.trackpadHorizontalSensitivityMultiplier / baseSettings.trackpadHorizontalSensitivityMultiplier) < 0.0001)
        #expect(abs(halfSpeed - base * halfSpeedSettings.trackpadHorizontalSensitivityMultiplier / baseSettings.trackpadHorizontalSensitivityMultiplier) < 0.0001)
        #expect(abs(doubleSpeed - base * doubleSpeedSettings.trackpadHorizontalSensitivityMultiplier / baseSettings.trackpadHorizontalSensitivityMultiplier) < 0.0001)
        #expect(abs(fast - base * fastSettings.trackpadHorizontalSensitivityMultiplier / baseSettings.trackpadHorizontalSensitivityMultiplier) < 0.0001)
    }

    @Test func trackpadDefaultPanSensitivityUsesDampedBaseline() {
        let baseline = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: 0.32
        )
        let current = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
        )

        #expect(abs(current - baseline) < 0.0001)
    }

    @Test func trackpadFitToViewNavigationUsesFasterSensitivityMultiplier() {
        let base = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * TimelineTrackpadPanDirection.navigationSensitivityMultiplier(isFitToView: false)
        )
        let fitToView = TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * TimelineTrackpadPanDirection.navigationSensitivityMultiplier(isFitToView: true)
        )

        #expect(TimelineTrackpadPanDirection.navigationSensitivityMultiplier(isFitToView: false) == 1)
        #expect(
            TimelineTrackpadPanDirection.navigationSensitivityMultiplier(isFitToView: true)
                == TimelineTrackpadPanDirection.fitToViewNavigationSensitivityMultiplier
        )
        #expect(abs(fitToView - base * 1.5) < 0.0001)
    }

    @Test func trackpadFocusKeepsMovingTowardVisibleLeftEdgeAfterViewportPinsLeft() {
        let focusFrame = TimelineViewportState.trackpadFocusFrame(
            panStartContentOffsetX: 0,
            resolvedContentOffsetX: 0,
            panTranslationX: 700,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            totalFrames: 400
        )

        #expect(focusFrame == 0)
    }

    @Test func trackpadFocusLeavesLeftEdgeAtDragSpeedWithoutExtraRecentering() {
        let focusFrame = TimelineViewportState.trackpadFocusFrame(
            panStartContentOffsetX: 0,
            resolvedContentOffsetX: -250,
            panTranslationX: -250,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            totalFrames: 400
        )

        #expect(focusFrame == 75)
    }

    @Test func trackpadFocusKeepsMovingTowardVisibleRightEdgeAfterViewportPinsRight() {
        let focusFrame = TimelineViewportState.trackpadFocusFrame(
            panStartContentOffsetX: -3_000,
            resolvedContentOffsetX: -3_000,
            panTranslationX: -700,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            totalFrames: 400
        )

        #expect(focusFrame == 400)
    }

    @Test func trackpadFocusLeavesRightEdgeAtDragSpeedWithoutExtraRecentering() {
        let focusFrame = TimelineViewportState.trackpadFocusFrame(
            panStartContentOffsetX: -3_000,
            resolvedContentOffsetX: -2_750,
            panTranslationX: 250,
            viewportWidth: 1_000,
            contentWidth: 4_000,
            totalFrames: 400
        )

        #expect(focusFrame == 325)
    }

    @Test func settledTrackpadFocusResetsEndedPanTranslationBeforeNextDrag() {
        var state = TimelineViewportState(contentOffsetX: -1_500)
        let viewportWidth: CGFloat = 1_000
        let contentWidth: CGFloat = 4_000
        let playheadContentX: CGFloat = 2_000
        let totalFrames = 400
        let panTranslationX: CGFloat = 240

        state.beginPan(resolvedContentOffsetX: state.contentOffsetX)
        state.updatePan(
            translationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            playheadContentX: playheadContentX
        )
        let focusedDuringPan = state.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )

        state.endPan(
            translationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            playheadContentX: playheadContentX
        )

        let settledFocus = state.settledTrackpadFocusFrame(
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let staleFocus = state.trackpadFocusFrame(
            panTranslationX: panTranslationX,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )

        #expect(settledFocus == focusedDuringPan)
        #expect(staleFocus < settledFocus)
    }

    @Test func centeredPlaybackOffsetTracksCenterWhenPossibleAndClampsAtEdges() {
        let centered = TimelineViewportState.centeredPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 2_000
        )
        let early = TimelineViewportState.centeredPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 200
        )
        let late = TimelineViewportState.centeredPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 3_900
        )

        #expect(centered == -1_500)
        #expect(early == 300)
        #expect(late == -3_400)
    }

    @Test func selectedSegmentCenterOffsetTracksCenterWhenPossibleAndClampsAtEdges() {
        let centered = TimelineViewportState.centeredContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            contentX: 2_000
        )
        let early = TimelineViewportState.centeredContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            contentX: 200
        )
        let late = TimelineViewportState.centeredContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            contentX: 3_900
        )

        #expect(centered == -1_500)
        #expect(early == 300)
        #expect(late == -3_400)
    }

    @Test func globalCanvasNavigationCanCenterViewportOnDraggedFrame() {
        var state = TimelineViewportState()

        state.centerOnFrame(
            2_400,
            totalFrames: 4_800,
            viewportWidth: 1_000,
            contentWidth: 4_000
        )

        #expect(state.contentOffsetX == -1_500)
    }

    @Test func zoomAnchorKeepsPlayheadCenteredWhenScalingIn() {
        var state = TimelineViewportState(contentOffsetX: -100)

        state.centerOnScaledContentX(
            viewportWidth: 1_000,
            oldContentWidth: 2_000,
            newContentWidth: 4_000,
            contentX: 1_000
        )

        #expect(state.contentOffsetX == -1_500)
        #expect(CGFloat(2_000) + state.contentOffsetX == 500)
    }

    @Test func zoomAnchorKeepsPlayheadScreenPositionWhenScalingIn() {
        var state = TimelineViewportState(contentOffsetX: -100)

        state.centerOnScaledContentX(
            viewportWidth: 1_000,
            oldContentWidth: 2_000,
            newContentWidth: 4_000,
            contentX: 1_000,
            contentScreenX: 900
        )

        #expect(state.contentOffsetX == -1_100)
        #expect(CGFloat(4_000) * 0.5 + state.contentOffsetX == 900)
    }

    @Test func zoomAnchorKeepsPlayheadCenteredWhenScalingOut() {
        var state = TimelineViewportState(contentOffsetX: -1_500)

        state.centerOnScaledContentX(
            viewportWidth: 1_000,
            oldContentWidth: 4_000,
            newContentWidth: 2_000,
            contentX: 2_000
        )

        #expect(state.contentOffsetX == -500)
        #expect(CGFloat(1_000) + state.contentOffsetX == 500)
    }

    @Test func zoomAnchorKeepsPlayheadScreenPositionWhenScalingOut() {
        var state = TimelineViewportState(contentOffsetX: -1_100)

        state.centerOnScaledContentX(
            viewportWidth: 1_000,
            oldContentWidth: 4_000,
            newContentWidth: 2_000,
            contentX: 2_000,
            contentScreenX: 900
        )

        #expect(state.contentOffsetX == -100)
        #expect(CGFloat(2_000) * 0.5 + state.contentOffsetX == 900)
    }

    @Test func globalCanvasNavigationResetsViewportWhenTimelineFitsOnScreen() {
        var state = TimelineViewportState(contentOffsetX: -400)

        state.centerOnFrame(
            1_000,
            totalFrames: 4_000,
            viewportWidth: 1_000,
            contentWidth: 1_000
        )

        #expect(state.contentOffsetX == 0)
    }

    @Test func fitToViewResetReportsSettledStateForNoOpGlobalCanvasScrubs() {
        var state = TimelineViewportState()

        #expect(state.isSettledAtFit)
        state.resetToFit()
        #expect(state.isSettledAtFit)

        state.followPlayheadCentered(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 2_000
        )
        #expect(!state.isSettledAtFit)

        state.centerOnFrame(
            1_000,
            totalFrames: 4_000,
            viewportWidth: 1_000,
            contentWidth: 1_000
        )
        #expect(state.isSettledAtFit)
    }

    @Test func centeringSelectedContentReleasesPlaybackFollowState() {
        var state = TimelineViewportState(contentOffsetX: -900)
        state.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_600
        )
        state.centerOnContentX(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            contentX: 2_000
        )

        #expect(state.contentOffsetX == -1_500)

        state.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 2_020
        )

        #expect(state.contentOffsetX == -1_520)
    }

    @Test func selectionRevealKeepsVisibleTargetWithoutRecentering() {
        var state = TimelineViewportState(contentOffsetX: -500)

        state.revealContentRange(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            startContentX: 1_520,
            endContentX: 1_520,
            edgeInset: 120
        )

        #expect(state.contentOffsetX == -640)
        #expect(CGFloat(1_520) + state.contentOffsetX == 880)
        #expect(state.contentOffsetX != TimelineViewportState.centeredContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            contentX: 1_520
        ))
    }

    @Test func naturalPlaybackKeepsVisibleReleasedPlayheadFromJumpingToCenter() {
        let offset = TimelineViewportState.naturalPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: -900,
            playheadContentX: 1_600
        )

        #expect(offset == -1_100)
    }

    @Test func naturalPlaybackLocksToCenterAfterPlayheadCrossesCenter() {
        var state = TimelineViewportState(contentOffsetX: -900)
        state.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_200
        )
        state.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_500
        )
        state.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_600
        )

        #expect(state.contentOffsetX == -1_100)
        #expect(CGFloat(1_600) + state.contentOffsetX == 500)
    }

    @Test func naturalPlaybackRecentersImmediatelyWhenReleasedPlayheadStartsOffLeftEdge() {
        let offset = TimelineViewportState.naturalPlaybackContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: -1_500,
            playheadContentX: 900,
            previousPlayheadScreenX: 500,
            isCenterLocked: false
        )

        #expect(offset == -400)
        #expect(CGFloat(900) + offset == 500)
    }

    @Test func followPlayheadCenteredAvoidsRedundantUpdatesWhenOffsetIsUnchanged() {
        var state = TimelineViewportState(contentOffsetX: -1500)
        state.panStartContentOffsetX = -2000
        state.isPlaybackCenterLocked = false

        // Calculations center-offset for playhead 2000 (with viewport 1000, content 4000) yields -1500.
        // Since contentOffsetX is already -1500, it should return early.
        state.followPlayheadCentered(
            viewportWidth: 1000,
            contentWidth: 4000,
            playheadContentX: 2000
        )

        #expect(state.panStartContentOffsetX == -2000)
        #expect(state.isPlaybackCenterLocked == false)

        // Calling with a different playhead (e.g. 2100) will yield a different offset (-1600) and update state.
        state.followPlayheadCentered(
            viewportWidth: 1000,
            contentWidth: 4000,
            playheadContentX: 2100
        )

        #expect(state.contentOffsetX == -1600)
        #expect(state.panStartContentOffsetX == -1600)
        #expect(state.isPlaybackCenterLocked == true)
    }

    @Test func followPlayheadCenteredPixelAlignsOffsetWhenDisplayScaleIsProvided() {
        var state = TimelineViewportState(contentOffsetX: -1500)

        state.followPlayheadCentered(
            viewportWidth: 1000,
            contentWidth: 4000,
            playheadContentX: 2000.25,
            displayScale: 2
        )

        #expect(state.contentOffsetX == -1500.5)
        #expect(state.panStartContentOffsetX == -1500.5)
        #expect(state.isPlaybackCenterLocked == true)
        #expect(CGFloat(2000.25) + state.contentOffsetX == 499.75)
    }

    @Test func nudgeContentOffsetAppliesDeltaAndUpdatesPanAnchor() {
        var state = TimelineViewportState(contentOffsetX: -500)

        let consumed = state.nudgeContentOffset(
            by: -120,
            viewportWidth: 1_000,
            contentWidth: 4_000
        )

        #expect(state.contentOffsetX == -620)
        #expect(consumed == -120)
        #expect(state.panStartContentOffsetX == -620)
        #expect(state.isPlaybackCenterLocked == false)
    }

    @Test func nudgeContentOffsetClampsToScrollableBounds() {
        var state = TimelineViewportState(contentOffsetX: -3_300)

        let consumed = state.nudgeContentOffset(
            by: -500,
            viewportWidth: 1_000,
            contentWidth: 4_000
        )

        #expect(state.contentOffsetX == -3_500)
        #expect(consumed == -200)
        #expect(state.panStartContentOffsetX == -3_500)
    }
}
