import CoreGraphics
import Foundation
import TaptionCoreEngine

private struct BinarySubtitleInteractionRow {
    let id: UUID
    let isSilence: Bool
}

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
    let _: TouchWidgetTrackpadHistoryAction? =
        TouchWidgetTrackpadTapPolicy.historyAction(forTapTouchCount: 2)
    let _: TouchWidgetTrackpadMultiFingerTapResolution =
        TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
            touchCount: 3,
            isSecondNearbyTwoFingerTap: false
        )
    _ = TouchWidgetTrackpadTapPolicy.isTwoFingerTap(
        startCentroid: .zero,
        currentCentroid: CGPoint(x: 1, y: 1),
        startDistance: 40,
        currentDistance: 42,
        elapsedTime: 0.1
    )
    let _: TouchWidgetTrackpadSuppressedSequence = .doubleTap
    let _: TouchWidgetTrackpadSuppressedSequence = .playbackSearchModeToggle
    let _: TouchWidgetTrackpadInteractionMode = .singleFingerPending
    let terminalPhase: TouchWidgetTrackpadTerminalPhase = .cancelled
    let cancelledContext = TouchWidgetTrackpadCancelledTapCandidateContext(
        terminalPhase: terminalPhase,
        hasSuppressedSequence: false,
        activeTouchCount: 1,
        maximumTouchCount: 1,
        isSingleFingerPending: true,
        forcesMovementMode: false,
        isRecognizerAwaitingContinuation: true,
        isApplicationActive: true,
        timestamp: 0.1,
        touchBeganTimestamp: 0,
        travelDistanceSquared: 1
    )
    _ = TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
        cancelledContext
    )
    let systemDoubleTapContext = TouchWidgetTrackpadSystemDoubleTapContext(
        changedTouchCount: 1,
        tapCount: 2,
        activeTouchCount: 1,
        panTranslationX: 0,
        allowsCurrentMode: true
    )
    _ = TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
        systemDoubleTapContext
    )
    let tapToken = TouchWidgetTrackpadTapCandidateToken(rawValue: 1)
    let _: TouchWidgetTrackpadSingleTapCandidate = .init(
        token: tapToken,
        timestamp: 1,
        location: .zero
    )
    let completionKind: TouchWidgetTrackpadDoubleTapCompletionKind = .action
    let completion = TouchWidgetTrackpadDoubleTapCompletion(
        kind: completionKind,
        timestamp: 1,
        location: .zero
    )
    _ = TouchWidgetTrackpadCompletedDoubleTapDedupePolicy.isDuplicateAction(
        timestamp: 1.01,
        location: .zero,
        previous: completion
    )
    var tapSequence = TouchWidgetTrackpadTapSequenceState()
    let registeredToken = tapSequence.registerSingleTapCandidate(
        timestamp: 1,
        location: .zero
    )
    _ = tapSequence.matchesPendingDoubleTap(timestamp: 1.1, location: .zero)
    _ = tapSequence.consumePendingDoubleTap(timestamp: 1.1, location: .zero)
    if let registeredToken {
        _ = tapSequence.consumeSingleTapCandidate(token: registeredToken)
    }
    tapSequence.recordCompletedAction(timestamp: 1.1, location: .zero)
    tapSequence.recordFastSearchCompletion(timestamp: 1.2)
    _ = tapSequence.isDuplicateCompletedAction(timestamp: 1.15, location: .zero)
    _ = tapSequence.followsFastSearchCompletion(timestamp: 1.25)
    tapSequence.reset()
    var fastSearchTail = TouchWidgetTrackpadFastSearchTailState()
    fastSearchTail.begin(anchorX: 0, actionLocation: .zero)
    _ = fastSearchTail.displacement(currentX: 24)
    _ = fastSearchTail.engageFastSearch()
    let _: TouchWidgetTrackpadFastSearchTailCompletion =
        fastSearchTail.finish(recognizesTap: true)
    let _: TouchWidgetTrackpadCompletedDoubleTapRoute =
        TouchWidgetTrackpadCompletedDoubleTapRouting.route(
            presentation: .none,
            recognizesTap: true,
            didEngageFastSearch: false
        )
    var shuttleSession = TouchWidgetTrackpadShuttleSession()
    let _: TouchWidgetTrackpadShuttleBeginResult = shuttleSession.begin(
        fromFrame: 10,
        fps: 30,
        totalFrames: 100
    )
    let _: TouchWidgetTrackpadShuttleStepResult = shuttleSession.update(
        displacement: 24
    )
    let _: TouchWidgetTrackpadShuttleStepResult = shuttleSession.tick(
        deltaTime: 1 / 60
    )
    let _: TouchWidgetTrackpadShuttleEndResult? = shuttleSession.end()
    var jitterSession = TouchWidgetTrackpadPlayheadJitterSession.immediateResponse()
    jitterSession.reset(anchorFrame: 10)
    _ = jitterSession.filteredFrame(11, finished: false)
    var detentSession = TouchWidgetTrackpadFrameDetentSession()
    detentSession.begin(atFrame: 10)
    let _: TouchWidgetTrackpadFrameDetentDecision = detentSession.note(frame: 11)
    detentSession.end()
    let boundaryIndex = TouchWidgetSegmentBoundaryIndex(
        subtitleFrames: [10],
        clipFrames: [10]
    )
    var boundarySession = TouchWidgetTrackpadBoundarySession()
    boundarySession.begin(atFrame: 0, index: boundaryIndex)
    let _: TouchWidgetSegmentBoundaryCrossing = boundarySession.note(frame: 10)
    boundarySession.end()
    let _: TouchWidgetTrackpadTwoFingerGeometry? =
        TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
            first: .zero,
            second: CGPoint(x: 3, y: 4)
        )
    _ = TouchWidgetTrackpadTouchGeometry.clampedX(20, width: 10)
    _ = TouchWidgetTrackpadTouchGeometry.pinchMagnification(
        currentDistance: 50,
        startDistance: 100
    )
    _ = TouchWidgetTrackpadNavigationPolicy.relativePinchScale(
        targetScale: 4,
        baseScale: 2
    )
    _ = TouchWidgetTrackpadPanPolicy.viewportDelta(
        forTouchTranslation: 10,
        touchWidth: 100,
        viewportWidth: 200
    )
    var historySuppression = TouchWidgetTrackpadHistorySuppressionState()
    _ = historySuppression.suppress(currentTime: 1, duration: 1)
    _ = historySuppression.isSuppressed(touchCount: 2, currentTime: 1.5)
    _ = historySuppression.remainingDuration(at: 1.5)
    historySuppression.reset()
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
    let _: HomeRecentProjectTrackpadRoute =
        HomeRecentProjectTrackpadRouting.route(
            isHomeRecentListVisible: true,
            input: .doubleTap
        )
    let _: HomeRecentProjectTrackpadState? =
        HomeRecentProjectTrackpadRouting.trackpadState(
            isHomeRecentListVisible: true,
            entryCount: 3,
            highlightedIndex: 1
        )
    let _: SubtitleSplitTrackpadRoute =
        SubtitleSplitTrackpadHandleRouting.route(
            isSplitDialogPresented: true,
            input: .doubleTap
        )
    let _: VideoFrameJumpTrackpadRoute =
        VideoFrameJumpTrackpadRouting.route(
            isFrameJumpPopupPresented: true,
            input: .tap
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
    _ = PackagedLandscapeEditingZoomWidgetMetrics.buttonSize(
        slotSize: CGSize(width: 120, height: 28)
    )
    _ = TouchWidgetTrackpadDotPatternGeometry.centers(
        in: CGSize(width: 100, height: 100)
    )
    let controlAction: TouchWidgetTrackpadControlAction = .playback
    _ = controlAction.requiresLoadedVideo
    _ = controlAction.isInteractionEnabled(
        baseEnabled: true,
        isVideoLoaded: true,
        preservesKeyboardOnPress: false
    )
    let _: TouchWidgetTrackpadVoiceSurfaceState = .resolve(
        voiceScriptIsActive: false,
        hasVoiceScriptRecordingSegment: true,
        isSpeechSessionActive: nil,
        hasVoiceSpeechSession: true,
        isVoiceInputPanelVisible: false,
        isTouchWidgetPopupPresented: false
    )
    let intervals = TimelineIntervalIndex([(id: 1, start: 0, end: 10)])
    _ = intervals.first(containing: 5)
    if let candidateRange = intervals.candidateIndexRange(
        overlapping: 5...5
    ) {
        _ = intervals.interval(atSortedIndex: candidateRange.lowerBound)
    }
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
    let secondNLEClip = NLETimelineClip(
        id: "clip_2",
        trackID: "video_track_0",
        trackType: "video",
        trackOrder: 0,
        order: 1,
        timelineStartFrame: 60,
        timelineEndFrame: 120,
        sourceStartFrame: 0,
        sourceEndFrame: 60,
        sourceMediaFrameCount: 120,
        sourceFPS: 30,
        sourceInstanceID: "instance_2",
        isVideo: true
    )
    let transitionPair = NLEClipTransitionPair(
        leftClipID: nleClip.id,
        rightClipID: secondNLEClip.id
    )
    let transition = NLEClipTransition(
        leftClipID: transitionPair.leftClipID,
        rightClipID: transitionPair.rightClipID,
        kind: .dissolve,
        audioMode: .equalPower,
        durationFrames: 15
    )
    let futureTransitionKind = NLEClipTransition.Kind(rawValue: "futureWipe")!
    let futureTransitionAudio = NLEClipTransition.AudioMode(
        rawValue: "futureCurve"
    )!
    _ = futureTransitionKind.rawValue
    _ = futureTransitionKind.isKnown
    _ = futureTransitionAudio.rawValue
    _ = futureTransitionAudio.isKnown
    _ = NLEClipTransition.Kind.allCases
    _ = NLEClipTransition.AudioMode.allCases
    _ = transition.pair
    _ = transition.replacing(audioMode: .none, durationFrames: 10)
    let transitionParameter = NLETransitionEffectParameter(
        key: "easing",
        value: "linear"
    )!
    let transitionDetails = NLEClipTransitionDetails(
        pair: transition.pair,
        kind: transition.kind,
        framesBeforeEditPoint: 7,
        framesAfterEditPoint: 8,
        parameters: [transitionParameter]
    )
    let resolvedTransitionDetails: NLEResolvedClipTransitionDetails =
        NLEClipTransitionDetailsResolver.resolve(
            transitionDetails,
            for: transition
        )
    _ = NLEClipTransitionDetailsResolver.validatedIndex(
        [transitionDetails],
        matching: [transition]
    )
    _ = NLEClipTransitionDetailsResolver.failClosedExecutionIndex(
        [transitionDetails],
        matching: [transition]
    )
    _ = transitionDetails.schemaVersion
    _ = transitionDetails.durationFrames
    _ = transitionDetails.parameterValue(for: transitionParameter.key)
    _ = transitionDetails.replacing(framesBeforeEditPoint: 6)
    _ = resolvedTransitionDetails.details
    _ = resolvedTransitionDetails.usesLegacyCenteredFallback
    _ = resolvedTransitionDetails.isExecutable
    let transitionDescriptor: NLETransitionEffectDescriptor =
        NLETransitionEffectDispatch.effectDescriptor(for: transition.kind)!
    _ = NLETransitionEffectDispatch.allEffectDescriptors
    let transitionVideoFrame: NLETransitionVideoFramePlan? =
        NLETransitionEffectDispatch.videoFrame(
            kind: transition.kind,
            parameters: [],
            frameOffset: 1,
            durationFrames: 3
        )
    _ = transitionVideoFrame?.composite
    _ = NLETransitionEffectDispatch.hardCutFrame(
        frameOffset: 1,
        durationFrames: 3,
        framesBeforeEditPoint: 1
    ).composite
    _ = NLETransitionEffectDispatch.discreteProgress(
        frameOffset: 1,
        durationFrames: 3
    )
    _ = NLETransitionMaskPlan(
        field: .radial(centerX: 0.5, centerY: 0.5),
        edge: 0.5,
        feather: 0,
        invertsField: false
    ).rightWeight(x: 1, y: 1, width: 4, height: 4)
    _ = NLETransitionLumaKeyPlan(threshold: 0.5, slope: 2)
        .rightWeight(red: 1, green: 1, blue: 1)
    _ = NLETransitionRGBColor(wireValue: "0,0,0,1")
    _ = NLETransitionLayerPlacement.identity
    _ = NLETransitionEffectDispatch.resolvedParameters(
        for: transition,
        details: transitionDetails
    )
    _ = transitionDescriptor.kind
    _ = transitionDescriptor.videoStrategy.rawValue
    _ = transitionDescriptor.timelineMask
    _ = transitionDescriptor.supportsEqualPowerAudio
    _ = transitionDescriptor.allowedParameterKeys
    _ = transitionDescriptor.defaultParameters
    let transitionProjection: NLEClipTransitionProjection =
        NLEClipTransitionPlanner.project(
            clips: [nleClip, secondNLEClip],
            transitions: [transition]
        )
    let _: NLEProjectedTimelineClip? = transitionProjection.clips.first
    let _: NLEClipTransitionOverlap? = transitionProjection.overlaps.first
    let _: [NLEClipTransition] = transitionProjection.unsupportedTransitions
    let _: [NLEClipTransition] = transitionProjection.retainedTransitions
    let transitionMutation: NLEClipTransitionMutation =
        NLEClipTransitionPlanner.upserting(
            transition,
            for: transitionPair,
            in: [],
            clips: [nleClip, secondNLEClip]
        )
    _ = transitionMutation.appliedTransition
    _ = NLEClipTransitionPlanner.transitionsInvalidated(
        by: [secondNLEClip.id, nleClip.id],
        transitions: [transition]
    )
    _ = NLEClipTransitionPlanner.retainingValidTransitions(
        afterReorderingTo: [nleClip.id, secondNLEClip.id],
        transitions: [transition]
    )
    let _: NLETransitionSubtitleSplit? =
        NLEClipTransitionPlanner.subtitleSplit(range: 0..<30, atEditPoint: 15)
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
    _ = PackagedSubtitleSegmentLongPressPolicy.direction(for: 24)
    var arrowLongPress = PackagedSubtitleBoundaryArrowLongPressState()
    arrowLongPress.begin(allowsReorder: true)
    _ = arrowLongPress.promoteIfArmed()
    let subtitleRow = BinarySubtitleInteractionRow(id: UUID(), isSilence: true)
    let subtitleRange = PackagedSubtitleSegmentFrameRange(
        startFrame: 0,
        endFrame: 10
    )
    _ = PackagedSubtitleSegmentReorderPolicy.insertionIndex(
        rows: [subtitleRow],
        movingIndex: 0,
        cursorFrame: 0,
        direction: nil,
        includesSilenceRows: true,
        countsRightMoveByEndFrame: true,
        isSilence: \.isSilence,
        frameRange: { _ in subtitleRange }
    )
    _ = PackagedSubtitleSegmentReorderPolicy.reorder(
        rows: [subtitleRow],
        ranges: [subtitleRow.id: subtitleRange],
        movingIndex: 0,
        destinationIndex: 0,
        id: \.id,
        frameRange: { $0 },
        makeFrameRange: {
            PackagedSubtitleSegmentFrameRange(startFrame: $0, endFrame: $1)
        }
    )
    _ = PackagedSubtitleSegmentOperationPolicy.contract(for: .trim)
    var outsideDismiss = PackagedSubtitleOutsideDismissTouchState()
    _ = outsideDismiss.begin()
    outsideDismiss.end()
    _ = PackagedSubtitleSegmentVisualPolicy.resolve(
        isSilence: true,
        isPlayheadContained: true,
        isSelected: false,
        isEditing: false
    )
    let sweepRow = PackagedSubtitleOverwriteSweepRow(
        id: subtitleRow.id,
        sourceIndex: 0,
        frameRange: subtitleRange,
        isSilence: false
    )
    let sweepIndex = PackagedSubtitleOverwriteSweepIndex(
        rows: [sweepRow],
        anchorID: sweepRow.id
    )
    var sweepState = PackagedSubtitleOverwriteSweepState()
    _ = PackagedSubtitleOverwriteSweepPolicy.update(
        index: sweepIndex,
        state: &sweepState,
        targetRange: subtitleRange
    )
    _ = PackagedSubtitleSegmentEditPolicy.split(
        range: subtitleRange,
        at: 5
    )
    _ = PackagedSubtitleSharedSeamOwnershipPolicy.ownsStartSeam(
        segmentID: subtitleRow.id,
        previousSegmentID: nil,
        selectedSegmentID: subtitleRow.id
    )
    _ = TaptionCoreEngineVersion.contractTag
}
