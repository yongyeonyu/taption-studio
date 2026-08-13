import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct TimelineZoomStateTests {
    @Test func activeEditingSessionKeepsCurrentZoomWithoutNormalModeGate() {
        #expect(!TimelineEditingAvailabilityPolicy.isEditingAllowed(
            showsSegmentBlocks: true,
            zoomAllowsEditing: false,
            hasActiveEditingSession: false
        ))
        #expect(TimelineEditingAvailabilityPolicy.isEditingAllowed(
            showsSegmentBlocks: true,
            zoomAllowsEditing: false,
            hasActiveEditingSession: true
        ))
        #expect(!TimelineEditingAvailabilityPolicy.isEditingAllowed(
            showsSegmentBlocks: false,
            zoomAllowsEditing: true,
            hasActiveEditingSession: true
        ))
    }

    @Test func frameXCacheDiagnosticsNeverWriteAtPinchInputCadence() {
        #expect(
            TimelineFrameXCacheDiagnosticPolicy.shouldLog(
                lastUptime: nil,
                now: 10,
                isFirstRender: false,
                changesProjectTruth: false
            )
        )
        #expect(
            !TimelineFrameXCacheDiagnosticPolicy.shouldLog(
                lastUptime: 10,
                now: 10.004,
                isFirstRender: false,
                changesProjectTruth: false
            )
        )
        #expect(
            TimelineFrameXCacheDiagnosticPolicy.shouldLog(
                lastUptime: 10,
                now: 10.25,
                isFirstRender: false,
                changesProjectTruth: false
            )
        )
        #expect(
            TimelineFrameXCacheDiagnosticPolicy.shouldLog(
                lastUptime: 10,
                now: 10.004,
                isFirstRender: false,
                changesProjectTruth: true
            )
        )
    }

    @Test func readOnlyTimelineDismissesOnlyAnActiveEditingContext() {
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: false,
            preservesSoftwareKeyboardEditingSession: false
        ))
        #expect(TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: false
        ))
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: false,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: true
        ))
        #expect(!TimelineEditingAvailabilityPolicy.shouldDismissEditor(
            isEditingAllowed: true,
            hasEditingOrKeyboardContext: true,
            preservesSoftwareKeyboardEditingSession: false
        ))
    }

    @Test func timelineEditingStartsAtTrianglePresetAndContinuesToMaximumZoom() {
        let totalDuration: TimeInterval = 1_240
        let detailWindow: TimeInterval = 8
        let threshold = TimelineZoomState.timelineEditingScaleThreshold(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        )

        #expect(threshold == 155)
        // Owner 538: scales within 0.5% of the triangle threshold count as
        // editable — the project-open seed derives the preset from the
        // frame-quantized duration, which can sit a sub-frame short of this
        // raw-duration threshold. Only a genuinely wider overview zoom
        // (beyond the tolerance) stays read-only.
        #expect(!TimelineZoomState(scale: threshold * 0.99).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(TimelineZoomState(scale: threshold - 0.01).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(TimelineZoomState(scale: threshold).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
        #expect(TimelineZoomState(scale: TimelineZoomState.maximumScale).allowsTimelineEditing(
            totalDuration: totalDuration,
            detailWindowDuration: detailWindow
        ))
    }

    @Test func shortTimelineTrianglePresetAllowsEditingAtFitScale() {
        let state = TimelineZoomState()

        #expect(state.allowsTimelineEditing(totalDuration: 5, detailWindowDuration: 8))
    }

    @Test func displayedZoomPercentUsesSharedLogarithmicScale() {
        #expect(TimelineZoomState(scale: TimelineZoomState.fitScale).displayPercent == 0)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.49)).displayPercent == 49)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.50)).displayPercent == 50)
        #expect(TimelineZoomState(scale: pow(TimelineZoomState.maximumScale, 0.51)).displayPercent == 51)
        #expect(TimelineZoomState(scale: TimelineZoomState.maximumScale).displayPercent == 100)
    }

    @Test func pinchZoomClampsBetweenFitAndMaximumScale() {
        var state = TimelineZoomState()

        state.beginPinch()
        state.updatePinch(magnification: 8000)
        #expect(state.scale == TimelineZoomState.maximumScale)

        state = TimelineZoomState()
        state.beginPinch()
        state.updatePinch(magnification: 0.01)
        #expect(state.scale == TimelineZoomState.fitScale)
    }

    @Test func maximumZoomAllowsDeepFrameLevelInspection() {
        let state = TimelineZoomState(scale: 1_000)

        #expect(state.scale == 1_000)
        #expect(TimelineZoomState.maximumScale >= 4_800)
        #expect(TimelineZoomState.maximumContentWidth >= 960_000)
    }

    @Test func strongPinchInSnapsBackToFitView() {
        var state = TimelineZoomState(scale: 8)

        state.beginPinch()
        state.endPinch(magnification: CGFloat(TimelineZoomState.fitPinchThreshold - 0.01))

        #expect(state.isFitToView)
        #expect(state.contentWidth(fitting: 320) == 320)
    }

    @Test func moderatePinchInKeepsZoomedTimeline() {
        var state = TimelineZoomState(scale: 8)

        state.beginPinch()
        state.endPinch(magnification: 0.28)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)
    }

    @Test func fitPinchRequiresDeliberateTwoFingerCloseGesture() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endPinch(magnification: 0.24)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)

        state.beginPinch()
        state.endPinch(magnification: 0.18)

        #expect(state.isFitToView)
    }

    @Test func trackpadPinchCanUseLessSensitiveFitThreshold() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endPinch(magnification: 0.18, fitThreshold: 0.12)

        #expect(!state.isFitToView)
        #expect(state.scale > TimelineZoomState.fitScale)
    }

    @Test func detailedPinchMagnificationDampensRawFingerDistance() {
        let zoomIn = Double(TimelineZoomState.detailedPinchMagnification(1.5))
        let zoomOut = Double(TimelineZoomState.detailedPinchMagnification(0.5))

        #expect(zoomIn > 1)
        #expect(zoomIn < 1.25)
        #expect(zoomOut < 1)
        #expect(zoomOut > 0.70)
    }

    @Test func trackpadPinchSensitivityRespondsFasterThanDefaultDetailedPinch() {
        let defaultZoomIn = Double(TimelineZoomState.detailedPinchMagnification(1.5))
        let trackpadZoomIn = Double(
            TimelineZoomState.detailedPinchMagnification(
                1.5,
                sensitivity: TimelineTrackpadView.trackpadDetailedPinchSensitivity
            )
        )
        let defaultZoomOut = Double(TimelineZoomState.detailedPinchMagnification(0.5))
        let trackpadZoomOut = Double(
            TimelineZoomState.detailedPinchMagnification(
                0.5,
                sensitivity: TimelineTrackpadView.trackpadDetailedPinchSensitivity
            )
        )

        #expect(trackpadZoomIn > defaultZoomIn)
        #expect(trackpadZoomOut < defaultZoomOut)
    }

    @Test func detailedPinchUpdatesScaleMoreGraduallyThanRawMagnification() {
        var state = TimelineZoomState(scale: 4)

        state.beginPinch()
        state.updateDetailedPinch(magnification: 1.5)

        #expect(state.scale > 4)
        #expect(state.scale < 5)
    }

    @Test func detailedPinchUsesRawDistanceForDeliberateFitGesture() {
        var state = TimelineZoomState(scale: 6)

        state.beginPinch()
        state.endDetailedPinch(magnification: 0.18, fitThreshold: 0.12)
        #expect(!state.isFitToView)

        state.beginPinch()
        state.endDetailedPinch(magnification: 0.10, fitThreshold: 0.12)
        #expect(state.isFitToView)
    }

    @Test func contentWidthScalesFromViewportAndCapsForLowEndDevices() {
        let fit = TimelineZoomState(scale: 1)
        let zoomed = TimelineZoomState(scale: 4)
        let capped = TimelineZoomState(scale: TimelineZoomState.maximumScale)

        #expect(fit.contentWidth(fitting: 500) == 500)
        #expect(zoomed.contentWidth(fitting: 500) == 2_000)
        #expect(capped.contentWidth(fitting: 10_000) == TimelineZoomState.maximumContentWidth)
    }

    @Test func logicalPresentationWidthSurvivesNormalToEditingViewportChange() {
        var state = TimelineZoomState(scale: 4)
        let normalViewport: CGFloat = 1_200
        let editingViewport: CGFloat = 700

        state.preserveLogicalPresentationWidth(viewportWidth: normalViewport)

        #expect(state.logicalPresentationContentWidth == 4_800)
        #expect(state.contentWidth(fitting: normalViewport) == 4_800)
        #expect(state.contentWidth(fitting: editingViewport) == 4_800)
    }

    @Test func logicalPresentationWidthTracksZoomButNotViewport() {
        var state = TimelineZoomState(scale: 2)
        state.preserveLogicalPresentationWidth(viewportWidth: 1_000)
        #expect(state.contentWidth(fitting: 600) == 2_000)

        state.zoomToScale(3)
        #expect(state.contentWidth(fitting: 600) == 3_000)

        state.clearLogicalPresentationWidth()
        #expect(state.contentWidth(fitting: 600) == 1_800)
    }

    @Test func segmentToolZoomControlsSetExpectedScales() {
        var state = TimelineZoomState()

        state.zoomIn()
        #expect(state.scale == 1.5)

        state.zoomOut()
        #expect(state.isFitToView)

        state.setVisibleDuration(seconds: 10, totalDuration: 60)
        #expect(state.scale == 6)

        state.setVisibleDuration(seconds: 10, totalDuration: 8)
        #expect(state.isFitToView)
    }

    @Test func trianglePresetPureScaleMatchesTheVisibleDurationCommit() {
        let totalDuration: TimeInterval = 96
        let visibleSeconds: TimeInterval = 8
        let target = TimelineZoomState.triangleZoomScale(
            totalDuration: totalDuration,
            visibleSeconds: visibleSeconds
        )
        var state = TimelineZoomState(scale: 3)

        state.beginPinch()
        state.setVisibleDuration(
            seconds: visibleSeconds,
            totalDuration: totalDuration,
            probeSource: "test.trackpad_outward_fling"
        )

        #expect(target == 12)
        #expect(state.scale == target)
        #expect(!state.isPinchInteractionActive)
    }

    @Test func oneFrameRulerScaleFitsEveryFrameTickIntoViewportSpacing() {
        var state = TimelineZoomState()

        state.zoomToOneFrameRulerScale(totalFrames: 1_800, viewportWidth: 600)

        #expect(state.scale == 24)
        #expect(state.contentWidth(fitting: 600) == 14_400)
        let visibleRange = TimelineViewportLayout.make(
            viewportWidth: 600,
            currentFrame: 0,
            totalFrames: 1_800,
            zoomState: state
        )
            .visibleFrameRange(totalFrames: 1_800)
        let frameTicks = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: visibleRange,
            totalFrames: 1_800,
            fps: 30,
            width: 600
        )

        #expect(visibleRange.upperBound - visibleRange.lowerBound <= 75)
        #expect(frameTicks.count == visibleRange.upperBound - visibleRange.lowerBound)
    }

    @Test func oneFrameRulerScaleClampsToMaximumScale() {
        var state = TimelineZoomState()

        state.zoomToOneFrameRulerScale(totalFrames: 500_000, viewportWidth: 600)

        #expect(state.scale == TimelineZoomState.maximumScale)
        #expect(state.contentWidth(fitting: 600) == 2_880_000)
    }

    @Test func pinchInteractionFlagTracksGestureLifecycleAndSettlesOnDiscreteZoom() {
        var state = TimelineZoomState()
        #expect(!state.isPinchInteractionActive)

        state.beginPinch()
        #expect(state.isPinchInteractionActive)
        state.updatePinch(magnification: 2)
        #expect(state.isPinchInteractionActive)
        state.endPinch(magnification: 2)
        #expect(!state.isPinchInteractionActive)

        // Fit-threshold pinch end settles through fitToView.
        state.beginPinch()
        state.endPinch(magnification: 0.1)
        #expect(!state.isPinchInteractionActive)

        state.beginPinch()
        state.endDetailedPinch(magnification: 2)
        #expect(!state.isPinchInteractionActive)

        // Every discrete zoom mutation settles a dangling flag.
        state.beginPinch()
        state.zoomToScale(3)
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomIn()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomOut()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.fitToView()
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.setVisibleDuration(seconds: 10, totalDuration: 100)
        #expect(!state.isPinchInteractionActive)
        state.beginPinch()
        state.zoomToOneFrameRulerScale(totalFrames: 1_000, viewportWidth: 600)
        #expect(!state.isPinchInteractionActive)
    }

    @Test func gpuPinchPreviewDoesNotPublishScaleUntilFinalSample() {
        var state = TimelineZoomState(scale: 12)
        state.beginPinch()

        let previewScale = state.detailedPinchPreviewScale(
            magnification: 2,
            sensitivity: 0.56
        )

        #expect(previewScale > 12)
        #expect(state.scale == 12)
        #expect(state.isPinchInteractionActive)
        #expect(
            TimelineZoomState.contentWidth(
                forScale: previewScale,
                fitting: 1_024
            ) > state.contentWidth(fitting: 1_024)
        )

        state.endDetailedPinch(
            magnification: 2,
            sensitivity: 0.56
        )
        #expect(state.scale == previewScale)
        #expect(!state.isPinchInteractionActive)
    }

    @Test func gpuPinchEndPreviewMatchesFitThresholdCommit() {
        var state = TimelineZoomState(scale: 24)
        state.beginPinch()

        #expect(
            state.detailedPinchEndScale(
                magnification: 0.1,
                fitThreshold: 0.12,
                sensitivity: 0.56
            ) == TimelineZoomState.fitScale
        )

        state.endDetailedPinch(
            magnification: 0.1,
            fitThreshold: 0.12,
            sensitivity: 0.56
        )
        #expect(state.scale == TimelineZoomState.fitScale)
    }

    @Test func zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents() {
        // PR20 D3 harness contract: driving the real zoomIn() button from fit to
        // maximum yields exactly 22 scales at these displayed percentages.
        var state = TimelineZoomState()
        var scales: [Double] = [state.scale]
        while state.scale < TimelineZoomState.maximumScale {
            let previous = state.scale
            state.zoomIn()
            #expect(state.scale > previous)
            scales.append(state.scale)
        }
        let percents = scales.map { TimelineZoomState.displayPercent(forScale: $0) }

        #expect(scales.count == 22)
        #expect(percents == [
            0, 5, 10, 14, 19, 24, 29, 33, 38, 43, 48,
            53, 57, 62, 67, 72, 77, 81, 86, 91, 96, 100
        ])
        #expect(scales.first == TimelineZoomState.fitScale)
        #expect(scales.last == TimelineZoomState.maximumScale)
    }

    @Test func iPadZoomWidthContinuesChangingFromSeventySevenToOneHundredPercent() {
        let viewportWidth: CGFloat = 1_366
        var state = TimelineZoomState()
        var widthsByPercent: [(percent: Int, width: CGFloat)] = []
        while true {
            if state.displayPercent >= 77 {
                widthsByPercent.append(
                    (state.displayPercent, state.contentWidth(fitting: viewportWidth))
                )
            }
            guard state.scale < TimelineZoomState.maximumScale else { break }
            state.zoomIn()
        }

        #expect(widthsByPercent.map(\.percent) == [77, 81, 86, 91, 96, 100])
        for (previous, next) in zip(widthsByPercent, widthsByPercent.dropFirst()) {
            #expect(next.width > previous.width)
        }
        #expect(widthsByPercent.last?.width == viewportWidth * 4_800)
    }

    @Test func exactBenchmarkPercentRoundTripsThroughDisplayedZoomContract() {
        for percent in [0, 50, 100] {
            let scale = TimelineZoomState.scale(forDisplayPercent: percent)
            #expect(TimelineZoomState.displayPercent(forScale: scale) == percent)
        }
        #expect(TimelineZoomState.scale(forDisplayPercent: -1) == TimelineZoomState.fitScale)
        #expect(TimelineZoomState.scale(forDisplayPercent: 101) == TimelineZoomState.maximumScale)
        #expect(
            TimelineZoomState.requestedPhysicalBenchmarkDisplayPercent(
                environment: ["TAPTION_UI_TEST_TIMELINE_ZOOM_PERCENT": "50"]
            ) == 50
        )
        #expect(
            TimelineZoomState.requestedPhysicalBenchmarkDisplayPercent(
                environment: ["TAPTION_UI_TEST_TIMELINE_ZOOM_PERCENT": "invalid"]
            ) == nil
        )
    }

    @Test func zoomOutButtonSequenceFromMaximumToFitProducesExactDisplayedPercents() {
        // PR20 D3 harness contract: driving the real zoomOut() button from the
        // maximum anchor back to fit yields exactly 22 scales. This is NOT the
        // mirror of the zoomIn list — zoomOut divides from 4_800 while zoomIn
        // multiplies from 1.0, so the intermediate logarithmic percents differ.
        var state = TimelineZoomState(scale: TimelineZoomState.maximumScale)
        var scales: [Double] = [state.scale]
        while state.scale > TimelineZoomState.fitScale {
            let previous = state.scale
            state.zoomOut()
            #expect(state.scale < previous)
            scales.append(state.scale)
        }
        let percents = scales.map { TimelineZoomState.displayPercent(forScale: $0) }

        #expect(scales.count == 22)
        #expect(percents == [
            100, 95, 90, 86, 81, 76, 71, 67, 62, 57, 52,
            47, 43, 38, 33, 28, 23, 19, 14, 9, 4, 0
        ])
        #expect(scales.first == TimelineZoomState.maximumScale)
        #expect(scales.last == TimelineZoomState.fitScale)
    }

    @Test func interpolatingPlaybackTruthComesFromActualPlayingNotCenteredFollow() {
        // rev429 root-cause: the interpolating-playback truth is the ACTUAL
        // player isPlaying gated by the scrub-preview state — never the
        // historical centered-follow flag. Playing + not scrubbing is
        // interpolating in every fixed-center viewport mode.
        #expect(TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
            isActuallyPlaying: true,
            isScrubbing: false
        ))
        // A scrub-preview drag is never interpolating playback, even if the
        // player is technically still playing — the finger owns the frame.
        #expect(!TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
            isActuallyPlaying: true,
            isScrubbing: true
        ))
        // Paused: never interpolating.
        #expect(!TimelineScrubPlayheadRoutePolicy.isInterpolatingPlayback(
            isActuallyPlaying: false,
            isScrubbing: false
        ))
    }

    @Test func completeTimelineDefaultsToRetainedPresentationAfterPixelProof() {
        #expect(TimelineRetainedContentPresentationPolicy.defaultIsProven)
        #expect(TimelineLiveSurfacePresentationPolicy.usesRetainedHost(
            renderSpineEnabled: true,
            retainedContentPresentationProven:
                TimelineRetainedContentPresentationPolicy.defaultIsProven
        ))
        #expect(TimelineLiveSurfacePresentationPolicy.usesGPUResidentBaseSurface(
            contentWidth: 2_732,
            viewportWidth: 1_366,
            surfaceRole: "subtitle_frame_track"
        ))
        #expect(TimelineLiveSurfacePresentationPolicy.usesRetainedHost(
            renderSpineEnabled: true,
            retainedContentPresentationProven: true
        ))
        // A moving playhead alone is insufficient: the ruler, waveform, clips,
        // subtitle blocks and text must all have physical presentation proof.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: false
        ) == .localStateCommit)
        // Spine off (A/B lane): legacy @State commit is the only driver.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: false,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: true
        ) == .localStateCommit)
        // Only the explicit future A/B lane with complete-content proof may
        // suppress the executable local presentation.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: true
        ) == .retainedSpineLeaf)
        // Playback uses the same complete-timeline proof boundary.
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isActuallyPlaying: true,
            isScrubbing: false,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: false
        ) == .localStateCommit)
        #expect(TimelineScrubPlayheadRoutePolicy.route(
            renderSpineEnabled: true,
            isActuallyPlaying: true,
            isScrubbing: false,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: true
        ) == .retainedSpineLeaf)
    }

    @Test func legacyRenderClockSyncStaysLiveUntilCompleteContentIsProofed() {
        // rev429 fix: the legacy interpolating render clock is the proven visual
        // invalidation. A scrub/paused publish MUST keep syncing it until the
        // retained CALayer leaf is both live and executable-proofed. Skipping the
        // sync before that proof is exactly what froze the drag on rev428.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: true,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: false,
            retainedContentPresentationProven: false
        ) == true)
        // Spine off (A/B lane): legacy clock must keep syncing.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: false,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: false,
            retainedContentPresentationProven: false
        ) == true)
        // Playhead-only proof must not disable full-timeline presentation.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: true,
            isActuallyPlaying: false,
            isScrubbing: true,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: false
        ) == true)
        // Only complete physical proof may suppress the legacy clock.
        #expect(TimelineScrubPlayheadRoutePolicy.shouldSyncLegacyPlaybackRenderClock(
            renderSpineEnabled: true,
            isActuallyPlaying: true,
            isScrubbing: false,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: true
        ) == false)
        // A paused drag already publishes the exact frame through the
        // functional local-state path. The observable legacy clock must not
        // duplicate that visible invalidation for the same input.
        #expect(!TimelineScrubPlayheadRoutePolicy
            .shouldSyncLegacyPlaybackRenderClockForPositionPublish(
                renderSpineEnabled: true,
                isActuallyPlaying: false,
                isScrubbing: true,
                retainedPlayheadPresentationProven: false,
                retainedContentPresentationProven: false
            ))
        // Interpolating playback still uses the legacy clock while retained
        // complete-content presentation is unproved.
        #expect(TimelineScrubPlayheadRoutePolicy
            .shouldSyncLegacyPlaybackRenderClockForPositionPublish(
                renderSpineEnabled: true,
                isActuallyPlaying: true,
                isScrubbing: false,
                retainedPlayheadPresentationProven: false,
                retainedContentPresentationProven: false
            ))
    }

    @Test func fixedCenterPlaybackRefreshesMaterializedContentEveryHalfViewport() {
        let totalFrames = 101_555
        let viewportWidth: CGFloat = 1_824
        let contentWidth: CGFloat = viewportWidth * 240
        let interval = TimelinePlaybackContentWindowRefreshPolicy.frameInterval(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )

        #expect(interval == 212)
        #expect(!TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
            currentFrame: 6_876,
            anchorFrame: 6_665,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ))
        #expect(TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
            currentFrame: 6_877,
            anchorFrame: 6_665,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ))
        #expect(TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
            currentFrame: 6_453,
            anchorFrame: 6_665,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        ))
    }

    @Test func fixedCenterScrubKeepsOneViewportInsideRetainedWindow() {
        let totalFrames = 101_555
        let viewportWidth: CGFloat = 1_824
        let contentWidth: CGFloat = viewportWidth * 240
        let playbackInterval = TimelinePlaybackContentWindowRefreshPolicy.frameInterval(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth
        )
        let interactionInterval = TimelinePlaybackContentWindowRefreshPolicy.frameInterval(
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isInteractionActive: true
        )

        #expect(playbackInterval == 212)
        #expect(interactionInterval == 529)
        #expect(!TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
            currentFrame: 7_089,
            anchorFrame: 6_665,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isInteractionActive: true
        ))
        #expect(TimelinePlaybackContentWindowRefreshPolicy.shouldRefresh(
            currentFrame: 7_194,
            anchorFrame: 6_665,
            totalFrames: totalFrames,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            isInteractionActive: true
        ))
    }

    @Test func retainedPlaybackContentLayoutUsesBoundedMaterializationAnchor() {
        #expect(TimelinePlaybackContentLayoutFramePolicy.resolve(
            localMaterializationFrame: 6_700,
            legacyInterpolatedFrame: 5_591,
            isActuallyPlaying: true,
            isScrubbing: false,
            renderSpineEnabled: true,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: true
        ) == 6_700)
    }

    @Test func fallbackPlaybackContentLayoutKeepsLegacyInterpolatedFrame() {
        #expect(TimelinePlaybackContentLayoutFramePolicy.resolve(
            localMaterializationFrame: 6_700,
            legacyInterpolatedFrame: 6_712.5,
            isActuallyPlaying: true,
            isScrubbing: false,
            renderSpineEnabled: false,
            retainedPlayheadPresentationProven: true,
            retainedContentPresentationProven: false
        ) == 6_712.5)
    }

    @Test func stoppedContentLayoutUsesCommittedFrameOnFirstReleaseRender() {
        #expect(TimelinePlaybackContentLayoutFramePolicy.legacyFallbackFrame(
            localMaterializationFrame: 6_700,
            committedFrame: 7_194,
            isActuallyPlaying: false,
            isScrubbing: false,
            isMovementVisualActive: false,
            isInteractionActive: false
        ) == 7_194)
    }

    @Test func activeMovementContentLayoutKeepsRetainedLocalAnchor() {
        #expect(TimelinePlaybackContentLayoutFramePolicy.legacyFallbackFrame(
            localMaterializationFrame: 6_700,
            committedFrame: 5_591,
            isActuallyPlaying: false,
            isScrubbing: true,
            isMovementVisualActive: false,
            isInteractionActive: false
        ) == 6_700)
        #expect(TimelinePlaybackContentLayoutFramePolicy.legacyFallbackFrame(
            localMaterializationFrame: 6_700,
            committedFrame: 5_591,
            isActuallyPlaying: false,
            isScrubbing: false,
            isMovementVisualActive: true,
            isInteractionActive: false
        ) == 6_700)
        #expect(TimelinePlaybackContentLayoutFramePolicy.legacyFallbackFrame(
            localMaterializationFrame: 6_700,
            committedFrame: 5_591,
            isActuallyPlaying: false,
            isScrubbing: false,
            isMovementVisualActive: false,
            isInteractionActive: true
        ) == 6_700)
    }

    @Test func overscanWindowPrecomputesThreeViewportsAroundVisible() {
        // 100..<200 visible on a 1000-frame timeline: one viewport of overscan on
        // each side (span 100) → retained 0? no, 100-100=0..300.
        let window = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 100...200,
            totalFrames: 1_000
        )
        #expect(window.viewportFrameSpan == 100)
        #expect(window.leadingFrameCount == 100)
        #expect(window.trailingFrameCount == 100)
        #expect(window.retainedLowerFrame == 0)
        #expect(window.retainedUpperFrame == 300)
        #expect(window.retainedFrameRange == 0...300)
        #expect(window.retainedFrameCount == 300)
    }

    @Test func overscanWindowClampsAtTimelineEnds() {
        // Hard against the start: no leading overscan, still one viewport trailing.
        let atStart = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 0...80,
            totalFrames: 500
        )
        #expect(atStart.leadingFrameCount == 0)
        #expect(atStart.reachesTimelineStart)
        #expect(atStart.retainedUpperFrame == 160)
        // Hard against the end: no trailing overscan, still one viewport leading.
        let atEnd = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 420...500,
            totalFrames: 500
        )
        #expect(atEnd.trailingFrameCount == 0)
        #expect(atEnd.reachesTimelineEnd)
        #expect(atEnd.retainedLowerFrame == 340)
    }

    @Test func overscanWindowRefillsOnlyFarSideAfterBoundedThreshold() {
        // Retained 0...300 (visible 100...200, span 100). Threshold 0.5 → 50.
        let window = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 100...200,
            totalFrames: 1_000
        )
        // Translate a little forward, still deep inside the retained union: no
        // refill — the drag just translates retained content.
        #expect(window.refillSide(forVisibleFrameRange: 130...230) == .none)
        // Push the trailing edge near the retained end (trailing margin < 50):
        // refill the trailing far side only.
        #expect(window.refillSide(forVisibleFrameRange: 240...290) == .trailing)
        // Push the leading edge near the retained start (leading margin < 50):
        // refill the leading far side only.
        let midWindow = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 400...500,
            totalFrames: 1_000
        )
        // Retained 300...600. Move leading edge to 330 (margin 30 < 50).
        #expect(midWindow.refillSide(forVisibleFrameRange: 330...430) == .leading)
        // At the timeline start the leading side can never refill further.
        let startWindow = TimelineViewportOverscanWindow.make(
            visibleFrameRange: 0...100,
            totalFrames: 1_000
        )
        #expect(startWindow.refillSide(forVisibleFrameRange: 0...100) == .none)
    }

    @Test func viewportSeedsTheFirstRetainedMaterializationAtTheCommittedFrame() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineViewportCanvas.swift"
            ),
            encoding: .utf8
        )
        let initializer = try #require(
            source.range(of: "init(\n        videoState: VideoPresentationState,")
        )
        let initializerBody = source[initializer.lowerBound...].prefix(7_000)

        #expect(initializerBody.contains("self._localPlayheadFrame = State("))
        #expect(initializerBody.contains("initialValue: Double(videoState.currentFrame)"))
        #expect(initializerBody.contains("self._contentWindowRefreshAnchorFrame = State("))
        #expect(initializerBody.contains("initialValue: videoState.currentFrame"))
    }

    @Test func cancelPinchSettlesInteractionFlagWithoutChangingScale() {
        var state = TimelineZoomState()
        state.zoomToScale(3)

        // System cancellation: no onEnded, the cancel path must clear the
        // flag or the movement fast path freezes forever.
        state.beginPinch()
        state.updateDetailedPinch(magnification: 2)
        let midGestureScale = state.scale
        state.cancelPinch()
        #expect(!state.isPinchInteractionActive)
        #expect(state.scale == midGestureScale)

        // A subsequent pinch starts from the settled scale.
        state.beginPinch()
        #expect(state.isPinchInteractionActive)
        state.updatePinch(magnification: 1)
        #expect(state.scale == midGestureScale)
        state.endPinch(magnification: 1)
        #expect(!state.isPinchInteractionActive)
    }
}
