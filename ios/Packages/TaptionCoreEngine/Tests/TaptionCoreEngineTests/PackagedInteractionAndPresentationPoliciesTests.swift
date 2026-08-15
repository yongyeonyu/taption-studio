import CoreGraphics
import Foundation
import Testing
@testable import TaptionCoreEngine

/// Focused suite for the policies migrated into the package at contract
/// `01.04.00`. Each case pins the exact behavior the app adapters used to own,
/// so the move is provably value-preserving rather than merely compiling.
@Suite("Packaged interaction and presentation policies")
struct PackagedInteractionAndPresentationPoliciesTests {

    // MARK: - Waveform retained-page settle hold

    @Test func settleHoldArmsOnlyOnGestureDrivenMotion() {
        #expect(WaveformRetainedPageSettleHoldRule.armsHold(
            isMoving: true,
            isInteractionActive: true
        ))
        #expect(!WaveformRetainedPageSettleHoldRule.armsHold(
            isMoving: true,
            isInteractionActive: false
        ))
        #expect(!WaveformRetainedPageSettleHoldRule.armsHold(
            isMoving: false,
            isInteractionActive: true
        ))
    }

    @Test func settleHoldReleasesOnStationaryRunAndOnWallClockCeiling() {
        #expect(!WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: nil,
            stationarySampleCount: 0,
            now: 10
        ))
        #expect(WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: 10,
            stationarySampleCount: 2,
            now: 10.2
        ))
        // Third consecutive stationary sample releases.
        #expect(!WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: 10,
            stationarySampleCount: 3,
            now: 10.2
        ))
        // Ceiling, measured from the last gesture-driven sample.
        #expect(!WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: 10,
            stationarySampleCount: 0,
            now: 11.5
        ))
        // A non-finite clock can never hold.
        #expect(!WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: 10,
            stationarySampleCount: 0,
            now: .infinity
        ))
        // The caller's own run length is honored.
        #expect(WaveformRetainedPageSettleHoldRule.isHolding(
            lastMotionAt: 10,
            stationarySampleCount: 3,
            now: 10.2,
            stationarySampleCountBeforeRelease: 5
        ))
    }

    // MARK: - Raster-safe retained window

    @Test func rasterSafetyIsMeasuredInPixelsNotPoints() {
        #expect(WaveformRasterSafeWindowPolicy.isRasterSafe(
            width: 4_096,
            displayScale: 2
        ))
        #expect(!WaveformRasterSafeWindowPolicy.isRasterSafe(
            width: 4_097,
            displayScale: 2
        ))
        #expect(!WaveformRasterSafeWindowPolicy.isRasterSafe(
            width: 0,
            displayScale: 2
        ))
        // A sub-1 scale never widens the ceiling.
        #expect(!WaveformRasterSafeWindowPolicy.isRasterSafe(
            width: 9_000,
            displayScale: 0.5
        ))
    }

    @Test func rasterSafeWidthIsAWholeNumberOfViewports() {
        // 8192 / 2 = 4096 points; 4096 / 1000 = 4 viewports.
        #expect(WaveformRasterSafeWindowPolicy.rasterSafeWidth(
            viewportWidth: 1_000,
            displayScale: 2
        ) == 4_000)
        // One viewport is the floor even where it exceeds the ceiling.
        #expect(WaveformRasterSafeWindowPolicy.rasterSafeWidth(
            viewportWidth: 5_000,
            displayScale: 2
        ) == 5_000)
    }

    @Test func aPageThatAlreadyFitsIsReturnedUnchanged() {
        let window = WaveformRasterPixelWindow(startX: 1_000, width: 3_000)
        let resolved = WaveformRasterSafeWindowPolicy.rasterSafeWindow(
            window,
            contentOffsetX: -1_500,
            viewportWidth: 1_000,
            contentWidth: 20_000,
            displayScale: 2
        )
        #expect(resolved == window)
    }

    @Test func anOversizedPageKeepsTheVisibleViewportInsideTheSafeWindow() {
        let viewportWidth: CGFloat = 1_000
        let contentWidth: CGFloat = 40_000
        let window = WaveformRasterPixelWindow(startX: 5_000, width: 10_000)
        let visibleLeft: CGFloat = 9_000
        let resolved = WaveformRasterSafeWindowPolicy.rasterSafeWindow(
            window,
            contentOffsetX: -visibleLeft,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth,
            displayScale: 2
        )

        #expect(resolved.width == 4_000)
        #expect(resolved.startX >= window.startX)
        #expect(resolved.startX + resolved.width <= window.startX + window.width)
        #expect(resolved.startX <= visibleLeft)
        #expect(resolved.startX + resolved.width >= visibleLeft + viewportWidth)
        // Still page-aligned to the viewport grid.
        #expect(resolved.startX
            .truncatingRemainder(dividingBy: viewportWidth) == 0)
    }

    @Test func rasterSafeTilesCoverTheCompleteTenViewportPageWithoutGaps() {
        let page = WaveformRasterPixelWindow(
            startX: 12_345.5,
            width: 13_660
        )
        let tiles = WaveformRasterSafeWindowPolicy.rasterSafeTiles(
            page,
            displayScale: 2
        )

        #expect(tiles.count == 4)
        #expect(tiles.first?.startX == page.startX)
        #expect(
            tiles.last.map { $0.startX + $0.width }
                == page.startX + page.width
        )
        for (index, tile) in tiles.enumerated() {
            #expect(
                WaveformRasterSafeWindowPolicy.isRasterSafe(
                    width: tile.width,
                    displayScale: 2
                )
            )
            if index > 0 {
                let previous = tiles[index - 1]
                #expect(previous.startX + previous.width == tile.startX)
            }
        }
    }

    @Test func rasterSafeTilesLeaveAnAlreadySafePageUnchanged() {
        let page = WaveformRasterPixelWindow(startX: 100, width: 4_096)
        #expect(
            WaveformRasterSafeWindowPolicy.rasterSafeTiles(
                page,
                displayScale: 2
            ) == [page]
        )
    }

    @Test func rasterSafeTilesRespectThePhysicalPixelCeilingAtThreeX() {
        let page = WaveformRasterPixelWindow(startX: 0, width: 10_000)
        let tiles = WaveformRasterSafeWindowPolicy.rasterSafeTiles(
            page,
            displayScale: 3
        )

        #expect(tiles.count == 4)
        #expect(tiles.reduce(0) { $0 + $1.width } == page.width)
        #expect(tiles.allSatisfy {
            $0.width * 3
                <= WaveformRasterSafeWindowPolicy
                    .defaultMaximumRasterPixelWidth
        })
    }

    // MARK: - Trackpad detent metrics

    @Test func detentIntervalAndStepMappingTruncateTowardZero() {
        #expect(TrackpadFrameDetentMetrics.pointsPerFrame == 8)
        #expect(TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame == 16)
        #expect(TrackpadFrameDetentMetrics.stepDelta(translation: 15) == 0)
        #expect(TrackpadFrameDetentMetrics.stepDelta(translation: 16) == 1)
        #expect(TrackpadFrameDetentMetrics.stepDelta(translation: -31) == -1)
        #expect(TrackpadFrameDetentMetrics.stepDelta(translation: .nan) == nil)
        #expect(TrackpadFrameDetentMetrics.stepDelta(
            translation: 16,
            pointsPerStep: 0
        ) == nil)
        #expect(TrackpadFrameDetentMetrics.steppedValue(
            anchor: 10,
            translation: 160,
            lowerBound: 0,
            upperBound: 12
        ) == 12)
        #expect(TrackpadFrameDetentMetrics.steppedValue(
            anchor: 10,
            translation: -160,
            lowerBound: 0,
            upperBound: 12
        ) == 0)
    }

    @Test func hapticBurstCollapsesPastTheSteppingRegime() {
        #expect(TrackpadFrameDetentMetrics.detentCount(fromFrame: 4, toFrame: 9) == 5)
        #expect(TrackpadFrameDetentMetrics.hapticTickCount(detentCount: 0) == 0)
        #expect(TrackpadFrameDetentMetrics.hapticTickCount(detentCount: 8) == 8)
        #expect(TrackpadFrameDetentMetrics.hapticTickCount(detentCount: 9) == 1)
    }

    // MARK: - Touch-widget trackpad behavior

    @Test func completedDoubleTapRunsOnlyItsPresentationAction() {
        #expect(TouchWidgetTrackpadTapPolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: true,
            didEngageShuttle: false
        ))
        #expect(!TouchWidgetTrackpadTapPolicy.completesSingleFingerDoubleTapAction(
            recognizesTap: true,
            didEngageShuttle: true
        ))
    }

    @Test func cancelledAndSystemDoubleTapCandidatesFailClosed() {
        func cancelledContext(
            phase: TouchWidgetTrackpadTerminalPhase = .cancelled,
            maximumTouchCount: Int = 1,
            isRecognizerAwaitingContinuation: Bool = true,
            isApplicationActive: Bool = true,
            timestamp: TimeInterval = 0.10,
            travelDistanceSquared: CGFloat = 1
        ) -> TouchWidgetTrackpadCancelledTapCandidateContext {
            TouchWidgetTrackpadCancelledTapCandidateContext(
                terminalPhase: phase,
                hasSuppressedSequence: false,
                activeTouchCount: 1,
                maximumTouchCount: maximumTouchCount,
                isSingleFingerPending: true,
                forcesMovementMode: false,
                isRecognizerAwaitingContinuation: isRecognizerAwaitingContinuation,
                isApplicationActive: isApplicationActive,
                timestamp: timestamp,
                touchBeganTimestamp: 0,
                travelDistanceSquared: travelDistanceSquared
            )
        }

        #expect(TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext()
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(phase: .ended)
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(maximumTouchCount: 2)
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(isRecognizerAwaitingContinuation: false)
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(isApplicationActive: false)
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(timestamp: 0.18)
        ))
        #expect(!TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible(
            cancelledContext(travelDistanceSquared: 36)
        ))

        let eligibleSystemTap = TouchWidgetTrackpadSystemDoubleTapContext(
            changedTouchCount: 1,
            tapCount: 2,
            activeTouchCount: 1,
            panTranslationX: 5.99,
            allowsCurrentMode: true
        )
        #expect(TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
            eligibleSystemTap
        ))
        #expect(!TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
            .init(
                changedTouchCount: 1,
                tapCount: 2,
                activeTouchCount: 1,
                panTranslationX: 6,
                allowsCurrentMode: true
            )
        ))
        #expect(!TouchWidgetTrackpadSystemDoubleTapPolicy.isEligible(
            .init(
                changedTouchCount: 1,
                tapCount: 2,
                activeTouchCount: 1,
                panTranslationX: .nan,
                allowsCurrentMode: true
            )
        ))
    }

    @Test func tapTokensRejectStaleWorkAndDedupeOnlyTheSameCompletion() {
        var state = TouchWidgetTrackpadTapSequenceState()
        let first = state.registerSingleTapCandidate(
            timestamp: 1,
            location: .zero
        )
        let second = state.registerSingleTapCandidate(
            timestamp: 1.1,
            location: CGPoint(x: 2, y: 0)
        )
        #expect(first != nil)
        #expect(second != nil)
        if let first {
            let staleCandidate = state.consumeSingleTapCandidate(token: first)
            #expect(staleCandidate == nil)
        }
        #expect(state.matchesPendingDoubleTap(
            timestamp: 1.2,
            location: CGPoint(x: 3, y: 0)
        ))
        let consumed = state.consumePendingDoubleTap(
            timestamp: 1.2,
            location: CGPoint(x: 3, y: 0)
        )
        #expect(consumed?.token == second)
        #expect(state.pendingSingleTap == nil)

        state.recordCompletedAction(timestamp: 2, location: .zero)
        #expect(state.isDuplicateCompletedAction(
            timestamp: 2.05,
            location: CGPoint(x: 24, y: 0)
        ))
        #expect(!state.isDuplicateCompletedAction(
            timestamp: 2.1,
            location: .zero
        ))
        #expect(!state.isDuplicateCompletedAction(
            timestamp: 2.05,
            location: CGPoint(x: 24.1, y: 0)
        ))
        state.recordCompletedAction(
            timestamp: 2.01,
            location: CGPoint(x: CGFloat.greatestFiniteMagnitude, y: 0)
        )
        #expect(!state.isDuplicateCompletedAction(
            timestamp: 2.05,
            location: CGPoint(x: -CGFloat.greatestFiniteMagnitude, y: 0),
            maximumDistance: CGFloat.greatestFiniteMagnitude
        ))
        state.recordFastSearchCompletion(timestamp: 3)
        #expect(state.followsFastSearchCompletion(timestamp: 3.0625))
        #expect(!state.followsFastSearchCompletion(timestamp: .nan))
        state.reset()
        #expect(state.lastCompletedAction == nil)
        #expect(state.lastFastSearchCompletion == nil)
    }

    @Test func completedDoubleTapRoutingPreservesPresentationPriority() {
        for presentation in [
            TouchWidgetTrackpadPresentation.none,
            .videoFrameJump
        ] {
            #expect(TouchWidgetTrackpadCompletedDoubleTapRouting.route(
                presentation: presentation,
                recognizesTap: true,
                didEngageFastSearch: false
            ) == .transportAlignment)
        }
        #expect(TouchWidgetTrackpadCompletedDoubleTapRouting.route(
            presentation: .subtitleSplit,
            recognizesTap: true,
            didEngageFastSearch: false
        ) == .confirmSubtitleSplit)
        #expect(TouchWidgetTrackpadCompletedDoubleTapRouting.route(
            presentation: .homeRecentList,
            recognizesTap: true,
            didEngageFastSearch: false
        ) == .openHomeRecentProject)
        #expect(TouchWidgetTrackpadCompletedDoubleTapRouting.route(
            presentation: .none,
            recognizesTap: false,
            didEngageFastSearch: false
        ) == .none)
        #expect(TouchWidgetTrackpadCompletedDoubleTapRouting.route(
            presentation: .subtitleSplit,
            recognizesTap: true,
            didEngageFastSearch: true
        ) == .none)
    }

    @Test func fastSearchTailBeginsAndEndsExactlyOnce() {
        var tail = TouchWidgetTrackpadFastSearchTailState()
        let firstBegin = tail.begin(
            anchorX: 10,
            actionLocation: CGPoint(x: 10, y: 4)
        )
        let duplicateBegin = tail.begin(
            anchorX: 11,
            actionLocation: CGPoint(x: 11, y: 4)
        )
        #expect(firstBegin)
        #expect(!duplicateBegin)
        #expect(tail.displacement(currentX: 34) == 24)
        let firstEngagement = tail.engageFastSearch()
        let duplicateEngagement = tail.engageFastSearch()
        #expect(firstEngagement)
        #expect(!duplicateEngagement)
        let firstCompletion = tail.finish(recognizesTap: true)
        let duplicateCompletion = tail.finish(recognizesTap: true)
        #expect(firstCompletion.actionLocation == nil)
        #expect(firstCompletion.didEngageFastSearch)
        #expect(firstCompletion.shouldEndFastSearch)
        #expect(duplicateCompletion == .none)
        let releasedPairBegin = tail.begin(anchorX: nil, actionLocation: .zero)
        #expect(releasedPairBegin)
        let missingAnchorEngagement = tail.engageFastSearch()
        #expect(!missingAnchorEngagement)
        let releasedPair = tail.finish(recognizesTap: true)
        #expect(releasedPair.actionLocation == .zero)
        #expect(!releasedPair.didEngageFastSearch)
        #expect(!releasedPair.shouldEndFastSearch)
        #expect(tail.finish(recognizesTap: true) == .none)
    }

    @Test func shuttlePublishesImmediateAndClockFramesExactlyOnce() {
        var session = TouchWidgetTrackpadShuttleSession()
        let firstBegin = session.begin(fromFrame: 10, fps: 10, totalFrames: 100)
        let duplicateBegin = session.begin(
            fromFrame: 50,
            fps: 60,
            totalFrames: 1_000
        )
        #expect(firstBegin == .init(frame: 10, didActivate: true))
        #expect(duplicateBegin == .init(frame: 10, didActivate: false))
        #expect(session.activationCount == 1)

        let deadZone = session.update(displacement: 23.99)
        #expect(deadZone.frameToPublish == nil)
        #expect(deadZone.frame == 10)
        let engagement = session.update(displacement: 24)
        #expect(engagement.frameToPublish == 11)
        #expect(engagement.didCrossDetent)
        let speedChange = session.update(displacement: 50)
        #expect(speedChange.frameToPublish == nil)
        #expect(speedChange.signedStep == 2)
        #expect(speedChange.didCrossDetent)
        let firstTick = session.tick(deltaTime: 0.05)
        let secondTick = session.tick(deltaTime: 0.05)
        let firstSessionEnd = session.end()
        let duplicateSessionEnd = session.end()
        #expect(firstTick.frameToPublish == nil)
        #expect(secondTick.frameToPublish == 12)
        #expect(firstSessionEnd == .init(settledFrame: 12, effectiveAudioRate: 0))
        #expect(duplicateSessionEnd == nil)
        #expect(session.activationCount == session.deactivationCount)

        var clamped = TouchWidgetTrackpadShuttleSession()
        _ = clamped.begin(fromFrame: Int.max, fps: .nan, totalFrames: 100)
        let terminal = clamped.update(displacement: 24)
        #expect(terminal.frame == 99)
        #expect(terminal.frameToPublish == nil)
        #expect(terminal.effectiveAudioRate == 0)

        var configured = TouchWidgetTrackpadShuttleSession()
        _ = configured.begin(
            fromFrame: 10,
            fps: 30,
            totalFrames: 1_000,
            maximumRate: 2
        )
        let capped = configured.update(displacement: 10_000)
        #expect(configured.maximumRate == 2)
        #expect(capped.rate == 2)
    }

    @Test func detentBoundaryAndJitterSessionsResetAtGestureEnd() {
        var detent = TouchWidgetTrackpadFrameDetentSession()
        let initialDetent = detent.note(frame: 10)
        let threeDetents = detent.note(frame: 13)
        let collapsedDetents = detent.note(frame: 30)
        #expect(initialDetent == .init(detentCount: 0, hapticTickCount: 0))
        #expect(threeDetents == .init(detentCount: 3, hapticTickCount: 3))
        #expect(collapsedDetents == .init(detentCount: 17, hapticTickCount: 1))
        detent.end()
        #expect(detent.lastFrame == nil)

        var boundary = TouchWidgetTrackpadBoundarySession()
        boundary.begin(
            atFrame: 0,
            index: .init(subtitleFrames: [10, 20], clipFrames: [10, 30])
        )
        let sharedBoundary = boundary.note(frame: 10)
        let forwardBoundaries = boundary.note(frame: 35)
        let reverseBoundaries = boundary.note(frame: 15)
        #expect(sharedBoundary == [.subtitle, .clip])
        #expect(forwardBoundaries == [.subtitle, .clip])
        #expect(reverseBoundaries == [.subtitle, .clip])
        boundary.end()
        #expect(boundary.lastFrame == nil)

        var jitter = TouchWidgetTrackpadPlayheadJitterSession()
        let anchorFrame = jitter.filteredFrame(100, finished: false)
        let forwardFrame = jitter.filteredFrame(101, finished: false)
        let suppressedReverse = jitter.filteredFrame(100, finished: false)
        let finishedFrame = jitter.filteredFrame(80, finished: true)
        let resetFrame = jitter.filteredFrame(70, finished: false)
        #expect(anchorFrame == 100)
        #expect(forwardFrame == 101)
        #expect(suppressedReverse == 101)
        #expect(finishedFrame == 80)
        #expect(resetFrame == 70)
    }

    @Test func geometryHistoryNavigationAndPresentationStateArePackageOwned() {
        let geometry = TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
            first: .zero,
            second: CGPoint(x: 6, y: 8)
        )
        #expect(geometry == .init(centroid: CGPoint(x: 3, y: 4), distance: 10))
        #expect(TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
            first: CGPoint(x: CGFloat.nan, y: 0),
            second: .zero
        ) == nil)
        #expect(TouchWidgetTrackpadTouchGeometry.twoFingerGeometry(
            first: CGPoint(x: -CGFloat.greatestFiniteMagnitude, y: 0),
            second: CGPoint(x: CGFloat.greatestFiniteMagnitude, y: 0)
        ) == nil)
        #expect(TouchWidgetTrackpadTouchGeometry.clampedX(120, width: 100) == 100)
        #expect(TouchWidgetTrackpadTouchGeometry.pinchMagnification(
            currentDistance: 50,
            startDistance: 100
        ) == 0.5)

        var history = TouchWidgetTrackpadHistorySuppressionState()
        let suppressionExpiry = history.suppress(currentTime: 10, duration: 0.5)
        #expect(suppressionExpiry == 10.5)
        #expect(!history.isSuppressed(touchCount: 1, currentTime: 10.25))
        #expect(history.isSuppressed(touchCount: 2, currentTime: 10.25))
        #expect(history.isSuppressed(touchCount: 3, currentTime: 10.25))
        #expect(!history.isSuppressed(touchCount: 2, currentTime: 10.5))
        #expect(history.remainingDuration(at: 10.25) == 0.25)
        _ = history.suppress(
            currentTime: TimeInterval.greatestFiniteMagnitude,
            duration: TimeInterval.greatestFiniteMagnitude
        )
        #expect(history.remainingDuration(
            at: -TimeInterval.greatestFiniteMagnitude
        ).isFinite)
        history.reset()
        #expect(history.suppressedUntil == 0)

        #expect(TouchWidgetTrackpadNavigationPolicy.globalCanvasPanSensitivity == 0.32)
        #expect(TouchWidgetTrackpadNavigationPolicy.detailedPinchSensitivity == 0.56)
        #expect(TouchWidgetTrackpadNavigationPolicy.preciseFallbackSensitivity(
            slowdownFactor: 2
        ) == CGFloat(1) / 6)
        #expect(TouchWidgetTrackpadNavigationPolicy.relativePinchScale(
            targetScale: 4,
            baseScale: 2
        ) == 2)
        #expect(TouchWidgetTrackpadNavigationPolicy.zoomSensitivityMultiplier(
            currentScale: 1,
            minimumScale: 1,
            maximumScale: 100
        ) == 1.8)
        #expect(TouchWidgetTrackpadNavigationPolicy.zoomSensitivityMultiplier(
            currentScale: 100,
            minimumScale: 1,
            maximumScale: 100
        ) == 1)

        let voice = TouchWidgetTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: false,
            hasVoiceScriptRecordingSegment: true,
            isSpeechSessionActive: nil,
            hasVoiceSpeechSession: true,
            isVoiceInputPanelVisible: false,
            isTouchWidgetPopupPresented: true
        )
        #expect(voice.isSpecialAreaPopupVisible)
        #expect(voice.specialAreaRemainsEnabled)
        #expect(voice.isVoiceSessionRecording)
        #expect(voice.showsSpeechPanel)
        #expect(voice.specialMode == .script(isRecording: true))

        let centers = TouchWidgetTrackpadDotPatternGeometry.centers(
            in: CGSize(width: 50, height: 50),
            excludedRects: [CGRect(x: 13, y: 13, width: 2, height: 2)]
        )
        #expect(!centers.contains(CGPoint(x: 14, y: 14)))
        #expect(!centers.isEmpty)
        #expect(TouchWidgetTrackpadControlAction.playback.requiresLoadedVideo)
        #expect(!TouchWidgetTrackpadControlAction.previous.requiresLoadedVideo)
        #expect(TouchWidgetTrackpadControlAction.playback.isInteractionEnabled(
            baseEnabled: false,
            isVideoLoaded: false,
            preservesKeyboardOnPress: true
        ))
        #expect(PackagedLandscapeEditingZoomWidgetMetrics.buttonSize(
            slotSize: CGSize(width: 120, height: 28)
        ) >= PackagedLandscapeEditingZoomWidgetMetrics.minimumButtonSize)
    }

    @Test func numericTrackpadPoliciesFailClosedAndSaturateExtremes() {
        #expect(TouchWidgetTrackpadPanPolicy.viewportTranslation(
            forTouchTranslation: .nan
        ) == 0)
        #expect(TouchWidgetTrackpadPanPolicy.navigationFractionDelta(
            forTouchTranslation: .infinity,
            touchWidth: 100,
            sensitivity: 1
        ) == 0)
        #expect(TouchWidgetTrackpadPanPolicy.detailPlayheadFrame(
            anchorFrame: Int.max,
            viewportTranslationX: 1,
            contentWidth: 1,
            totalFrames: 100,
            sensitivity: 1
        ) == 99)
        #expect(TouchWidgetTrackpadShuttlePolicy.advancedFrame(
            currentFrame: Int.max,
            frameAdvance: Int.max,
            totalFrames: 100
        ) == 99)
        #expect(TouchWidgetTrackpadShuttlePolicy.advancedFrame(
            currentFrame: Int.min,
            frameAdvance: -1,
            totalFrames: 100
        ) == 0)
        #expect(TrackpadFrameDetentMetrics.detentCount(
            fromFrame: Int.min,
            toFrame: Int.max
        ) == Int.max)
        #expect(TrackpadFrameDetentMetrics.stepDelta(
            translation: .greatestFiniteMagnitude
        ) == nil)
        #expect(TrackpadFrameDetentMetrics.steppedValue(
            anchor: Int.max,
            translation: 16,
            lowerBound: 0,
            upperBound: 100
        ) == 100)
    }

    @Test func stationaryLongPressBeginsSlowSearchWithoutClaimingFastSearch() {
        #expect(TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
            elapsedTime: 0.18,
            travelDistanceSquared: 4
        ))
        #expect(!TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
            elapsedTime: 0.17,
            travelDistanceSquared: 4
        ))
        #expect(!TouchWidgetTrackpadLongPressPolicy.shouldBeginSlowSearch(
            elapsedTime: 0.30,
            travelDistanceSquared: 13 * 13
        ))
        #expect(
            TouchWidgetTrackpadGesturePolicy.singleFingerDecision(
                startPoint: .zero,
                currentPoint: CGPoint(x: 2, y: 0),
                elapsedTime: 0.18
            ) == .preciseSearch
        )
        #expect(TouchWidgetTrackpadLongPressPolicy.shouldBeginShuttle(
            elapsedTime: 0.18,
            travelDistanceSquared: 4
        ))
    }

    @Test func heldDoubleTapDragBeginsFastSearchPastTheSlipZone() {
        #expect(!TouchWidgetTrackpadShuttlePolicy.isEngaged(displacement: 23.99))
        #expect(TouchWidgetTrackpadShuttlePolicy.isEngaged(displacement: 24))
        #expect(TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: 24) == 1)
        #expect(TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: -24) == -1)
        #expect(
            TouchWidgetTrackpadShuttlePolicy.speedSteps(maximumRate: 2)
                == [1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2]
        )
        for maximum in 2...6 {
            let rates = TouchWidgetTrackpadShuttlePolicy.speedSteps(
                maximumRate: Double(maximum)
            )
            #expect(rates.count == 11)
            #expect(rates.first == 1)
            #expect(rates.last == Double(maximum))
        }
        let invalidMaximums: [(Double, Double)] = [
            (.nan, 6),
            (.infinity, 6),
            (-.infinity, 6),
            (.greatestFiniteMagnitude, 6),
            (-.greatestFiniteMagnitude, 2)
        ]
        for (input, expected) in invalidMaximums {
            #expect(
                TouchWidgetTrackpadShuttlePolicy.normalizedMaximumRate(input)
                    == expected
            )
            #expect(
                TouchWidgetTrackpadShuttlePolicy.speedSteps(maximumRate: input).last
                    == expected
            )
        }
        var extremeMaximumSession = TouchWidgetTrackpadShuttleSession()
        _ = extremeMaximumSession.begin(
            fromFrame: 0,
            fps: 30,
            totalFrames: 1_000,
            maximumRate: .greatestFiniteMagnitude
        )
        #expect(extremeMaximumSession.maximumRate == 6)
        #expect(extremeMaximumSession.update(displacement: 10_000).rate == 6)
        #expect(
            TouchWidgetTrackpadShuttlePolicy.rate(
                forDisplacement: 10_000,
                maximumRate: 2
            ) == 2
        )
        #expect(TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
            previousSignedStep: 0,
            currentSignedStep: 1
        ) == 1)
        #expect(TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
            previousSignedStep: 0,
            currentSignedStep: -1
        ) == -1)
        #expect(TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
            previousSignedStep: 1,
            currentSignedStep: 2
        ) == 0)
        #expect(
            TouchWidgetTrackpadShuttleAudioRatePolicy.effectiveRate(
                shuttleRate: 2,
                frame: 10,
                totalFrames: 100
            ) == 2
        )
    }

    @Test func selectedHalfSpeedModeDoublesNavigationWithoutChangingItsLabel() {
        let base = TrackpadFrameDetentMetrics.preciseScrubPointsPerFrame
        let previous = TouchWidgetTrackpadPreciseScrubPolicy.pointsPerFrame(
            base: base,
            rate: TouchWidgetTrackpadPreciseScrubPolicy.defaultRate
        )
        let current = TouchWidgetTrackpadPreciseScrubPolicy.pointsPerFrame(
            base: base,
            rate: TouchWidgetTrackpadPreciseScrubPolicy.defaultRate,
            speedMultiplier:
                TouchWidgetTrackpadPreciseScrubPolicy.selectedModeSpeedMultiplier
        )

        #expect(TouchWidgetTrackpadPreciseScrubPolicy.defaultRate == 0.5)
        #expect(TouchWidgetTrackpadPreciseScrubPolicy.label(for: 0.5) == "x0.5")
        #expect(previous == 32)
        #expect(current == 16)
    }

    @Test func homeRecentRoutingLivesBesideTheOtherPresentationGates() {
        let state = HomeRecentProjectTrackpadRouting.trackpadState(
            isHomeRecentListVisible: true,
            entryCount: 12,
            highlightedIndex: 8
        )
        #expect(state == .init(highlightedIndex: 4, visibleEntryCount: 5))
        #expect(
            HomeRecentProjectTrackpadRouting.targetIndex(
                anchorIndex: 1,
                translationY: 32,
                visibleEntryCount: 5
            ) == 2
        )
    }

    @Test func popupRoutingAndPlacementArePackageOwned() {
        #expect(PackagedTouchWidgetPopupInteractionState.idle.allowsTrackpadGestures)
        #expect(
            PackagedTouchWidgetPopupInteractionState.subtitleSplitPresented
                .trackpadFrameDestination == .subtitleSplitDivider
        )
        #expect(!PackagedTouchWidgetPopupInteractionState.popupPresented.allowsTrackpadGestures)
        #expect(
            PackagedTouchWidgetTrackpadGestureRoute.resolve(
                destination: .subtitleSplitDivider,
                claimsSubtitleSplitHandle: true,
                claimsHomeRecentList: false,
                claimsSubtitleSplitTapAction: true
            ) == .subtitleSplitTapAction
        )

        let placement = PackagedTouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1_024, height: 768),
            keyboardHeight: 300
        )
        #expect(placement.availableRect == CGRect(x: 0, y: 0, width: 1_024, height: 460))
        #expect(placement.contentMaxSize.width == 420)
        #expect(placement.contentMaxSize(for: "split").width == 450.56)
        #expect(placement.isClampedByKeyboard)
        #expect(placement.separatedFromKeyboard(
            contentFrame: CGRect(x: 0, y: 0, width: 100, height: 450)
        ))
    }

    @Test func measuredAndPredictedTouchPoliciesArePackageOwned() {
        let samples = TouchWidgetTrackpadMeasuredTouchPolicy.chronological([
            .init(timestamp: 2, location: CGPoint(x: 2, y: 0)),
            .init(timestamp: 1, location: CGPoint(x: 1, y: 0))
        ])
        #expect(samples.map(\.timestamp) == [1, 2])
        #expect(
            TouchWidgetTrackpadPredictedTouchPolicy.previewPoint(
                actual: .zero,
                coalesced: CGPoint(x: 1, y: 0),
                predicted: nil
            ) == CGPoint(x: 1, y: 0)
        )
    }

    @Test func draftDismissControlColumnAndVoiceSurfaceDecisionsArePackageOwned() {
        #expect(
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: true,
                hasSubtitleSplitDraft: true
            ) == .silenceDraft
        )
        #expect(
            TouchWidgetDraftDismissPolicy.dismissTarget(
                hasSilencePlayheadAddDraft: false,
                hasSubtitleSplitDraft: true
            ) == .subtitleSplitDraft
        )
        #expect(
            TouchWidgetTrackpadControlColumnPolicy
                .usesFloatingPortraitControlColumn(
                    isPortrait: true,
                    keepsTouchWidgetVisibleDuringEditing: false
                )
        )
        #expect(
            TouchWidgetTrackpadControlColumnPolicy.specialMode(
                isVoiceScriptStyleMode: true,
                isVoiceSessionRecording: true
            ) == .script(isRecording: true)
        )
        #expect(
            TouchWidgetTrackpadControlColumnPolicy.speechPanelWidth(
                specialAreaWidth: 80,
                mainTrackpadWidth: 400
            ) == 170
        )
        #expect(
            !TouchWidgetTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnIsLeft: true,
                forceRightForLandscapeTextEditing: true
            )
        )
        #expect(
            TouchWidgetTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
                voiceScriptIsActive: false,
                hasVoiceSpeechSession: true,
                isVoiceInputPanelVisible: false
            )
        )
        #expect(
            !TouchWidgetTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: true,
                isSpecialAreaPopupVisible: false
            )
        )
        #expect(
            TouchWidgetTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                isSpeechSessionActive: nil,
                hasVoiceScriptRecordingSegment: true
            )
        )
        #expect(
            !TouchWidgetTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
                isSpeechSessionActive: false,
                hasVoiceScriptRecordingSegment: true
            )
        )
        #expect(
            TouchWidgetTrackpadVoiceSurfacePolicy.showsSpeechPanel(
                hasVoiceSpeechSession: true
            )
        )
    }

    @Test func secondTwoFingerTapAlignsBoundaryAndNeverCreatesMarker() {
        #expect(TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
            touchCount: 2,
            isSecondNearbyTwoFingerTap: false
        ) == .scheduleUndo)
        #expect(TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
            touchCount: 2,
            isSecondNearbyTwoFingerTap: true
        ) == .alignNearestSubtitleBoundary)
        #expect(TouchWidgetTrackpadTapPolicy.multiFingerTapResolution(
            touchCount: 2,
            isSecondNearbyTwoFingerTap: true,
            allowsBoundaryAlignment: false
        ) == .scheduleUndo)
    }

    @Test func boundaryIndexFindsSubtitleAndClipCrossingsInBothDirections() {
        let index = TouchWidgetSegmentBoundaryIndex(
            subtitleFrames: [30, 60, 60],
            clipFrames: [45, 60, 90]
        )
        #expect(index.subtitleFrames == [30, 60])
        #expect(index.crossings(fromFrame: 20, toFrame: 50) == [.subtitle, .clip])
        #expect(index.crossings(fromFrame: 80, toFrame: 55) == [.subtitle, .clip])
        #expect(index.crossings(fromFrame: 61, toFrame: 89).isEmpty)
    }

    @Test func boundaryCrossingIncludesDestinationAndExcludesOriginInBothDirections() {
        let index = TouchWidgetSegmentBoundaryIndex(
            subtitleFrames: [30],
            clipFrames: []
        )

        #expect(index.crossings(fromFrame: 29, toFrame: 30) == .subtitle)
        #expect(index.crossings(fromFrame: 30, toFrame: 31).isEmpty)
        #expect(index.crossings(fromFrame: 31, toFrame: 30) == .subtitle)
        #expect(index.crossings(fromFrame: 30, toFrame: 29).isEmpty)
    }

    @Test func packagedPanMappingKeepsFreeContinuousTravel() {
        #expect(TouchWidgetTrackpadPanPolicy.viewportX(
            forTouchX: 25,
            touchWidth: 100,
            viewportWidth: 400
        ) == 100)
        #expect(TouchWidgetTrackpadPanPolicy.viewportDelta(
            forTouchTranslation: 12.5,
            touchWidth: 100,
            viewportWidth: 400
        ) == 50)
    }

    // MARK: - Presentation-scoped trackpad routing

    @Test func onlyOnePresentationScopedGateMayClaimThePad() {
        #expect(TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented: false,
            isVideoFrameJumpPresented: false,
            isHomeRecentListVisible: false
        ) == .none)
        #expect(TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented: true,
            isVideoFrameJumpPresented: true,
            isHomeRecentListVisible: true
        ) == .subtitleSplit)
        #expect(TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented: false,
            isVideoFrameJumpPresented: true,
            isHomeRecentListVisible: true
        ) == .videoFrameJump)
        #expect(TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented: false,
            isVideoFrameJumpPresented: false,
            isHomeRecentListVisible: true
        ) == .homeRecentList)
        #expect(TouchWidgetTrackpadPresentationPolicy.isMutuallyExclusive(
            isSubtitleSplitPresented: true,
            isVideoFrameJumpPresented: false,
            isHomeRecentListVisible: false
        ))
        #expect(!TouchWidgetTrackpadPresentationPolicy.isMutuallyExclusive(
            isSubtitleSplitPresented: true,
            isVideoFrameJumpPresented: true,
            isHomeRecentListVisible: false
        ))
    }

    @Test func dismissingAGateRestoresEveryShippedPadContract() {
        for input in [
            TouchWidgetTrackpadInputKind.drag,
            .tap,
            .doubleTap,
            .twoFinger
        ] {
            #expect(SubtitleSplitTrackpadHandleRouting.route(
                isSplitDialogPresented: false,
                input: input
            ) == .shippedTrackpadContract)
            #expect(VideoFrameJumpTrackpadRouting.route(
                isFrameJumpPopupPresented: false,
                input: input
            ) == .shippedTrackpadContract)
        }
        #expect(SubtitleSplitTrackpadHandleRouting.route(
            isSplitDialogPresented: true,
            input: .drag
        ) == .splitHandle)
        #expect(SubtitleSplitTrackpadHandleRouting.route(
            isSplitDialogPresented: true,
            input: .tap
        ) == .cancelSplit)
        #expect(SubtitleSplitTrackpadHandleRouting.route(
            isSplitDialogPresented: true,
            input: .doubleTap
        ) == .confirmSplit)
        #expect(SubtitleSplitTrackpadHandleRouting.route(
            isSplitDialogPresented: true,
            input: .twoFinger
        ) == .shippedTrackpadContract)

        #expect(VideoFrameJumpTrackpadRouting.route(
            presentation: .videoFrameJump,
            input: .drag
        ) == .frameJumpValue)
        #expect(VideoFrameJumpTrackpadRouting.route(
            presentation: .videoFrameJump,
            input: .tap
        ) == .cancelFrameJump)
        #expect(VideoFrameJumpTrackpadRouting.route(
            presentation: .videoFrameJump,
            input: .doubleTap
        ) == .shippedTrackpadContract)
        // The split dialog outranks the popup, so the popup routes nothing.
        #expect(VideoFrameJumpTrackpadRouting.route(
            presentation: .subtitleSplit,
            input: .drag
        ) == .shippedTrackpadContract)
    }

    @Test func popupDragMappingsReachEveryValueTheyAdvertise() {
        #expect(SubtitleSplitTrackpadHandleRouting.targetCursor(
            anchorCursor: 3,
            translationX: 32,
            textLength: 10
        ) == 5)
        #expect(SubtitleSplitTrackpadHandleRouting.targetCursor(
            anchorCursor: 3,
            translationX: 1_000,
            textLength: 10
        ) == 10)
        #expect(SubtitleSplitTrackpadHandleRouting.targetCursor(
            anchorCursor: 3,
            translationX: 32,
            textLength: 0
        ) == nil)

        // The popup's range is 0...totalFrames, not the last frame INDEX.
        #expect(VideoFrameJumpTrackpadRouting.targetFrame(
            anchorFrame: 10,
            translationX: 1_000,
            totalFrames: 24
        ) == 24)
        #expect(VideoFrameJumpTrackpadRouting.targetFrame(
            anchorFrame: 10,
            translationX: -1_000,
            totalFrames: 24
        ) == 0)
        #expect(VideoFrameJumpTrackpadRouting.targetFrame(
            anchorFrame: 10,
            translationX: 15,
            totalFrames: 24
        ) == 10)
        #expect(VideoFrameJumpTrackpadRouting.targetFrame(
            anchorFrame: 10,
            translationX: 32,
            totalFrames: 0
        ) == nil)
    }

    @Test func aDebouncedCancelBelongsToTheExactPresentationThatScheduledIt() {
        let scheduled = UUID()
        #expect(VideoFrameJumpTrackpadRouting.allowsDebouncedCancel(
            scheduledPresentation: scheduled,
            presentedPresentation: scheduled
        ))
        #expect(!VideoFrameJumpTrackpadRouting.allowsDebouncedCancel(
            scheduledPresentation: scheduled,
            presentedPresentation: UUID()
        ))
        #expect(!VideoFrameJumpTrackpadRouting.allowsDebouncedCancel(
            scheduledPresentation: scheduled,
            presentedPresentation: nil
        ))
    }

    // MARK: - Video-surface drag ownership

    private func probe(
        x: CGFloat,
        y: CGFloat,
        isEnabled: Bool = true,
        trailing: CGFloat = 0,
        corner: CGFloat = 0
    ) -> VideoSurfaceDragOwnershipGeometry.StageProbe {
        VideoSurfaceDragOwnershipGeometry.StageProbe(
            localPoint: CGPoint(x: x, y: y),
            bounds: CGRect(x: 0, y: 0, width: 400, height: 200),
            isEnabled: isEnabled,
            trailingExclusionWidth: trailing,
            bottomCornerExclusionSize: corner
        )
    }

    @Test func stageGeometryExcludesTheControlColumnAndBothBottomCorners() {
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 200)
        #expect(VideoSurfaceDragOwnershipGeometry.ownsStartPoint(
            CGPoint(x: 100, y: 100),
            in: bounds,
            trailingExclusionWidth: 40,
            bottomCornerExclusionSize: 30
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.ownsStartPoint(
            CGPoint(x: 380, y: 100),
            in: bounds,
            trailingExclusionWidth: 40,
            bottomCornerExclusionSize: 30
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.ownsStartPoint(
            CGPoint(x: 10, y: 190),
            in: bounds,
            trailingExclusionWidth: 40,
            bottomCornerExclusionSize: 30
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.ownsStartPoint(
            CGPoint(x: 500, y: 100),
            in: bounds,
            trailingExclusionWidth: 0,
            bottomCornerExclusionSize: 0
        ))
    }

    @Test func everyDirectionIsOwnedAboveTheMinimumComponent() {
        #expect(VideoSurfaceDragOwnershipGeometry.ownsPan(
            translation: CGPoint(x: 1, y: 0),
            isEnabled: true
        ))
        #expect(VideoSurfaceDragOwnershipGeometry.ownsPan(
            translation: CGPoint(x: 0, y: -1),
            isEnabled: true
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.ownsPan(
            translation: CGPoint(x: 0.5, y: 0.5),
            isEnabled: true
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.ownsPan(
            translation: CGPoint(x: 40, y: 40),
            isEnabled: false
        ))
    }

    @Test func theClaimIsResolvedAcrossEveryLiveStage() {
        #expect(VideoSurfaceDragOwnershipGeometry.claimIndex(among: []) == nil)
        #expect(VideoSurfaceDragOwnershipGeometry.refusal(among: []) == .noLiveStage)

        let outside = probe(x: 900, y: 900)
        #expect(VideoSurfaceDragOwnershipGeometry.claimIndex(among: [outside]) == nil)
        #expect(VideoSurfaceDragOwnershipGeometry.refusal(among: [outside]) == .outsideStage)

        let disabled = probe(x: 100, y: 100, isEnabled: false)
        #expect(VideoSurfaceDragOwnershipGeometry.claimIndex(among: [disabled]) == nil)
        #expect(VideoSurfaceDragOwnershipGeometry.refusal(among: [disabled]) == .disabledStage)

        let excluded = probe(x: 390, y: 100, trailing: 40)
        #expect(VideoSurfaceDragOwnershipGeometry.refusal(among: [excluded]) == .excludedControl)

        // The second, live stage wins even when the first was bound earlier.
        let live = probe(x: 100, y: 100)
        #expect(VideoSurfaceDragOwnershipGeometry.claimIndex(
            among: [outside, live]
        ) == 1)
    }

    @Test func theClaimPointIsWhereTheDragBegan() {
        let touchDown = CGPoint(x: 10, y: 10)
        let live = CGPoint(x: 300, y: 300)
        #expect(VideoSurfaceDragOwnershipGeometry.claimPointSource(
            hasTouchDownPoint: true,
            activeTouchCount: 1
        ) == .touchDown)
        #expect(VideoSurfaceDragOwnershipGeometry.claimPointSource(
            hasTouchDownPoint: true,
            activeTouchCount: 0
        ) == .recognizerLive)
        #expect(VideoSurfaceDragOwnershipGeometry.claimPoint(
            touchDownWindowPoint: touchDown,
            liveWindowPoint: live,
            activeTouchCount: 1
        ) == touchDown)
        // An indirect scroll carries no touch and keeps the live location.
        #expect(VideoSurfaceDragOwnershipGeometry.claimPoint(
            touchDownWindowPoint: touchDown,
            liveWindowPoint: live,
            activeTouchCount: 0
        ) == live)
        #expect(VideoSurfaceDragOwnershipGeometry.claimPoint(
            touchDownWindowPoint: nil,
            liveWindowPoint: live,
            activeTouchCount: 1
        ) == live)
    }

    @Test func theBeginEndPairCannotBeSplitBySecondTouchOrUnregister() {
        #expect(VideoSurfaceDragOwnershipGeometry.allowsPanClaimReassignment(
            hasLivePanOwner: false
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.allowsPanClaimReassignment(
            hasLivePanOwner: true
        ))
        #expect(VideoSurfaceDragOwnershipGeometry.panEndTarget(
            livePanOwner: "owner",
            currentClaim: "claim"
        ) == "owner")
        #expect(VideoSurfaceDragOwnershipGeometry.panEndTarget(
            livePanOwner: String?.none,
            currentClaim: "claim"
        ) == "claim")
        #expect(VideoSurfaceDragOwnershipGeometry.forcesPanEndOnUnregister(
            livePanOwner: "a",
            unregistering: "a"
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.forcesPanEndOnUnregister(
            livePanOwner: "a",
            unregistering: "b"
        ))
        #expect(!VideoSurfaceDragOwnershipGeometry.forcesPanEndOnUnregister(
            livePanOwner: String?.none,
            unregistering: "b"
        ))
    }

    @Test func enablementNamesItsCauseAndUnloadedVideoOutranksEveryOverlay() {
        #expect(VideoSurfaceDragOwnershipGeometry.enablement(
            isVideoLoaded: false,
            isCanvasControlsPresented: true,
            isCanvasAdjustModeActive: true
        ) == .noVideoLoaded)
        #expect(VideoSurfaceDragOwnershipGeometry.enablement(
            isVideoLoaded: true,
            isCanvasControlsPresented: true,
            isCanvasAdjustModeActive: true
        ) == .canvasControlsPresented)
        #expect(VideoSurfaceDragOwnershipGeometry.enablement(
            isVideoLoaded: true,
            isCanvasControlsPresented: false,
            isCanvasAdjustModeActive: true
        ) == .canvasAdjustModeActive)
        let enabled = VideoSurfaceDragOwnershipGeometry.enablement(
            isVideoLoaded: true,
            isCanvasControlsPresented: false,
            isCanvasAdjustModeActive: false
        )
        #expect(enabled == .enabled)
        #expect(enabled.isEnabled)
        #expect(!VideoSurfaceDragOwnershipGeometry.Enablement.noVideoLoaded.isEnabled)
        #expect(
            VideoSurfaceDragOwnershipGeometry.Enablement.noVideoLoaded.rawValue
                == "no_video_loaded"
        )
    }

    // MARK: - Bottom-menu status placement

    @Test func statusRowsAreCenteredInTheFooterBand() {
        let layout = BottomMenuStatusLineLayout(
            fontSize: 10,
            lineHeight: 11.5,
            lineSpacing: 0
        )
        #expect(layout.stackHeight(forLineCount: 0) == 0)
        #expect(layout.stackHeight(forLineCount: 3) == 34.5)
        #expect(BottomMenuStatusStripPlacementPolicy
            .groupCenterY(inFooterBandHeight: 44) == 22)
        #expect(BottomMenuStatusStripPlacementPolicy
            .groupCenterY(inFooterBandHeight: -5) == 0)
    }

    @Test func theStripKeepsItsBottomAnchorUnlessTheTransportTakesTheBandFloor() {
        let stripHeight = BottomMenuStatusStripPlacementPolicy
            .stripHeight(stackHeight: 34.5)
        #expect(stripHeight == 38.5)

        let bandHeight: CGFloat = 44
        // Resting lane: the transport overhangs the band's TOP edge.
        let resting = BottomMenuStatusStripPlacementPolicy.stripCenterY(
            stripHeight: stripHeight,
            bandHeight: bandHeight,
            transportTopY: -20,
            transportBottomY: 20
        )
        #expect(resting + stripHeight / 2
            == bandHeight - BottomMenuStatusStripPlacementPolicy.stripBottomGap)

        // Keyboard-edge lane: the transport reaches the band's bottom edge.
        let lifted = BottomMenuStatusStripPlacementPolicy.stripCenterY(
            stripHeight: stripHeight,
            bandHeight: bandHeight,
            transportTopY: 2,
            transportBottomY: 44
        )
        #expect(lifted + stripHeight / 2
            == 2 - BottomMenuStatusStripPlacementPolicy.stripBottomGap)
    }

    @Test func theStripIsCenteredAndBoundedHorizontally() {
        #expect(BottomMenuStatusStripPlacementPolicy.stripWidth(bandWidth: 0) == 150)
        #expect(BottomMenuStatusStripPlacementPolicy.stripWidth(bandWidth: 400) == 320)
        #expect(BottomMenuStatusStripPlacementPolicy.stripWidth(bandWidth: 2_000) == 420)
        #expect(BottomMenuStatusStripPlacementPolicy.stripCenterX(bandWidth: 400) == 200)
        #expect(BottomMenuStatusStripPlacementPolicy.stripCenterX(bandWidth: -4) == 0)
    }

    // MARK: - Pencil ink color math

    @Test func quantizedColorsCarryTheirOwnIdentityAndHex() {
        let opaque = PencilInkColorMath.QuantizedColor(
            red: 255,
            green: 10,
            blue: 168,
            alpha: 1_000
        )
        #expect(opaque.isOpaque)
        #expect(opaque.hexString == "#FF0AA8")
        let wash = PencilInkColorMath.QuantizedColor(
            red: 255,
            green: 10,
            blue: 168,
            alpha: 300
        )
        #expect(!wash.isOpaque)
        #expect(Set([opaque, wash]).count == 2)
        #expect(PencilInkColorMath.quantize(1.4, scale: 255) == 255)
        #expect(PencilInkColorMath.quantize(-1, scale: 255) == 0)
    }

    @Test func hueChromaAndSaturationAgreeWithTheHSVInverse() throws {
        let grey = PencilInkColorMath.QuantizedColor(
            red: 128,
            green: 128,
            blue: 128,
            alpha: 1_000
        )
        #expect(PencilInkColorMath.hueDegrees(grey) == nil)
        #expect(PencilInkColorMath.chroma(grey) == 0)
        #expect(PencilInkColorMath.saturation(grey) == 0)

        for hue in stride(from: 0.0, to: 360.0, by: 30.0) {
            let color = PencilInkColorMath.color(
                hue: hue,
                saturation: 0.8,
                value: 0.9
            )
            let recovered = try #require(PencilInkColorMath.hueDegrees(color))
            #expect(
                PencilInkColorMath.hueDistanceDegrees(recovered, hue) < 1,
                "hue \(hue) did not survive the HSV round trip"
            )
        }
        #expect(PencilInkColorMath.hueDistanceDegrees(350, 10) == 20)
        #expect(PencilInkColorMath.hueDistanceDegrees(10, 190) == 180)
    }

    @Test func contrastAndCompositingFollowWCAG() {
        let white = PencilInkColorMath.QuantizedColor(
            red: 255,
            green: 255,
            blue: 255,
            alpha: 1_000
        )
        let black = PencilInkColorMath.QuantizedColor(
            red: 0,
            green: 0,
            blue: 0,
            alpha: 1_000
        )
        #expect(PencilInkColorMath.relativeLuminance(white) == 1)
        #expect(PencilInkColorMath.relativeLuminance(black) == 0)
        #expect(PencilInkColorMath.contrastRatio(of: white, on: black) == 21)
        #expect(PencilInkColorMath.contrastRatio(of: black, on: white) == 21)
        #expect(PencilInkColorMath.channelDistance(white, black) == 255)

        let halfWhite = PencilInkColorMath.QuantizedColor(
            red: 255,
            green: 255,
            blue: 255,
            alpha: 500
        )
        let composited = PencilInkColorMath.composite(halfWhite, over: black)
        #expect(composited == PencilInkColorMath.QuantizedColor(
            red: 128,
            green: 128,
            blue: 128,
            alpha: 1_000
        ))
        // A translucent foreground is scored through its composite.
        #expect(
            PencilInkColorMath.contrastRatio(of: halfWhite, on: black)
                == PencilInkColorMath.contrastRatio(of: composited, on: black)
        )
    }

    // MARK: - UI surface visibility check

    @Test func aSurfaceIsVisibleOnlyWhenMountedReadyAndLaidOut() {
        #expect(UISurfaceVisibilityCheckRule.eventName
            == "ui_surface_visibility_check")
        #expect(UISurfaceVisibilityCheckRule.sessionRecordCap == 200)
        #expect(UISurfaceVisibilityCheckRule.phaseName(epoch: 0) == "startup")
        #expect(UISurfaceVisibilityCheckRule.phaseName(epoch: 1)
            == "mode_transition")

        #expect(UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: true,
            contentReady: true,
            frameWidth: 100,
            frameHeight: 20
        ))
        #expect(!UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: false,
            contentReady: true,
            frameWidth: 100,
            frameHeight: 20
        ))
        #expect(!UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: true,
            contentReady: false,
            frameWidth: 100,
            frameHeight: 20
        ))
        #expect(!UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: true,
            contentReady: true,
            frameWidth: 0,
            frameHeight: 20
        ))
        #expect(!UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: true,
            contentReady: true,
            frameWidth: .nan,
            frameHeight: 20
        ))
    }

    // MARK: - Speaker separation confidence

    @Test func separationConfidenceKeepsItsThreeBands() {
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: 0.25,
            clusterCount: 2,
            minorityWindowShare: 0.01
        ) == .confident)
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: 0.1084,
            clusterCount: 2,
            minorityWindowShare: 0.4
        ) == .provisional)
        // Below the floor.
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: 0.02,
            clusterCount: 2,
            minorityWindowShare: 0.4
        ) == .indeterminate)
        // Degenerate minority cluster.
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: 0.1084,
            clusterCount: 2,
            minorityWindowShare: 0.05
        ) == .indeterminate)
        // One cluster is not a conversation.
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: 0.9,
            clusterCount: 1,
            minorityWindowShare: 0.5
        ) == .indeterminate)
        #expect(SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: .nan,
            clusterCount: 2,
            minorityWindowShare: 0.5
        ) == .indeterminate)
    }

    @Test func minorityWindowShareIsTheSmallestClustersShare() {
        #expect(SpeakerDiarizationSeparationPolicy.minorityWindowShare(labels: []) == 0)
        #expect(SpeakerDiarizationSeparationPolicy
            .minorityWindowShare(labels: [0, 0, 0]) == 0)
        #expect(SpeakerDiarizationSeparationPolicy
            .minorityWindowShare(labels: [0, 0, 0, 1]) == 0.25)
        #expect(SpeakerDiarizationSeparationPolicy
            .minorityWindowShare(labels: [0, 1, 1, 2, 2]) == 0.2)
    }
}
