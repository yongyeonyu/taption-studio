import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Compile-only external-client fixture for the frozen XCFramework contract.
/// The build script typechecks this file against each framework slice, never
/// the local package module or an `@testable` import.
func verifyTaptionCoreEngineBinaryConsumer() {
    let result = WaveformPeaks.downsample(
        [-1, 0.5, 0.25, -0.75],
        sampleRate: 4,
        pointsPerSecond: 2,
        duration: 1
    )
    _ = result.duration
    _ = result.waveform
    _ = WaveformPeaks.normalize(result.waveform)
    _ = WaveformPeaks.displayDownsample(result.waveform, maxPoints: 1)
    _ = WaveformPeakPersistenceCapPolicy.persistedPeakBytes(peakCount: 2)
    _ = PlaybackRefreshRatePolicy.observerFPS(forSourceFPS: 29.97, displayFPS: 120)
    let rate = FrameTimeQuantizer.rate(for: 29.97)
    _ = FrameTimeQuantizer.frame(for: 1, rate: rate)
    let xTransform = PackagedTimelineFrameXTransform(
        contentWidth: 100,
        totalFrames: 100
    )
    _ = xTransform.contentFrame(atContentX: 50)
    _ = GlobalCanvasPresentationGeometry.playheadX(
        playheadFrame: 50,
        canvasBounds: CGRect(x: 0, y: 0, width: 100, height: 20),
        totalFrames: 100
    )
    _ = GlobalCanvasMarkerHitPolicy.nearestMarkerFrame(
        at: CGPoint(x: 50, y: 0),
        canvasSize: CGSize(width: 100, height: 20),
        totalFrames: 100,
        markerFrames: [50]
    )
    _ = GlobalCanvasPreviewFramePolicy.frame(
        navigationFocusFrame: 75,
        currentFrame: 50,
        totalFrames: 100,
        followsPlaybackCentered: false
    )
    _ = TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
        elapsedTime: 0.18,
        travelDistanceSquared: 0
    )
    _ = TouchWidgetTrackpadLongPressPolicy.shouldBeginShuttle(
        elapsedTime: 0.18,
        travelDistanceSquared: 0
    )
    let singleFingerDecision: TouchWidgetTrackpadSingleFingerGestureDecision =
        TouchWidgetTrackpadGesturePolicy.singleFingerDecision(
        startPoint: .zero,
        currentPoint: CGPoint(x: 1, y: 0),
        elapsedTime: 0.18
    )
    _ = singleFingerDecision
    let twoFingerTrace: TouchWidgetTrackpadTwoFingerDecisionTrace =
        TouchWidgetTrackpadGesturePolicy.twoFingerDecisionTrace(
            startCentroid: .zero,
            currentCentroid: CGPoint(x: 0, y: 20),
            startDistance: 100,
            currentDistance: 100
        )
    let _: TouchWidgetTrackpadTwoFingerGestureDecision = twoFingerTrace.decision
    let _: TouchWidgetPlayheadHandleDragIntent =
        TouchWidgetTrackpadGesturePolicy.playheadHandleDragIntent(
            translation: CGSize(width: 20, height: 0)
        )
    let _: TouchWidgetTrackpadPresentationTapDecision =
        TouchWidgetTrackpadGesturePolicy.presentationTapDecision(
            presentationClaimsTaps: true,
            contactDuration: 0.1,
            secondsSinceScrubEnded: nil
        )
    let _ = TouchWidgetTrackpadTapTiming.notObserved.decisionWindow
    _ = TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: 24)
    _ = TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
        previousSignedStep: 0,
        currentSignedStep: 1
    )
    _ = TouchWidgetTrackpadPreciseScrubPolicy.pointsPerFrame(base: 8, rate: 0.5)
    _ = TouchWidgetTrackpadShuttleAudioRatePolicy.effectiveRate(
        shuttleRate: 2,
        frame: 10,
        totalFrames: 100
    )
    _ = HomeRecentProjectTrackpadRouting.targetIndex(
        anchorIndex: 1,
        translationY: 32,
        visibleEntryCount: 5
    )
    let popupState: PackagedTouchWidgetPopupInteractionState = .subtitleSplitPresented
    let popupDestination: PackagedTouchWidgetTrackpadFrameDestination =
        popupState.trackpadFrameDestination
    let _: PackagedTouchWidgetTrackpadGestureRoute =
        PackagedTouchWidgetTrackpadGestureRoute.resolve(
            destination: popupDestination,
            claimsSubtitleSplitHandle: false,
            claimsHomeRecentList: false
        )
    _ = TouchWidgetTrackpadMeasuredTouchPolicy.chronological([
        .init(timestamp: 1, location: .zero)
    ])
    let _: TouchWidgetTrackpadMeasuredTouchSample = .init(
        timestamp: 1,
        location: .zero
    )
    var pinchTracker = TouchWidgetTrackpadPinchMotionTracker()
    pinchTracker.reset(timestamp: 0)
    pinchTracker.record(magnification: 1.30, timestamp: 0.1)
    let pinchMetrics = pinchTracker.release(
        magnification: 1.40,
        timestamp: 0.15
    )
    let _: TouchWidgetTrackpadPinchReleaseMetrics = pinchMetrics
    let _: TouchWidgetTrackpadPinchFlingDestination =
        TouchWidgetTrackpadPinchFlingPolicy.destination(for: pinchMetrics)
    _ = TouchWidgetTrackpadPredictedTouchPolicy.previewPoint(
        actual: .zero,
        coalesced: CGPoint(x: 1, y: 0),
        predicted: nil
    )
    let _: TouchWidgetDraftDismissTarget =
        TouchWidgetDraftDismissPolicy.dismissTarget(
            hasSilencePlayheadAddDraft: false,
            hasSubtitleSplitDraft: true
        )
    let _: TouchWidgetTrackpadSpecialMode =
        TouchWidgetTrackpadControlColumnPolicy.specialMode(
            isVoiceScriptStyleMode: true,
            isVoiceSessionRecording: false
        )
    _ = TouchWidgetTrackpadControlColumnPolicy.speechPanelWidth(
        specialAreaWidth: 80,
        mainTrackpadWidth: 400
    )
    _ = TouchWidgetTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
        voiceScriptIsActive: false,
        hasVoiceSpeechSession: true,
        isVoiceInputPanelVisible: false
    )
    _ = TouchWidgetTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
        isTouchWidgetPopupPresented: true,
        isSpecialAreaPopupVisible: true
    )
    _ = TouchWidgetTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
        isSpeechSessionActive: nil,
        hasVoiceScriptRecordingSegment: true
    )
    _ = TouchWidgetTrackpadVoiceSurfacePolicy.showsSpeechPanel(
        hasVoiceSpeechSession: true
    )
    _ = PackagedVideoCanvasCenterSnapPolicy.snap(
        candidate: CGPoint(x: 5, y: 5),
        axis: .both
    )
    _ = PackagedTimelineTrackpadSurfaceLayout(
        totalSize: CGSize(width: 360, height: 240)
    )
    let intervals = TimelineIntervalIndex([(id: 1, start: 0, end: 10)])
    _ = intervals.first(containing: 5)
    let nleClip = NLETimelineClip(
        id: "clip",
        trackID: "video_track_0",
        trackType: "video",
        trackOrder: 0,
        order: 0,
        timelineStartFrame: 0,
        timelineEndFrame: 60,
        sourceStartFrame: 0,
        sourceEndFrame: 60,
        sourceMediaFrameCount: 120,
        sourceFPS: 30,
        sourceInstanceID: "instance",
        isVideo: true
    )
    _ = nleClip.timelineFrameCount
    _ = nleClip.sourceFrameCount
    _ = nleClip.containsTimelineFrame(30)
    _ = nleClip.remapped(order: 1)
    let nleIndex = NLETimelineIndex(clips: [nleClip])
    _ = nleIndex.clipCount
    _ = nleIndex.videoClipCount
    _ = nleIndex.totalFrames
    _ = nleIndex.clip(id: "clip")
    _ = nleIndex.videoClipID(at: 30)
    _ = nleIndex.videoClip(at: 30)
    _ = NLETrackIdentity(id: "video_track_0", type: "video", order: 0)
    _ = nleClip.trackIdentity
    let nleTrimResult = NLETrimResult(
        clipID: "clip",
        clips: [nleClip],
        edge: .leading,
        direction: .shorten,
        appliedFrameDelta: 1,
        timelineStartFrame: 0,
        timelineEndFrame: 59,
        timelineTotalFrames: 59
    )
    let nleCutResult = NLECutResult(
        originalClipID: "clip",
        rightClipID: "clip_cut_30",
        clips: [nleClip],
        splitFrame: 30,
        timelineTotalFrames: 60
    )
    let nleMoveResult = NLEMoveResult(
        movedClipID: "clip",
        displacedClipID: "other",
        direction: .next,
        fromIndex: 0,
        toIndex: 1,
        clips: [nleClip],
        timelineStartFrame: 0,
        timelineEndFrame: 60,
        timelineTotalFrames: 60
    )
    let nleDeleteResult = NLEDeleteResult(
        deletedClipID: "clip",
        clips: [],
        focusedClipID: nil,
        focusFrame: 0,
        timelineTotalFrames: 0
    )
    let nleCommands: [NLESingleVideoTrackCommand] = [
        .trim(
            clipID: "clip",
            edge: .trailing,
            direction: .lengthen,
            frameDelta: 1,
            minimumFrameCount: 1
        ),
        .addCut(clipID: "clip", timelineFrame: 30, minimumSideFrames: 1),
        .move(clipID: "clip", direction: .previous),
        .moveToIndex(clipID: "clip", sameTrackIndex: 0),
        .delete(clipID: "clip")
    ]
    let nleOutcomes: [NLESingleVideoTrackOutcome] = [
        .trimmed(nleTrimResult),
        .cutAdded(nleCutResult),
        .moved(nleMoveResult),
        .deleted(nleDeleteResult)
    ]
    let nleFailures: [NLESingleVideoTrackFailure] = [
        .noVideoTrack,
        .multipleVideoTracks,
        .duplicateClipIdentifier,
        .targetIsNotVideoClip,
        .invalidClipRange,
        .overlappingClips,
        .operationUnavailable,
        .outputInvariantViolation
    ]
    _ = nleTrimResult.clipID
    _ = nleTrimResult.edge
    _ = nleTrimResult.direction
    _ = nleTrimResult.appliedFrameDelta
    _ = nleTrimResult.timelineStartFrame
    _ = nleTrimResult.timelineEndFrame
    _ = nleTrimResult.timelineTotalFrames
    _ = nleCutResult.originalClipID
    _ = nleCutResult.rightClipID
    _ = nleCutResult.splitFrame
    _ = nleCutResult.timelineTotalFrames
    _ = nleMoveResult.movedClipID
    _ = nleMoveResult.displacedClipID
    _ = nleMoveResult.direction
    _ = nleMoveResult.fromIndex
    _ = nleMoveResult.toIndex
    _ = nleMoveResult.timelineStartFrame
    _ = nleMoveResult.timelineEndFrame
    _ = nleMoveResult.timelineTotalFrames
    _ = nleDeleteResult.deletedClipID
    _ = nleDeleteResult.focusedClipID
    _ = nleDeleteResult.focusFrame
    _ = nleDeleteResult.timelineTotalFrames
    _ = nleCommands
    _ = nleOutcomes.map(\.clips)
    _ = nleFailures
    _ = NLESingleVideoTrackEngine.apply(
        .addCut(clipID: "clip", timelineFrame: 30, minimumSideFrames: 1),
        to: [nleClip],
        timelineFPS: 30
    )
    _ = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
    _ = AdaptiveCacheByteAllocationPolicy.byteLimit(
        for: .waveformPeaks,
        totalBudgetBytes: 10_000
    )
    _ = SubtitleRippleTimingPolicy.move(
        currentStartFrame: 10,
        currentEndFrame: 20,
        requestedStartFrame: 15
    )
    var smoother = SubtitleDragFrameSmoother.wholeSegmentMove()
    smoother.reset(anchorFrame: 10)
    _ = smoother.filteredFrame(12)
    let snapCandidates = [
        SubtitleSnapFrameCandidate(frame: 10, kind: "subtitle")
    ]
    _ = SubtitleFrameSnapping.resolve(
        requestedFrame: 9,
        candidates: snapCandidates,
        minimumFrame: 0,
        maximumFrame: 20,
        thresholdFrames: 2
    )
    _ = SubtitleFrameSnapping.deduplicatedCandidateOffsets(snapCandidates)
    let carryOverBudget = SubtitleTimelineStaticSurfaceCarryOverPolicy
        .carryOverByteBudget(roleByteLimit: 8_000_000)
    _ = SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
        keysMatch: true,
        isFirstResolvePass: true,
        byteBudget: carryOverBudget
    )
    _ = SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
        byteCount: 1_000,
        byteBudget: carryOverBudget
    )
    _ = WaveformRetainedPageSettleHoldRule.armsHold(
        isMoving: true,
        isInteractionActive: true
    )
    _ = WaveformRetainedPageSettleHoldRule.isHolding(
        lastMotionAt: 1,
        stationarySampleCount: 0,
        now: 1.1
    )
    _ = WaveformRasterSafeWindowPolicy.rasterSafeWindow(
        WaveformRasterPixelWindow(startX: 0, width: 3_000),
        contentOffsetX: 0,
        viewportWidth: 1_000,
        contentWidth: 20_000,
        displayScale: 2
    )
    _ = WaveformRasterSafeWindowPolicy.rasterSafeTiles(
        WaveformRasterPixelWindow(startX: 0, width: 9_000),
        displayScale: 2
    )
    _ = WaveformRasterSafeWindowPolicy.isRasterSafe(width: 100, displayScale: 2)
    _ = WaveformRasterSafeWindowPolicy.rasterSafeWidth(
        viewportWidth: 1_000,
        displayScale: 2
    )
    let retainedPresentation = WaveformRetainedPagePlan.exactPresentation(
        window: WaveformRetainedPageWindow(originX: 500, width: 4_000),
        contentOffsetX: -1_000
    )
    _ = retainedPresentation.window
    _ = retainedPresentation.contentOffsetX
    _ = retainedPresentation.pageLocalTranslationX
    _ = retainedPresentation.hostTranslationX
    _ = retainedPresentation.correctionX
    _ = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
    _ = TrackpadFrameDetentMetrics.stepDelta(translation: 32)
    _ = TrackpadFrameDetentMetrics.hapticTickCount(detentCount: 3)
    _ = TouchWidgetTrackpadPresentationPolicy.presentation(
        isSubtitleSplitPresented: false,
        isVideoFrameJumpPresented: true,
        isHomeRecentListVisible: false
    )
    _ = SubtitleSplitTrackpadHandleRouting.route(
        isSplitDialogPresented: true,
        input: TouchWidgetTrackpadInputKind.drag
    )
    _ = SubtitleSplitTrackpadHandleRouting.targetCursor(
        anchorCursor: 0,
        translationX: 32,
        textLength: 10
    )
    _ = VideoFrameJumpTrackpadRouting.route(
        presentation: TouchWidgetTrackpadPresentation.videoFrameJump,
        input: .tap
    )
    _ = VideoFrameJumpTrackpadRouting.targetFrame(
        anchorFrame: 0,
        translationX: 32,
        totalFrames: 10
    )
    _ = VideoFrameJumpTrackpadRouting.allowsDebouncedCancel(
        scheduledPresentation: UUID(),
        presentedPresentation: nil
    )
    let popupPlacement = PackagedTouchWidgetPopupPlacementPolicy(
        containerSize: CGSize(width: 1_024, height: 768),
        keyboardHeight: 300
    )
    _ = popupPlacement.availableRect
    _ = popupPlacement.contentMaxSize(for: "split")
    _ = popupPlacement.separatedFromKeyboard(contentFrame: .zero)
    let stageProbe = VideoSurfaceDragOwnershipGeometry.StageProbe(
        localPoint: CGPoint(x: 1, y: 1),
        bounds: CGRect(x: 0, y: 0, width: 10, height: 10),
        isEnabled: true,
        trailingExclusionWidth: 0,
        bottomCornerExclusionSize: 0
    )
    _ = VideoSurfaceDragOwnershipGeometry.claimIndex(among: [stageProbe])
    _ = VideoSurfaceDragOwnershipGeometry.refusal(among: [stageProbe])
    _ = VideoSurfaceDragOwnershipGeometry.claimPoint(
        touchDownWindowPoint: nil,
        liveWindowPoint: CGPoint(x: 1, y: 1),
        activeTouchCount: 0
    )
    _ = VideoSurfaceDragOwnershipGeometry.enablement(
        isVideoLoaded: true,
        isCanvasControlsPresented: false,
        isCanvasAdjustModeActive: false
    )
    let statusLayout = BottomMenuStatusLineLayout(
        fontSize: 11,
        lineHeight: 12,
        lineSpacing: 1
    )
    _ = BottomMenuStatusStripPlacementPolicy.stripCenterY(
        stripHeight: BottomMenuStatusStripPlacementPolicy.stripHeight(
            stackHeight: statusLayout.stackHeight(forLineCount: 3)
        ),
        bandHeight: 44,
        transportTopY: -20,
        transportBottomY: 20
    )
    _ = BottomMenuStatusStripPlacementPolicy.groupCenterY(inFooterBandHeight: 44)
    _ = BottomMenuStatusStripPlacementPolicy.stripWidth(bandWidth: 400)
    _ = BottomMenuStatusStripPlacementPolicy.stripCenterX(bandWidth: 400)
    let inkColor = PencilInkColorMath.color(
        hue: 200,
        saturation: 0.8,
        value: 0.9
    )
    _ = inkColor.hexString
    _ = PencilInkColorMath.contrastRatio(of: inkColor, on: inkColor)
    _ = PencilInkColorMath.channelDistance(inkColor, inkColor)
    _ = PencilInkColorMath.hueDistanceDegrees(10, 200)
    _ = UISurfaceVisibilityCheckRule.visibleExpected(
        mounted: true,
        contentReady: true,
        frameWidth: 10,
        frameHeight: 10
    )
    _ = UISurfaceVisibilityCheckRule.phaseName(epoch: 0)
    _ = SpeakerDiarizationSeparationPolicy.confidence(
        clusterScore: 0.2,
        clusterCount: 2,
        minorityWindowShare: 0.4
    )
    _ = SpeakerDiarizationSeparationPolicy.minorityWindowShare(labels: [0, 1])
    _ = TaptionCoreEngineVersion.contractTag
}
