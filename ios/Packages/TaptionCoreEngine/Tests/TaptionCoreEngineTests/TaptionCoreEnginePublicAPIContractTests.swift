import CoreGraphics
import Foundation
import Testing
import TaptionCoreEngine

/// Client-facing checks intentionally import the package without `@testable`.
/// If a public symbol is accidentally narrowed or removed, this suite fails at
/// compile time instead of allowing the app's same-module tests to hide it.
@Suite("TaptionCoreEngine public API contract")
struct TaptionCoreEnginePublicAPIContractTests {
    private struct ClientSubtitleRow {
        let id: UUID
        let silence: Bool
    }

    @Test func packageVersionUsesTheCanonicalEngineTag() {
        #expect(
            TaptionCoreEngineVersion.current.range(
                of: #"^\d{2}\.\d{2}\.\d{2}$"#,
                options: .regularExpression
            ) != nil
        )
        #expect(
            TaptionCoreEngineVersion.contractTag
                == "engine-v\(TaptionCoreEngineVersion.current)"
        )
    }

    @Test func widgetRepositionRulesArePublic() {
        var mode = PackagedWidgetRepositionModeState()
        mode.activate(.playbackWidget)
        mode.updateResolution(PackagedWidgetRepositionGesturePolicy.candidateResolution(
            translation: 90, destinationOffsets: [100]
        ))
        #expect(mode.isActive(.playbackWidget))
        #expect(mode.snapState == .snapped)
        #expect(mode.candidateIndex == 0)
        #expect(PackagedWidgetRepositionGesturePolicy.commitsOnRelease(mode.snapState))
        mode.deactivate()
        #expect(!mode.isActive)
    }

    @Test func keyboardToolbarPlacementIsPublicAndKeepsItsPersistedKeys() throws {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let home = CGRect(x: 272, y: 200, width: 256, height: 56)
        let dropped = home.offsetBy(dx: -200, dy: 250)
        let placement = try #require(PackagedSubtitleKeyboardToolbarPlacementPolicy.releasedPlacement(
            dropped: dropped, home: home, bounds: bounds
        ))
        #expect(PackagedSubtitleKeyboardToolbarPlacementPolicy.frame(
            home: home, placement: placement, bounds: bounds
        ) == dropped)
        let stored = Data(#"{"unitCenterX":0.25,"unitCenterY":0.75}"#.utf8)
        #expect(try JSONDecoder().decode(PackagedSubtitleKeyboardToolbarPlacement.self, from: stored)
                == PackagedSubtitleKeyboardToolbarPlacement(unitCenterX: 0.25, unitCenterY: 0.75))
    }

    @Test func queueProgressSummaryIsPublic() {
        var summary = PackagedBatchCaptionQueueProgressSummary()
        summary.include(outcome: .succeeded, duration: 10, processingSeconds: 20)
        summary.include(outcome: .pending, duration: 5, processingSeconds: 0, isActive: true)
        #expect(summary.totalCount == 2)
        #expect(summary.overallProgress(activeFraction: 0.25) == 0.625)
        #expect(summary.estimatedRemainingSeconds(activeFraction: 0.25) == 7.5)
    }

    @Test func queuePlacementAndMediaFormattingArePublic() {
        let layout = PackagedBatchCaptionQueuePanelLayout.resolve(
            container: CGRect(x: 0, y: 0, width: 500, height: 100),
            transportFrames: [], controlColumnWidth: 0, prefersTrailing: false,
            isCollapsed: false, gap: 8, minimumTouchHeight: 44
        )
        #expect(layout.frame == CGRect(x: 10, y: 0, width: 480, height: 100))
        #expect(layout.collapsedHeight == 44)
        #expect(PackagedBatchCaptionQueueMediaFormatting.duration(60.9) == "1:01")
        #expect(PackagedBatchCaptionQueueMediaFormatting.fps(29.97) == "29.97")
    }

    @Test func transitionIdentityAndUnsupportedProjectionArePublic() throws {
        let futureKind = try #require(
            NLEClipTransition.Kind(rawValue: "futureWipe")
        )
        let futureAudio = try #require(
            NLEClipTransition.AudioMode(rawValue: "futureCurve")
        )
        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            kind: futureKind,
            audioMode: futureAudio,
            durationFrames: 12
        )
        let parameter = try #require(
            NLETransitionEffectParameter(key: "future.amount", value: "0.5")
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 10,
            parameters: [parameter]
        )
        let detailsIndex = try #require(
            NLEClipTransitionDetailsResolver.validatedIndex(
                [details],
                matching: [transition]
            )
        )
        let projection = NLEClipTransitionProjection(
            clips: [],
            overlaps: [],
            acceptedTransitions: [],
            unsupportedTransitions: [transition],
            rejectedTransitions: [],
            totalFrames: 0
        )

        #expect(futureKind.rawValue == "futureWipe")
        #expect(!futureKind.isKnown)
        #expect(futureAudio.rawValue == "futureCurve")
        #expect(!futureAudio.isKnown)
        #expect(projection.unsupportedTransitions == [transition])
        #expect(projection.retainedTransitions == [transition])
        #expect(detailsIndex[transition.pair] == details)
        #expect(
            NLEClipTransitionDetailsResolver.resolve(
                details,
                for: transition
            ).isExecutable
        )
        #expect(
            NLETransitionEffectDispatch.resolvedParameters(
                for: transition,
                details: details
            ) == nil
        )
        #expect(NLETransitionEffectDispatch.allEffectDescriptors.count == 13)
    }

    @Test func frameExactNLELibraryIsAvailableToClients() {
        let clip = NLETimelineClip(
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
        let timelineIndex = NLETimelineIndex(clips: [clip])
        #expect(clip.timelineFrameCount == 60)
        #expect(clip.sourceFrameCount == 60)
        #expect(clip.containsTimelineFrame(30))
        #expect(clip.remapped(order: 1).order == 1)
        #expect(timelineIndex.clipCount == 1)
        #expect(timelineIndex.videoClipCount == 1)
        #expect(timelineIndex.totalFrames == 60)
        #expect(timelineIndex.clip(id: "clip") == clip)
        #expect(timelineIndex.videoClipID(at: 30) == "clip")
        #expect(timelineIndex.videoClip(at: 30) == clip)
        let trackIdentity = NLETrackIdentity(
            id: "video_track_0",
            type: "video",
            order: 0
        )
        #expect(clip.trackIdentity == trackIdentity)

        let trimResult = NLETrimResult(
            clipID: "clip",
            clips: [clip],
            edge: .leading,
            direction: .shorten,
            appliedFrameDelta: 1,
            timelineStartFrame: 0,
            timelineEndFrame: 59,
            timelineTotalFrames: 59
        )
        let cutResult = NLECutResult(
            originalClipID: "clip",
            rightClipID: "clip_cut_30",
            clips: [clip],
            splitFrame: 30,
            timelineTotalFrames: 60
        )
        let moveResult = NLEMoveResult(
            movedClipID: "clip",
            displacedClipID: "other",
            direction: .next,
            fromIndex: 0,
            toIndex: 1,
            clips: [clip],
            timelineStartFrame: 0,
            timelineEndFrame: 60,
            timelineTotalFrames: 60
        )
        let deleteResult = NLEDeleteResult(
            deletedClipID: "clip",
            clips: [],
            focusedClipID: nil,
            focusFrame: 0,
            timelineTotalFrames: 0
        )
        let commands: [NLESingleVideoTrackCommand] = [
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
        let outcomes: [NLESingleVideoTrackOutcome] = [
            .trimmed(trimResult),
            .cutAdded(cutResult),
            .moved(moveResult),
            .deleted(deleteResult)
        ]
        let failures: [NLESingleVideoTrackFailure] = [
            .noVideoTrack,
            .multipleVideoTracks,
            .duplicateClipIdentifier,
            .targetIsNotVideoClip,
            .invalidClipRange,
            .overlappingClips,
            .operationUnavailable,
            .outputInvariantViolation
        ]
        #expect(commands.count == 5)
        #expect(trimResult.clipID == "clip")
        #expect(cutResult.rightClipID == "clip_cut_30")
        #expect(moveResult.displacedClipID == "other")
        #expect(deleteResult.deletedClipID == "clip")
        #expect(outcomes.flatMap(\.clips).count == 3)
        #expect(failures.count == 8)
        guard case let .success(.cutAdded(result)) = NLESingleVideoTrackEngine.apply(
            .addCut(clipID: "clip", timelineFrame: 30, minimumSideFrames: 1),
            to: [clip],
            timelineFPS: 30
        ) else {
            Issue.record("Packaged NLE public edit API is unavailable")
            return
        }
        #expect(result.clips.count == 2)
    }

    @Test func allocationFreeIntervalCandidateWindowIsPublic() throws {
        let intervals = TimelineIntervalIndex([
            (id: "long", start: 0, end: 100),
            (id: "short", start: 20, end: 30)
        ])
        let range = try #require(
            intervals.candidateIndexRange(overlapping: 25...25)
        )
        #expect(range == 0...1)
        #expect(intervals.interval(atSortedIndex: range.lowerBound)?.id == "long")
        #expect(intervals.interval(atSortedIndex: range.upperBound)?.id == "short")
    }

    @Test func cueScheduleAndIndexedClipReorderArePublic() throws {
        let cue = try #require(SubtitleCueFrameSchedule.interval(
            startSeconds: -0.5,
            endSeconds: 0.5,
            fps: 30
        ))
        #expect(cue == .init(startFrame: 0, endFrameExclusive: 15))

        var reorder = try NLEClipReorderModePolicy.begin(
            clipIDs: ["left", "middle", "right"]
        ).get()
        let changed = try NLEClipReorderModePolicy.move(
            clipID: "middle",
            to: 2,
            expectedRevision: reorder.revision,
            in: &reorder
        ).get()
        #expect(changed)
        #expect(reorder.orderedClipIDs == ["left", "right", "middle"])
    }

    @Test func waveformResultAndPoliciesAreAvailableToClients() {
        let result = WaveformPeaks.downsample(
            [-1, 0.5, 0.25, -0.75],
            sampleRate: 4,
            pointsPerSecond: 2,
            duration: 1
        )
        let publicResult = WaveformPeakResult(
            waveform: result.waveform,
            duration: result.duration
        )

        #expect(publicResult == result)
        #expect(WaveformPeaks.normalize([0, 0.5, 1]) == [0, 0.5, 1])
        #expect(
            WaveformPeaks.displayDownsample([0.1, 0.8], maxPoints: 2)
                == [0.1, 0.8]
        )
        #expect(
            WaveformPeakPersistenceCapPolicy.persistedPeakBytes(peakCount: 2)
                == 2 * WaveformPeakPersistenceCapPolicy.bytesPerPersistedPeak
        )
        #expect(
            PlaybackRefreshRatePolicy.observerFPS(
                forSourceFPS: 29.97,
                displayFPS: 120
            ) == 30
        )
        #expect(PlaybackRefreshRatePolicy.observerFPS(forDisplayFPS: 120) == 120)

        let rate = FrameTimeQuantizer.rate(for: 29.97)
        #expect(rate.signature == "30000/1001")
        #expect(FrameTimeQuantizer.frame(for: 1, rate: rate) == 30)

        let intervals = TimelineIntervalIndex([
            (id: "subtitle", start: 10, end: 20)
        ])
        #expect(intervals.first(containing: 15)?.id == "subtitle")
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 120) == 240)
        #expect(
            AdaptiveCacheByteAllocationPolicy.byteLimit(
                for: .waveformPeaks,
                totalBudgetBytes: 10_000
            ) == 1_500
        )

        let rippleMove = SubtitleRippleTimingPolicy.move(
            currentStartFrame: 10,
            currentEndFrame: 20,
            requestedStartFrame: 15
        )
        #expect(rippleMove?.deltaFrames == 5)

        var smoother = SubtitleDragFrameSmoother.immediateResponse()
        smoother.reset(anchorFrame: 10)
        #expect(smoother.filteredFrame(11) == 11)

        let snapCandidates = [
            SubtitleSnapFrameCandidate(frame: 10, kind: "subtitle")
        ]
        let snapResult = SubtitleFrameSnapping.resolve(
            requestedFrame: 9,
            candidates: snapCandidates,
            minimumFrame: 0,
            maximumFrame: 20,
            thresholdFrames: 2
        )
        #expect(snapResult.snappedFrame == 10)
        #expect(snapResult.candidateOffset == 0)

        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 8_000_000
            ) == 4_000_000
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_000,
                byteBudget: 1_000
            )
        )
    }

    @Test func interactionAndPresentationPoliciesAreAvailableToClients() {
        let transform = PackagedTimelineFrameXTransform(
            contentWidth: 100,
            totalFrames: 100
        )
        #expect(transform.contentFrame(atContentX: 50) == 50)
        #expect(
            GlobalCanvasPresentationGeometry.playheadX(
                playheadFrame: 50,
                canvasBounds: CGRect(x: 0, y: 0, width: 100, height: 20),
                totalFrames: 100
            ) == 50
        )
        #expect(
            GlobalCanvasPreviewFramePolicy.frame(
                navigationFocusFrame: 75,
                currentFrame: 50,
                totalFrames: 100,
                followsPlaybackCentered: false
            ) == 75
        )
        #expect(
            TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
                elapsedTime: 0.18,
                travelDistanceSquared: 0
            )
        )
        #expect(
            TouchWidgetTrackpadLongPressPolicy.shouldBeginShuttle(
                elapsedTime: 0.18,
                travelDistanceSquared: 0
            )
        )
        let singleFingerDecision: TouchWidgetTrackpadSingleFingerGestureDecision =
            TouchWidgetTrackpadGesturePolicy.singleFingerDecision(
                startPoint: .zero,
                currentPoint: CGPoint(x: 1, y: 0),
                elapsedTime: 0.18
            )
        #expect(singleFingerDecision == .preciseSearch)
        let twoFingerTrace: TouchWidgetTrackpadTwoFingerDecisionTrace =
            TouchWidgetTrackpadGesturePolicy.twoFingerDecisionTrace(
                startCentroid: .zero,
                currentCentroid: CGPoint(x: 0, y: 20),
                startDistance: 100,
                currentDistance: 100
            )
        let twoFingerDecision: TouchWidgetTrackpadTwoFingerGestureDecision =
            twoFingerTrace.decision
        #expect(twoFingerDecision == .slice)
        let handleIntent: TouchWidgetPlayheadHandleDragIntent =
            TouchWidgetTrackpadGesturePolicy.playheadHandleDragIntent(
                translation: CGSize(width: 20, height: 0)
            )
        #expect(handleIntent == .preciseSearch)
        let tapDecision: TouchWidgetTrackpadPresentationTapDecision =
            TouchWidgetTrackpadGesturePolicy.presentationTapDecision(
                presentationClaimsTaps: true,
                contactDuration: 0.1,
                secondsSinceScrubEnded: nil
        )
        #expect(tapDecision == .tapAction)
        #expect(TouchWidgetTrackpadTapTiming.notObserved.decisionWindow > 0)

        let historyAction: TouchWidgetTrackpadHistoryAction? =
            TouchWidgetTrackpadTapPolicy.historyAction(forTapTouchCount: 2)
        #expect(historyAction == .undo)
        let multiFingerResolution: TouchWidgetTrackpadMultiFingerTapResolution =
            TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
                touchCount: 3,
                isSecondNearbyTwoFingerTap: false
            )
        #expect(multiFingerResolution == .redo)
        #expect(TouchWidgetTrackpadTapPolicy.isTwoFingerTap(
            startCentroid: .zero,
            currentCentroid: CGPoint(x: 1, y: 1),
            startDistance: 40,
            currentDistance: 42,
            elapsedTime: 0.1
        ))
        let suppressedSequence: TouchWidgetTrackpadSuppressedSequence = .doubleTap
        let playbackToggleSuppression: TouchWidgetTrackpadSuppressedSequence =
            .playbackSearchModeToggle
        let interactionMode: TouchWidgetTrackpadInteractionMode = .singleFingerPending
        let terminalPhase: TouchWidgetTrackpadTerminalPhase = .cancelled
        #expect(suppressedSequence == .doubleTap)
        #expect(playbackToggleSuppression == .playbackSearchModeToggle)
        #expect(interactionMode == .singleFingerPending)
        #expect(terminalPhase == .cancelled)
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
        #expect(TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext
        ))
        let systemDoubleTapContext = TouchWidgetTrackpadSystemDoubleTapContext(
            changedTouchCount: 1,
            tapCount: 2,
            activeTouchCount: 1,
            panTranslationX: 0,
            allowsCurrentMode: true
        )
        #expect(TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
            systemDoubleTapContext
        ))

        let tapToken = TouchWidgetTrackpadTapCandidateToken(rawValue: 1)
        let singleTapCandidate = TouchWidgetTrackpadSingleTapCandidate(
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
        #expect(singleTapCandidate.token == tapToken)
        #expect(TouchWidgetTrackpadCompletedDoubleTapDedupePolicy
            .isDuplicateAction(
                timestamp: 1.01,
                location: .zero,
                previous: completion
            ))
        var tapSequence = TouchWidgetTrackpadTapSequenceState()
        let registeredToken = tapSequence.registerSingleTapCandidate(
            timestamp: 1,
            location: .zero
        )
        #expect(registeredToken != nil)
        #expect(tapSequence.matchesPendingDoubleTap(
            timestamp: 1.1,
            location: .zero
        ))
        _ = tapSequence.consumePendingDoubleTap(
            timestamp: 1.1,
            location: .zero
        )
        tapSequence.recordCompletedAction(timestamp: 1.1, location: .zero)
        tapSequence.recordFastSearchCompletion(timestamp: 1.2)
        #expect(tapSequence.followsFastSearchCompletion(timestamp: 1.25))

        var fastSearchTail = TouchWidgetTrackpadFastSearchTailState()
        fastSearchTail.begin(anchorX: 0, actionLocation: .zero)
        #expect(fastSearchTail.displacement(currentX: 24) == 24)
        let didEngageFastSearch = fastSearchTail.engageFastSearch()
        let fastSearchCompletion: TouchWidgetTrackpadFastSearchTailCompletion =
            fastSearchTail.finish(recognizesTap: true)
        #expect(didEngageFastSearch)
        #expect(fastSearchCompletion.didEngageFastSearch)
        #expect(fastSearchCompletion.shouldEndFastSearch)

        let completedRoute: TouchWidgetTrackpadCompletedDoubleTapRoute =
            TouchWidgetTrackpadCompletedDoubleTapRouting.route(
                presentation: .none,
                recognizesTap: true,
                didEngageFastSearch: false
            )
        #expect(completedRoute == .transportAlignment)

        var shuttleSession = TouchWidgetTrackpadShuttleSession()
        let shuttleBegin: TouchWidgetTrackpadShuttleBeginResult =
            shuttleSession.begin(fromFrame: 10, fps: 30, totalFrames: 100)
        let shuttleUpdate: TouchWidgetTrackpadShuttleStepResult =
            shuttleSession.update(displacement: 24)
        let shuttleTick: TouchWidgetTrackpadShuttleStepResult =
            shuttleSession.tick(deltaTime: 1 / 60)
        let shuttleEnd: TouchWidgetTrackpadShuttleEndResult? = shuttleSession.end()
        #expect(shuttleBegin.didActivate)
        #expect(shuttleUpdate.frame == 11)
        #expect(shuttleTick.frame >= shuttleUpdate.frame)
        #expect(shuttleEnd?.effectiveAudioRate == 0)

        var jitterSession = TouchWidgetTrackpadPlayheadJitterSession.immediateResponse()
        let jitterFrame = jitterSession.filteredFrame(11, finished: false)
        #expect(jitterFrame == 11)
        var detentSession = TouchWidgetTrackpadFrameDetentSession()
        detentSession.begin(atFrame: 10)
        let detentDecision: TouchWidgetTrackpadFrameDetentDecision =
            detentSession.note(frame: 11)
        #expect(detentDecision.detentCount == 1)
        var boundarySession = TouchWidgetTrackpadBoundarySession()
        let boundaryIndex = TouchWidgetSegmentBoundaryIndex(
            subtitleFrames: [10],
            clipFrames: [10]
        )
        boundarySession.begin(atFrame: 0, index: boundaryIndex)
        let boundaryCrossing: TouchWidgetSegmentBoundaryCrossing =
            boundarySession.note(frame: 10)
        #expect(boundaryCrossing == [.subtitle, .clip])

        let twoFingerGeometry: TouchWidgetTrackpadTwoFingerGeometry? =
            TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
                first: .zero,
                second: CGPoint(x: 3, y: 4)
            )
        #expect(twoFingerGeometry?.distance == 5)
        #expect(TouchWidgetTrackpadTouchGeometry.clampedX(20, width: 10) == 10)
        #expect(TouchWidgetTrackpadNavigationPolicy.relativePinchScale(
            targetScale: 4,
            baseScale: 2
        ) == 2)
        #expect(TouchWidgetTrackpadPanPolicy.viewportDelta(
            forTouchTranslation: 10,
            touchWidth: 100,
            viewportWidth: 200
        ) == 20)
        var historySuppression = TouchWidgetTrackpadHistorySuppressionState()
        _ = historySuppression.suppress(currentTime: 1, duration: 1)
        #expect(historySuppression.isSuppressed(touchCount: 2, currentTime: 1.5))

        #expect(
            TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: 24) == 1
        )
        #expect(
            TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
                previousSignedStep: 0,
                currentSignedStep: 1
            ) == 1
        )
        #expect(
            TouchWidgetTrackpadPreciseScrubPolicy.pointsPerFrame(
                base: 8,
                rate: 0.5
            ) == 16
        )
        #expect(
            TouchWidgetTrackpadShuttleAudioRatePolicy.effectiveRate(
                shuttleRate: 2,
                frame: 10,
                totalFrames: 100
            ) == 2
        )
        #expect(
            HomeRecentProjectTrackpadRouting.targetIndex(
                anchorIndex: 1,
                translationY: 32,
                visibleEntryCount: 5
            ) == 2
        )
        let homeRoute: HomeRecentProjectTrackpadRoute =
            HomeRecentProjectTrackpadRouting.route(
                isHomeRecentListVisible: true,
                input: .doubleTap
            )
        let homeState: HomeRecentProjectTrackpadState? =
            HomeRecentProjectTrackpadRouting.trackpadState(
                isHomeRecentListVisible: true,
                entryCount: 3,
                highlightedIndex: 1
            )
        let splitRoute: SubtitleSplitTrackpadRoute =
            SubtitleSplitTrackpadHandleRouting.route(
                isSplitDialogPresented: true,
                input: .doubleTap
            )
        let frameJumpRoute: VideoFrameJumpTrackpadRoute =
            VideoFrameJumpTrackpadRouting.route(
                isFrameJumpPopupPresented: true,
                input: .tap
            )
        #expect(homeRoute == .homeRecentOpen)
        #expect(homeState?.highlightedIndex == 1)
        #expect(splitRoute == .confirmSplit)
        #expect(frameJumpRoute == .cancelFrameJump)
        let popupState: PackagedTouchWidgetPopupInteractionState = .subtitleSplitPresented
        let popupDestination: PackagedTouchWidgetTrackpadFrameDestination =
            popupState.trackpadFrameDestination
        let popupRoute: PackagedTouchWidgetTrackpadGestureRoute =
            PackagedTouchWidgetTrackpadGestureRoute.resolve(
                destination: popupDestination,
                claimsSubtitleSplitHandle: false,
                claimsHomeRecentList: false
            )
        #expect(popupRoute == .subtitleSplitDivider)
        let touchSamples = TouchWidgetTrackpadMeasuredTouchPolicy.chronological([
            .init(timestamp: 2, location: CGPoint(x: 2, y: 0)),
            .init(timestamp: 1, location: CGPoint(x: 1, y: 0))
        ])
        let measuredSample: TouchWidgetTrackpadMeasuredTouchSample = touchSamples[0]
        #expect(measuredSample.location.x == 1)
        #expect(touchSamples.map(\.timestamp) == [1, 2])
        #expect(
            TouchWidgetTrackpadPredictedTouchPolicy.previewPoint(
                actual: .zero,
                coalesced: CGPoint(x: 1, y: 0),
                predicted: nil
            ) == CGPoint(x: 1, y: 0)
        )
        let dismissTarget: TouchWidgetDraftDismissTarget =
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: false,
                hasSubtitleSplitDraft: true
            )
        #expect(dismissTarget == .subtitleSplitDraft)
        let specialMode: TouchWidgetTrackpadSpecialMode =
            TouchWidgetTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: true,
                isVoiceSessionRecording: false
            )
        #expect(specialMode == .script(isRecording: false))
        #expect(
            TouchWidgetTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: false,
                hasVoiceSpeechSession: true,
                isVoiceInputPanelVisible: false
            )
        )
        #expect(
            TouchWidgetTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                isSpeechSessionActive: nil,
                hasVoiceScriptRecordingSegment: true
            )
        )
        #expect(
            PackagedVideoCanvasCenterSnapPolicy.snap(
                candidate: CGPoint(x: 5, y: 21),
                axis: .both
            ).position == CGPoint(x: 0, y: 20)
        )
        #expect(
            PackagedTimelineTrackpadSurfaceLayout(
                totalSize: CGSize(width: 360, height: 240)
            ).mainTrackpadSize.width > 0
        )
        #expect(PackagedLandscapeEditingZoomWidgetMetrics.buttonSize(
            slotSize: CGSize(width: 120, height: 28)
        ) > 0)
        #expect(!TouchWidgetTrackpadDotPatternGeometry.centers(
            in: CGSize(width: 100, height: 100)
        ).isEmpty)
        let controlAction: TouchWidgetTrackpadControlAction = .playback
        #expect(controlAction.requiresLoadedVideo)
        #expect(controlAction.isInteractionEnabled(
            baseEnabled: true,
            isVideoLoaded: true,
            preservesKeyboardOnPress: false
        ))
        let voiceSurfaceState = TouchWidgetTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: false,
            hasVoiceScriptRecordingSegment: true,
            isSpeechSessionActive: nil,
            hasVoiceSpeechSession: true,
            isVoiceInputPanelVisible: false,
            isTouchWidgetPopupPresented: false
        )
        #expect(voiceSurfaceState.specialMode == .script(isRecording: true))
        let popupPlacement = PackagedTouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1_024, height: 768),
            keyboardHeight: 300
        )
        #expect(popupPlacement.availableRect.height == 460)
        #expect(popupPlacement.contentMaxSize(for: "split").width > 0)
        #expect(popupPlacement.separatedFromKeyboard(contentFrame: .zero))
        #expect(
            String(reflecting: WaveformRasterSafeWindowPolicy.self)
                .contains("TaptionWaveformRuntime.WaveformRasterSafeWindowPolicy"),
            "the stabilized raster policy must come from the sealed binary module"
        )
        #expect(
            String(reflecting: WaveformRetainedPagePlan.self)
                .contains("TaptionWaveformRuntime.WaveformRetainedPagePlan"),
            "the stabilized placement policy must come from the sealed binary module"
        )
        #expect(
            WaveformRetainedPageSettleHoldRule.armsHold(
                isMoving: true,
                isInteractionActive: true
            )
        )
        #expect(
            WaveformRetainedPageSettleHoldRule.isHolding(
                lastMotionAt: 10,
                stationarySampleCount: 0,
                now: 10.1
            )
        )

        let page = WaveformRasterPixelWindow(startX: 0, width: 3_000)
        #expect(
            WaveformRasterSafeWindowPolicy.rasterSafeWindow(
                page,
                contentOffsetX: 0,
                viewportWidth: 1_000,
                contentWidth: 20_000,
                displayScale: 2
            ) == page
        )
        #expect(
            WaveformRasterSafeWindowPolicy.isRasterSafe(
                width: 3_000,
                displayScale: 2
            )
        )
        #expect(
            WaveformRasterSafeWindowPolicy.rasterSafeWidth(
                viewportWidth: 1_000,
                displayScale: 2
            ) == 4_000
        )
        let tiles = WaveformRasterSafeWindowPolicy.rasterSafeTiles(
            WaveformRasterPixelWindow(startX: 0, width: 9_000),
            displayScale: 2
        )
        #expect(tiles.count == 3)
        #expect(tiles.first?.startX == 0)
        #expect(tiles.last.map { $0.startX + $0.width } == 9_000)
        let retainedPresentation = WaveformRetainedPagePlan
            .exactPresentation(
                window: WaveformRetainedPageWindow(
                    originX: 500,
                    width: 4_000
                ),
                contentOffsetX: -1_000
            )
        #expect(retainedPresentation.pageLocalTranslationX == -500)
        #expect(retainedPresentation.hostTranslationX == -500)
        #expect(retainedPresentation.contentOffsetX == -1_000)
        #expect(retainedPresentation.correctionX == 0)

        #expect(TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame == 16)
        #expect(
            TouchWidgetTrackpadShuttlePolicy.speedSteps(maximumRate: 2)
                == [1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2]
        )
        #expect(
            TouchWidgetTrackpadPreciseScrubPolicy.selectedModeSpeedMultiplier
                == 2
        )
        #expect(TrackpadFrameDetentMetrics.stepDelta(translation: 32) == 2)
        #expect(
            TouchWidgetTrackpadPresentationPolicy.presentation(
                isSubtitleSplitPresented: false,
                isVideoFrameJumpPresented: true,
                isHomeRecentListVisible: false
            ) == .videoFrameJump
        )
        #expect(
            SubtitleSplitTrackpadHandleRouting.route(
                isSplitDialogPresented: true,
                input: TouchWidgetTrackpadInputKind.drag
            ) == SubtitleSplitTrackpadRoute.splitHandle
        )
        #expect(
            SubtitleSplitTrackpadHandleRouting.targetCursor(
                anchorCursor: 0,
                translationX: 32,
                textLength: 10
            ) == 2
        )
        #expect(
            VideoFrameJumpTrackpadRouting.route(
                presentation: TouchWidgetTrackpadPresentation.videoFrameJump,
                input: .doubleTap
            ) == VideoFrameJumpTrackpadRoute.shippedTrackpadContract
        )
        #expect(
            VideoFrameJumpTrackpadRouting.targetFrame(
                anchorFrame: 0,
                translationX: 32,
                totalFrames: 10
            ) == 2
        )

        let stage = VideoSurfaceDragOwnershipGeometry.StageProbe(
            localPoint: CGPoint(x: 10, y: 10),
            bounds: CGRect(x: 0, y: 0, width: 100, height: 100),
            isEnabled: true,
            trailingExclusionWidth: 0,
            bottomCornerExclusionSize: 0
        )
        #expect(VideoSurfaceDragOwnershipGeometry.claimIndex(among: [stage]) == 0)
        #expect(
            VideoSurfaceDragOwnershipGeometry.refusal(among: [])
                == VideoSurfaceDragOwnershipGeometry.StageRefusal.noLiveStage
        )
        #expect(
            VideoSurfaceDragOwnershipGeometry.enablement(
                isVideoLoaded: false,
                isCanvasControlsPresented: false,
                isCanvasAdjustModeActive: false
            ) == VideoSurfaceDragOwnershipGeometry.Enablement.noVideoLoaded
        )
        #expect(
            VideoSurfaceDragOwnershipGeometry.claimPointSource(
                hasTouchDownPoint: true,
                activeTouchCount: 1
            ) == VideoSurfaceDragOwnershipGeometry.ClaimPointSource.touchDown
        )

        let statusLayout = BottomMenuStatusLineLayout(
            fontSize: 10,
            lineHeight: 11.5,
            lineSpacing: 0
        )
        #expect(statusLayout.stackHeight(forLineCount: 3) == 34.5)
        #expect(
            BottomMenuStatusStripPlacementPolicy.stripHeight(stackHeight: 34.5)
                == 38.5
        )
        #expect(
            BottomMenuStatusStripPlacementPolicy.groupCenterY(
                inFooterBandHeight: 44
            ) == 22
        )
        #expect(
            BottomMenuStatusStripPlacementPolicy.stripWidth(bandWidth: 400) == 320
        )
        #expect(
            BottomMenuStatusStripPlacementPolicy.stripCenterX(bandWidth: 400) == 200
        )
        let stripCenterY = BottomMenuStatusStripPlacementPolicy.stripCenterY(
            stripHeight: 38.5,
            bandHeight: 44,
            transportTopY: -20,
            transportBottomY: 20
        )
        let expectedStripCenterY: CGFloat = 44 - 2 - 38.5 / 2
        #expect(stripCenterY == expectedStripCenterY)

        let ink = PencilInkColorMath.QuantizedColor(
            red: 255,
            green: 10,
            blue: 168,
            alpha: 1_000
        )
        #expect(ink.hexString == "#FF0AA8")
        #expect(ink.isOpaque)
        #expect(PencilInkColorMath.channelDistance(ink, ink) == 0)
        #expect(PencilInkColorMath.chroma(ink) > 0)
        #expect(PencilInkColorMath.saturation(ink) > 0)
        #expect(PencilInkColorMath.hueDegrees(ink) != nil)
        #expect(PencilInkColorMath.hueDistanceDegrees(350, 10) == 20)
        #expect(PencilInkColorMath.quantize(0.5, scale: 255) == 128)
        #expect(
            PencilInkColorMath.color(hue: 200, saturation: 0.8, value: 0.9)
                .isOpaque
        )
        #expect(PencilInkColorMath.relativeLuminance(ink) > 0)
        #expect(PencilInkColorMath.contrastRatio(of: ink, on: ink) == 1)
        #expect(PencilInkColorMath.composite(ink, over: ink) == ink)

        #expect(
            UISurfaceVisibilityCheckRule.eventName
                == "ui_surface_visibility_check"
        )
        #expect(UISurfaceVisibilityCheckRule.sessionRecordCap == 200)
        #expect(UISurfaceVisibilityCheckRule.phaseName(epoch: 0) == "startup")
        #expect(
            UISurfaceVisibilityCheckRule.visibleExpected(
                mounted: true,
                contentReady: true,
                frameWidth: 10,
                frameHeight: 10
            )
        )

        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: 0.1084,
                clusterCount: 2,
                minorityWindowShare: 0.4
            ) == SpeakerDiarizationSeparationConfidence.provisional
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.minorityWindowShare(
                labels: [0, 0, 0, 1]
            ) == 0.25
        )
    }

    @Test func subtitleSegmentInteractionLibraryIsAvailableToClients() {
        let firstID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let secondID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let rows = [
            ClientSubtitleRow(id: firstID, silence: false),
            ClientSubtitleRow(id: secondID, silence: true)
        ]
        let ranges = [
            firstID: PackagedSubtitleSegmentFrameRange(startFrame: 0, endFrame: 10),
            secondID: PackagedSubtitleSegmentFrameRange(startFrame: 10, endFrame: 20)
        ]
        #expect(
            PackagedSubtitleSegmentLongPressPolicy.direction(for: 24) == .next
        )
        var arrowState = PackagedSubtitleBoundaryArrowLongPressState()
        arrowState.begin(allowsReorder: true)
        let promoted = arrowState.promoteIfArmed()
        #expect(promoted)
        let destination = PackagedSubtitleSegmentReorderPolicy.insertionIndex(
            rows: rows,
            movingIndex: 0,
            cursorFrame: 15,
            direction: .next,
            includesSilenceRows: true,
            countsRightMoveByEndFrame: false,
            isSilence: \.silence,
            frameRange: { ranges[$0.id] }
        )
        #expect(destination == 1)
        let reordered = PackagedSubtitleSegmentReorderPolicy.reorder(
            rows: rows,
            ranges: ranges,
            movingIndex: 0,
            destinationIndex: destination,
            id: \.id,
            frameRange: { $0 },
            makeFrameRange: {
                PackagedSubtitleSegmentFrameRange(startFrame: $0, endFrame: $1)
            }
        )
        #expect(reordered.didAdjust)
        #expect(reordered.rows.map(\.id) == [secondID, firstID])
        #expect(
            PackagedSubtitleSegmentOperationPolicy.contract(for: .reorder)
                .supportsSilenceSegment
        )
        var dismissState = PackagedSubtitleOutsideDismissTouchState()
        let beganDismiss = dismissState.begin()
        #expect(beganDismiss)
        dismissState.end()
        #expect(
            PackagedSubtitleSegmentVisualPolicy.resolve(
                isSilence: true,
                isPlayheadContained: true,
                isSelected: false,
                isEditing: false
            ).usesRealSubtitleHighlightOutline
        )
        let sweepRows = rows.enumerated().map { offset, row in
            PackagedSubtitleOverwriteSweepRow(
                id: row.id,
                sourceIndex: offset,
                frameRange: ranges[row.id]!,
                isSilence: row.silence
            )
        }
        let sweepIndex = PackagedSubtitleOverwriteSweepIndex(
            rows: sweepRows,
            anchorID: firstID
        )
        var sweepState = PackagedSubtitleOverwriteSweepState()
        _ = PackagedSubtitleOverwriteSweepPolicy.update(
            index: sweepIndex,
            state: &sweepState,
            targetRange: .init(startFrame: 10, endFrame: 20)
        )
        #expect(
            PackagedSubtitleSegmentEditPolicy.split(
                range: .init(startFrame: 0, endFrame: 20),
                at: 10
            )?.leading.endFrame == 10
        )
        _ = PackagedSubtitleSharedSeamOwnershipPolicy.ownsEndSeam(
            segmentID: firstID,
            nextSegmentID: secondID,
            selectedSegmentID: firstID
        )
    }
}
