import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// Owner 07-29 trackpad surface UX: shuttle (speed from displacement) and the
/// fixed-mapping frame detent.
///
/// The first five suites are TRIPWIRES. The shuttle claims a previously
/// held double-tap tail on a surface that already owns pan, precise scrub,
/// presentation taps, slice, pinch and the window-level undo/redo taps. If any of
/// those arbitration constants move, these fail before the behaviour ships.
struct TrackpadShuttleAndFrameDetentTests {

    // MARK: - Invariant 1/2: special buttons and reposition are untouched

    @Test func specialButtonAvailabilityContractIsUnchanged() {
        // The move-mode chord changes only the non-editing touch lifecycle;
        // every established special action keeps its availability contract.
        for action in [
            TrackpadScriptAction.previous,
            .next,
            .cursorLeft,
            .cursorRight
        ] {
            #expect(action.isInteractionEnabled(
                baseEnabled: true,
                isVideoLoaded: true,
                preservesKeyboardOnPress: false
            ))
        }
        // Transport keys still require loaded media; caret/edit keys never do.
        #expect(TrackpadScriptAction.playback.requiresLoadedVideo)
        #expect(TrackpadScriptAction.repeatPlayback.requiresLoadedVideo)
        #expect(TrackpadScriptAction.tabTiming.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.cursorLeft.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.cursorRight.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.backspace.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.space.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.restart.requiresLoadedVideo)
        #expect(!TrackpadScriptAction.recordToggle.requiresLoadedVideo)
    }

    @Test func subtitleMoveChordDefersOnlyNonEditingPreviousNextButtons() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/TrackpadSpecialTouchAreaView.swift"
        )
        #expect(source.contains("if !isEditingText &&"))
        #expect(source.contains("descriptor.action == .previous || descriptor.action == .next"))
        #expect(source.contains("subtitleMoveModeCoordinator.pressBegan(direction, pressID: pressID)"))
        #expect(source.contains("subtitleMoveModeCoordinator.pressEnded(direction, pressID: pressID)"))
        #expect(source.contains("fireDeferredActionAndEndPress()"))
        #expect(source.contains("UIApplication.willResignActiveNotification"))
        #expect(source.contains("editorInterfaceSettings.palette.subtitleMoveModeControlFill"))
    }

    @Test func longPressRepositionContractIsUnchanged() {
        #expect(WidgetRepositionGesturePolicy.activationHoldSeconds == 1.0)
        #expect(WidgetRepositionGesturePolicy.snapDistance == 44)
        #expect(WidgetRepositionGesturePolicy.minimumTravel == 12)
        #expect(WidgetRepositionGesturePolicy.snapState(
            translation: 6,
            destinationDirection: 1,
            destinationDistance: 200
        ) == .idle)
        #expect(WidgetRepositionGesturePolicy.snapState(
            translation: 60,
            destinationDirection: 1,
            destinationDistance: 200
        ) == .tracking)
        #expect(WidgetRepositionGesturePolicy.snapState(
            translation: 180,
            destinationDirection: 1,
            destinationDistance: 200
        ) == .snapped)

        let widgetHeight = WidgetRepositionGesturePolicy.playbackWidgetHeight(
            buttonSize: 40
        )
        #expect(widgetHeight == 60)
        #expect(WidgetRepositionGesturePolicy.supportsFivePlaybackSlots(
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ))
        #expect(!WidgetRepositionGesturePolicy.supportsFivePlaybackSlots(
            topLaneOffset: -80,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ))
        #expect(!WidgetRepositionGesturePolicy.supportsFivePlaybackSlots(
            topLaneOffset: -110,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ))
        #expect(WidgetRepositionGesturePolicy.supportsFivePlaybackSlots(
            topLaneOffset: -122,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ))
        #expect(!WidgetRepositionGesturePolicy.supportsFivePlaybackSlots(
            topLaneOffset: -20,
            bottomLaneOffset: -200,
            widgetHeight: widgetHeight
        ))
        #expect(WidgetRepositionGesturePolicy.playbackWidgetOffset(
            slot: .top,
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ) == -200)
        #expect(WidgetRepositionGesturePolicy.playbackWidgetOffset(
            slot: .topHalfStepDown,
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ) == -170)
        #expect(WidgetRepositionGesturePolicy.playbackWidgetOffset(
            slot: .bottomFullStepUp,
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ) == -80)
        #expect(WidgetRepositionGesturePolicy.playbackWidgetOffset(
            slot: .bottomHalfStepUp,
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ) == -50)
        #expect(WidgetRepositionGesturePolicy.playbackWidgetOffset(
            slot: .bottom,
            topLaneOffset: -200,
            bottomLaneOffset: -20,
            widgetHeight: widgetHeight
        ) == -20)

        let fiveOffsets = WidgetRepositionGesturePolicy.PlaybackVerticalSlot.allCases.map {
            WidgetRepositionGesturePolicy.playbackWidgetOffset(
                slot: $0,
                topLaneOffset: -200,
                bottomLaneOffset: -20,
                widgetHeight: widgetHeight
            )
        }
        #expect(Set(fiveOffsets).count == 5)

        let destinations: [CGFloat] = [-200, -100, 100, 200]
        #expect(WidgetRepositionGesturePolicy.candidateResolution(
            translation: 50,
            destinationOffsets: destinations
        ) == .init(candidateIndex: 2, snapState: .tracking))
        #expect(WidgetRepositionGesturePolicy.candidateResolution(
            translation: 65,
            destinationOffsets: destinations
        ) == .init(candidateIndex: 2, snapState: .snapped))
        #expect(WidgetRepositionGesturePolicy.previewOffset(
            translation: 180,
            destinationOffsets: destinations
        ) == 200)
    }

    @Test func footerBoundaryJumpButtonsRetainNormalActionOnly() throws {
        let source = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        let previousStart = try #require(source.range(of: #"accessibilityID: "button.video.prevCut""#))
        let previousEnd = try #require(source.range(
            of: #"accessibilityID: "button.video.prevFrame""#,
            range: previousStart.upperBound..<source.endIndex
        ))
        let previousButton = source[previousStart.lowerBound..<previousEnd.lowerBound]
        #expect(!previousButton.contains("subtitleMoveHoldActions:"))
        #expect(!previousButton.contains("repositionLongPressAction:"))

        let playStart = try #require(source.range(of: #"accessibilityID: "button.video.playPause""#))
        let playEnd = try #require(source.range(
            of: #"accessibilityID: "button.video.editSubtitle""#,
            range: playStart.upperBound..<source.endIndex
        ))
        let playButton = source[playStart.lowerBound..<playEnd.lowerBound]
        #expect(!playButton.contains("repositionLongPressAction:"))
        #expect(playButton.contains("longPressToggle: knobModeStore.cyclePlaybackSearchMode"))
        #expect(playButton.contains("action: onTogglePlayback"))

        let nextStart = try #require(source.range(of: #"accessibilityID: "button.video.nextCut""#))
        let nextEnd = try #require(source.range(
            // The jump buttons now carry a multitouch-cancellation gesture
            // between the view builder and the layout padding, so the old
            // `)\n }\n .padding(` terminator no longer matches. Stop at the
            // gesture instead; the slice itself ends at the same place, on the
            // closing brace of the button's view builder.
            // IPHN019A1: the jump buttons now sit inside the nine-button
            // `showsFullTransport` branch, so the next-cut button ends at the
            // branch's closing brace, right before the phone-only undo button.
            of: ")\n            }\n            if phoneCompactActions",
            range: nextStart.upperBound..<source.endIndex
        ))
        let nextButton = source[nextStart.lowerBound..<nextEnd.lowerBound]
        #expect(!nextButton.contains("subtitleMoveHoldActions:"))
        #expect(!nextButton.contains("repositionLongPressAction:"))
    }

    @Test func repositionAndShuttleCannotShareOneGesture() {
        // The retained reposition timing stays disjoint from slow search; the
        // special-area chord now owns subtitle movement instead.
        #expect(
            TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDelay
                < WidgetRepositionGesturePolicy.activationHoldSeconds
        )
        // The 자막 분할 presentation waits longer for its 확인 pair, and still
        // cannot reach the reposition hold.
        #expect(
            TimelineTrackpadGesturePolicy.presentationTapDecisionInterval
                < WidgetRepositionGesturePolicy.activationHoldSeconds
        )
    }

    // MARK: - Invariant 3: double-tap fast search

    @Test func doubleTapFastSearchKeepsTheTapArbitrationWindow() {
        #expect(TimelineTrackpadGesturePolicy.doubleTapInterval == 0.35)
        #expect(TimelineTrackpadGesturePolicy.doubleTapMaximumDistance == 24)
        #expect(TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: 100,
            lastMultiTouchInteractionTime: nil
        ))
        #expect(!TimelineTrackpadGesturePolicy.allowsDoubleTap(
            currentTime: 100,
            lastMultiTouchInteractionTime: 99.9
        ))
    }

    @Test func cancelledFirstTapOnlyArmsDoubleTapAndConsumesThePairOnce() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let packageSource = try Self.sourceText(
            "Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadRuntimeState.swift"
        )
        #expect(source.contains(
            "phase: \"cancelled\",\n            recognizesTap: false"
        ))
        #expect(!source.contains("TAPTION_XCUI_TRACKPAD_CANCELLED_TAP_AS_ENDED"))
        #expect(source.contains(
            "phase: \"ended\",\n            recognizesTap: true"
        ))

        let completionStart = try #require(
            source.range(of: "private func finishEndedTouches(")
        )
        let completionEnd = try #require(
            source.range(
                of: "private func handlePossibleDoubleTap(",
                range: completionStart.upperBound..<source.endIndex
            )
        )
        let completion = source[completionStart.lowerBound..<completionEnd.lowerBound]
        let suppressed = try #require(
            completion.range(of: "if suppressedTouchSequence != .none")
        )
        let terminalFallback = try #require(
            completion.range(of: "handleSystemDoubleTap")
        )
        #expect(suppressed.lowerBound < terminalFallback.lowerBound)
        #expect(completion.contains("shouldPreserveCancelledSingleTapAsDoubleTapCandidate("))
        #expect(completion.contains(
            "let candidateOnly = !recognizesTapsWhilePlayheadMovementForced"
        ))
        #expect(completion.contains(
            "updateSingleTapCandidateIfNeeded(candidateOnly: candidateOnly)"
        ))

        let cancelledCandidateStart = try #require(
            source.range(of: "private func shouldPreserveCancelledSingleTapAsDoubleTapCandidate(")
        )
        let candidateUpdateStart = try #require(
            source.range(
                of: "private func updateSingleTapCandidateIfNeeded(",
                range: cancelledCandidateStart.upperBound..<source.endIndex
            )
        )
        let cancelledCandidate = source[
            cancelledCandidateStart.lowerBound..<candidateUpdateStart.lowerBound
        ]
        for adapterFact in [
            "terminalPhase: phase == \"cancelled\" ? .cancelled : .ended",
            "hasSuppressedSequence: suppressedTouchSequence != .none",
            "activeTouchCount: activeTouches.count",
            "maximumTouchCount: maximumTouchCountInSequence",
            "isSingleFingerPending: mode == .singleFingerPending",
            "forcesMovementMode:\n                    forcesPlayheadMovementMode\n                    && !recognizesTapsWhilePlayheadMovementForced",
            "completedDoubleTapRecognizer.isEnabled",
            "completedDoubleTapRecognizer.state == .possible",
            "UIApplication.shared.applicationState == .active"
        ] {
            #expect(cancelledCandidate.contains(adapterFact))
        }
        #expect(cancelledCandidate.contains(
            "TouchWidgetTrackpadCancelledTapCandidatePolicy.isEligible("
        ))
        for packagedGuard in [
            "context.terminalPhase == .cancelled",
            "!context.hasSuppressedSequence",
            "context.activeTouchCount == 1",
            "context.maximumTouchCount == 1",
            "context.isSingleFingerPending",
            "!context.forcesMovementMode",
            "context.isRecognizerAwaitingContinuation",
            "context.isApplicationActive"
        ] {
            #expect(packageSource.contains(packagedGuard))
        }
        #expect(packageSource.contains(
            "holdDelay: TimeInterval = TouchWidgetTrackpadGesturePolicy.singleFingerHoldDelay"
        ))

        let candidateUpdateEnd = try #require(
            source.range(
                of: "private func cancelPendingSingleTapCandidate()",
                range: candidateUpdateStart.upperBound..<source.endIndex
            )
        )
        let candidateUpdate = source[
            candidateUpdateStart.lowerBound..<candidateUpdateEnd.lowerBound
        ]
        #expect(candidateUpdate.contains(
            "let deliversTapAction = !candidateOnly && decision == .tapAction"
        ))
        #expect(candidateUpdate.contains("guard deliversTapAction else { return }"))
        #expect(candidateUpdate.contains("self.onSingleTap(location, timing)"))

        let suppressedTeardownStart = try #require(
            source.range(of: "private func finishSuppressedTap(")
        )
        let systemFallbackStart = try #require(
            source.range(
                of: "private func handleSystemDoubleTap(",
                range: suppressedTeardownStart.upperBound..<source.endIndex
            )
        )
        let nextFunction = try #require(
            source.range(
                of: "private func markMultiTouchInteractionTimestampIfNeeded(",
                range: systemFallbackStart.upperBound..<source.endIndex
            )
        )
        let suppressedTeardown = source[
            suppressedTeardownStart.lowerBound..<systemFallbackStart.lowerBound
        ]
        let systemFallback = source[
            systemFallbackStart.lowerBound..<nextFunction.lowerBound
        ]
        for terminalPath in [suppressedTeardown, systemFallback] {
            #expect(terminalPath.contains("endKeyboardPreservingTouchIfNeeded()"))
            #expect(terminalPath.contains("finishTouchLatencySequence(phase: phase)"))
            #expect(terminalPath.contains("resetCurrentMultiFingerTapTracking()"))
        }
    }

    @Test func twoFingerDoubleTapAlignsTheNearestSubtitleBoundary() throws {
        let surface = try Self.sourceText("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let completion = try #require(surface.range(of: "private func finishMultiFingerTapIfNeeded()"))
        let completionEnd = try #require(
            surface.range(
                of: "private func emitTwoFingerSliceVisualOffset",
                range: completion.upperBound..<surface.endIndex
            )
        )
        let body = surface[completion.lowerBound..<completionEnd.lowerBound]
        #expect(body.contains("TimelineTrackpadGesturePolicy.isDoubleTwoFingerTap("))
        #expect(body.contains("case .alignNearestSubtitleBoundary:"))
        #expect(body.contains("onTwoFingerTapTriggered()"))
        #expect(body.contains("lastTwoFingerTapTimestamp = now"))
        #expect(body.contains("case .scheduleUndo:"))
        #expect(body.contains("case .redo:"))
        #expect(body.contains("scheduleTwoFingerUndo()"))
        #expect(body.contains("performHistoryAction(.undo)"))
        #expect(body.contains("performHistoryAction(.redo)"))
        #expect(surface.contains(
            "onHistoryActionTriggered: (TimelineTrackpadHistoryAction) -> Bool"
        ))

        let trackpad = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        #expect(trackpad.contains(
            "\"trackpad_two_finger_double_tap_boundary_alignment\""
        ))
        #expect(trackpad.contains("onHistoryActionTriggered: { action in"))
        #expect(trackpad.contains("triggerTrackpadMediumHaptic()"))
        let factory = try Self.sourceText("Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift")
        #expect(factory.contains("requestTrackpadNearestSubtitleBoundaryAlignment"))
        #expect(factory.contains("onTrackpadHistoryAction: { action in"))
        #expect(factory.contains("return onUndoSubtitleEdit()"))
        #expect(factory.contains("return onRedoSubtitleEdit()"))
    }

    @Test func oneFingerDoubleTapSeparatesReleasedIFromHeldFastSearch() throws {
        let surface = try Self.sourceText("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let trackpad = try Self.sourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        #expect(!surface.contains("scheduleSingleFingerMarkerHold"))
        #expect(!surface.contains("onLongPress"))
        #expect(!surface.contains("case longPress"))
        #expect(surface.contains("fastSearchTailState.finish(recognizesTap:"))
        #expect(surface.contains("TouchWidgetTrackpadFastSearchTailCompletion"))
        #expect(surface.contains("TouchWidgetTrackpadFastSearchTailState()"))
        // An ancestor recognizer may cancel raw touch delivery after it has
        // observed a valid pair. The non-cancelling UIKit recognizer preserves
        // that completed pair and every route converges on one deduplicated
        // action emitter.
        #expect(surface.contains("recognizer.numberOfTapsRequired = 2"))
        #expect(surface.contains("recognizer.allowedTouchTypes"))
        #expect(surface.contains("recognizer.cancelsTouchesInView = false"))
        #expect(surface.contains("suppressedTouchSequence == .none"))
        #expect(surface.contains("recognizesTapWhilePlayheadMovementForced("))
        #expect(surface.contains("emitCompletedDoubleTapAction("))
        #expect(surface.contains("tapSequenceState.isDuplicateCompletedAction("))
        #expect(surface.contains("onDoubleTap(location, timing)"))

        let factory = try Self.sourceText("Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift")
        #expect(surface.contains("allowsDoubleTapFastSearch"))
        #expect(surface.contains("TouchWidgetTrackpadShuttlePolicy.isEngaged("))
        #expect(surface.contains("logTouchMode(\"fast_search\""))
        #expect(surface.contains("self.beginPlayheadDragFromSingleFingerPending("))

        // The touch surface suppresses the terminal action after shuttle
        // engagement. A released pair reaches the view and then the same
        // transport-I request used by the visible button.
        #expect(trackpad.contains("onTrackpadDoubleTap("))
        #expect(trackpad.contains(
            "recognizesTapsWhilePlayheadMovementForced: claimsOneFingerTaps"
        ))
        #expect(trackpad.contains(
            "|| knobModeStore.playbackSearchMode == .precise"
        ))
        #expect(!trackpad.contains("guard claimsOneFingerTaps else { return }"))
        #expect(factory.contains(
            "SubtitleSplitTrackpadHandleRoutingPolicy.routesDoubleTapToSplitConfirm("
        ))
        #expect(factory.contains("isSplitDialogPresented: pendingSubtitleSplitDraft != nil"))
        #expect(factory.contains("confirmPendingSubtitleSplitFromKeyboard()"))
        #expect(factory.contains(
            "requestTrackpadTabTiming(source: \"trackpad_one_finger_double_tap\")"
        ))
    }

    @Test func stationaryLongPressOwnsPreciseSearchEngagement() {
        #expect(
            TimelineTrackpadGesturePolicy.shouldBeginLongPressSlowSearch(
                elapsedTime: 0.18,
                travelDistanceSquared: 0
            )
        )
        #expect(TrackpadShuttleGesturePolicy.isEngaged(
            displacement: TrackpadShuttleGesturePolicy.engagementDeadZone
        ))
        #expect(
            !TimelineTrackpadGesturePolicy.shouldBeginLongPressSlowSearch(
                elapsedTime: 0.17,
                travelDistanceSquared: 0
            )
        )
        #expect(
            !TimelineTrackpadGesturePolicy.shouldBeginLongPressSlowSearch(
                elapsedTime: 0.18,
                travelDistanceSquared:
                    TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDeadZone
                    * TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDeadZone
                    + 0.01
            )
        )
    }

    @Test func touchSurfaceWiresLongPressSlowAndDoubleTapFastSearch() throws {
        let surface = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let runtimeState = try Self.sourceText(
            "Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Interaction/TouchWidgetTrackpadRuntimeState.swift"
        )
        #expect(surface.contains("scheduleSingleFingerPlayheadHoldLock()"))
        #expect(surface.contains(
            "TimelineTrackpadGesturePolicy.shouldBeginLongPressSlowSearch("
        ))
        let holdScheduleStart = try #require(
            surface.range(of: "private func scheduleSingleFingerPlayheadHoldLock()")
        )
        let holdScheduleEnd = try #require(
            surface.range(
                of: "private func cancelSingleFingerPlayheadHoldLock()",
                range: holdScheduleStart.upperBound..<surface.endIndex
            )
        )
        let holdSchedule = surface[
            holdScheduleStart.lowerBound..<holdScheduleEnd.lowerBound
        ]
        #expect(holdSchedule.contains("switch self.onPlayheadHold()"))
        #expect(holdSchedule.contains("self.beginPlayheadDragFromSingleFingerPending("))
        #expect(holdSchedule.contains("emitCurrentLocation: true"))
        #expect(holdSchedule.contains("beganFromStationaryHold: true"))
        #expect(holdSchedule.contains(
            "self.suppressedTouchSequence = .playbackSearchModeToggle"
        ))
        #expect(surface.contains("playheadDragBeganFromStationaryHold"))
        #expect(surface.contains(
            "mode == .singleFingerPlayheadDrag,\n           playheadDragBeganFromStationaryHold"
        ))
        #expect(trackpad.contains(
            ".touchWidgetLongPressDestination"
        ))
        #expect(trackpad.contains(
            "logTrackpadGestureRoute(gesture: \"precise_search_mode_exit\")"
        ))
        #expect(trackpad.contains(
            "return destination == .precise ? .beginPlayheadDrag : .consume"
        ))
        #expect(runtimeState.contains("case playbackSearchModeToggle"))
        #expect(surface.contains("fastSearchTailState.engageFastSearch()"))
        #expect(surface.contains("onShuttleBegan(displacement)"))
        #expect(surface.contains("fastSearchTailState.finish(recognizesTap:"))
        #expect(trackpad.contains(".applyTouchWidgetFastSearchGesture()"))
        #expect(trackpad.contains("gesture: \"fast_search_mode_exit\""))
        #expect(surface.contains("onShuttleEnded()"))
        #expect(surface.contains("activeTouches.count <= 1"))
        #expect(surface.contains("finishFastSearchTail(recognizesTap: false)"))
    }

    @Test func laterSecondFingerEndsFastSearchAndReentersTwoFingerArbitration() throws {
        let surface = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let beganStart = try #require(
            surface.range(of: "override func touchesBegan(")
        )
        let beganEnd = try #require(
            surface.range(
                of: "override func touchesMoved(",
                range: beganStart.upperBound..<surface.endIndex
            )
        )
        let began = surface[beganStart.lowerBound..<beganEnd.lowerBound]
        #expect(began.contains(
            "suppressedTouchSequence == .doubleTap, activeTouches.count >= 2"
        ))
        #expect(began.contains("finishFastSearchTail(recognizesTap: false)"))
        #expect(began.contains("suppressedTouchSequence = .none"))
        #expect(began.contains("beginModeIfNeeded()"))

        let recognizerStart = try #require(
            surface.range(of: "private func handleCompletedDoubleTapRecognizer(")
        )
        let recognizerEnd = try #require(
            surface.range(
                of: "func gestureRecognizer(",
                range: recognizerStart.upperBound..<surface.endIndex
            )
        )
        let recognizer = surface[recognizerStart.lowerBound..<recognizerEnd.lowerBound]
        #expect(recognizer.contains(
            "tapSequenceState.followsFastSearchCompletion(timestamp: now)"
        ))
        #expect(recognizer.contains(
            "guard !tapSequenceState.followsFastSearchCompletion(timestamp: now) else {"
        ))
    }

    @Test func popupDisableConsumesThePersistentTouchSurfaceSession() throws {
        let surface = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        #expect(trackpad.contains(
            "isInteractionEnabled: interactionState.allowsTrackpadGestures"
        ))
        #expect(surface.contains(
            "uiView.setInteractionEnabled(isInteractionEnabled)"
        ))
        #expect(surface.contains(
            "view.setInteractionEnabled(isInteractionEnabled)"
        ))
        #expect(surface.contains(
            "completedDoubleTapRecognizer.isEnabled = isEnabled"
        ))
        #expect(surface.contains(
            "guard acceptsGestureInput,\n              recognizer.state == .ended"
        ))
        let updateStart = try #require(
            surface.range(of: "func updateUIView(")
        )
        let callbackUpdate = try #require(
            surface.range(
                of: "updateCallbacks(on: uiView)",
                range: updateStart.upperBound..<surface.endIndex
            )
        )
        let interactionUpdate = try #require(
            surface.range(
                of: "uiView.setInteractionEnabled(isInteractionEnabled)",
                range: updateStart.upperBound..<surface.endIndex
            )
        )
        #expect(interactionUpdate.lowerBound < callbackUpdate.lowerBound)

        let cancelStart = try #require(
            surface.range(of: "private func cancelActiveInteractionForDisabledSurface()")
        )
        let cancelEnd = try #require(
            surface.range(
                of: "@objc private func handleCompletedDoubleTapRecognizer(",
                range: cancelStart.upperBound..<surface.endIndex
            )
        )
        let cancel = surface[cancelStart.lowerBound..<cancelEnd.lowerBound]
        let finishMode = try #require(cancel.range(of: "finishCurrentMode()"))
        let finishTail = try #require(
            cancel.range(of: "finishFastSearchTail(recognizesTap: false)")
        )
        #expect(finishMode.lowerBound < finishTail.lowerBound)
        #expect(cancel.contains("pendingSingleTapWorkItem != nil"))
        #expect(cancel.contains("tapSequenceState.pendingSingleTap != nil"))
        #expect(cancel.contains("pendingTwoFingerUndoWorkItem != nil"))
        #expect(cancel.contains("pendingTwoFingerUndoToken != nil"))
        #expect(cancel.contains("lastTwoFingerTapTimestamp > 0"))
        #expect(cancel.contains("activeTouches.removeAll(keepingCapacity: true)"))
        #expect(cancel.contains("suppressedTouchSequence = .none"))
        #expect(cancel.contains("mode = .none"))
    }

    // MARK: - Invariant 4/5: pan, precise scrub, slice, pinch arbitration

    @Test func singleFingerArbitrationThresholdsAreUnchanged() {
        #expect(TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDelay == 0.18)
        #expect(TimelineTrackpadGesturePolicy.singleFingerPanTranslationThreshold == 4.5)
        #expect(TimelineTrackpadGesturePolicy.singleFingerPlayheadHoldDeadZone == 12)
        #expect(TimelineTrackpadGesturePolicy.singleFingerPanHighVelocityThreshold == 24)

        // The pure decision remains the precise-drag fallback. The touch
        // surface's scheduled long-press policy claims a stationary hold first.
        #expect(TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: .zero,
            currentPoint: CGPoint(x: 2, y: 0),
            elapsedTime: 0.2
        ) == .playheadDrag)
        // Still: move past the bar -> pan.
        #expect(TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: .zero,
            currentPoint: CGPoint(x: 6, y: 0),
            elapsedTime: 0.05
        ) == .pan)
        // Still: undecided inside both bars.
        #expect(TimelineTrackpadGesturePolicy.singleFingerDecision(
            startPoint: .zero,
            currentPoint: CGPoint(x: 1, y: 0),
            elapsedTime: 0.05
        ) == .pending)
    }

    @Test func twoFingerArbitrationIsUnchanged() {
        #expect(TimelineTrackpadGesturePolicy.twoFingerSliceTranslationThreshold == 14)
        #expect(TimelineTrackpadGesturePolicy.twoFingerPinchScaleThreshold == 0.005)
        #expect(TimelineTrackpadGesturePolicy.twoFingerPinchDistanceThreshold == 2.5)
        #expect(TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: .zero,
            currentCentroid: CGPoint(x: 0, y: -40),
            startDistance: 100,
            currentDistance: 100
        ) == .slice)
        #expect(TimelineTrackpadGesturePolicy.twoFingerDecision(
            startCentroid: .zero,
            currentCentroid: .zero,
            startDistance: 100,
            currentDistance: 140
        ) == .pinch)
    }

    @Test func multiFingerUndoRedoTapsAreUnchanged() {
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 2) == .undo)
        #expect(TimelineTrackpadGesturePolicy.historyAction(forTapTouchCount: 3) == .redo)
    }

    // MARK: - Shuttle speed ladder (owner Q2/Q3)

    @Test func speedLadderUsesElevenProportionalStepsForEverySelectableMaximum() {
        #expect(
            TrackpadShuttleGesturePolicy.speedSteps
                == [1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6]
        )
        #expect(TrackpadShuttleGesturePolicy.maximumRate == 6)
        #expect(TrackpadShuttleGesturePolicy.speedSteps.count == 11)
        // The selectable ladder (everything after the unchanged 24pt marker
        // dead zone) is exactly 30% longer: 16pt -> 20.8pt per band, and the
        // 6x threshold moves from 184pt to 232pt total travel.
        #expect(TrackpadShuttleGesturePolicy.previousStepBandWidth == 16)
        #expect(TrackpadShuttleGesturePolicy.dragRangeScale == 1.30)
        #expect(abs(TrackpadShuttleGesturePolicy.stepBandWidth - 20.8) < 0.001)
        #expect(abs(TrackpadShuttleGesturePolicy.maximumRateReachTravel - 232) < 0.001)

        let deadZone = TrackpadShuttleGesturePolicy.engagementDeadZone
        let band = TrackpadShuttleGesturePolicy.stepBandWidth
        for maximum in 2...6 {
            let rates = TrackpadShuttleGesturePolicy.speedSteps(
                maximumRate: Double(maximum)
            )
            #expect(rates.count == 11)
            #expect(rates.first == 1)
            #expect(rates.last == Double(maximum))
            for (index, expected) in rates.enumerated() {
                // Middle of each band, so a boundary rounding change is caught
                // by the boundary test below rather than absorbed here.
                let displacement = deadZone + band * CGFloat(index) + band / 2
                #expect(
                    TrackpadShuttleGesturePolicy.rate(
                        forDisplacement: displacement,
                        maximumRate: Double(maximum)
                    ) == expected
                )
                #expect(
                    TrackpadShuttleGesturePolicy.rate(
                        forDisplacement: -displacement,
                        maximumRate: Double(maximum)
                    ) == -expected
                )
            }
        }
        #expect(
            TrackpadShuttleGesturePolicy.speedSteps(maximumRate: 2)
                == [1, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2]
        )
        // Past the last band the rate saturates instead of running away.
        #expect(TrackpadShuttleGesturePolicy.rate(forDisplacement: 10_000) == 6)
        #expect(TrackpadShuttleGesturePolicy.rate(forDisplacement: -10_000) == -6)
    }

    @Test func touchSurfaceDoesNotOwnShuttleGuideRendering() throws {
        let source = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        #expect(!source.contains("override func draw(_ rect: CGRect)"))
        #expect(!source.contains("TrackpadShuttleGesturePolicy.speedSteps.enumerated()"))
        #expect(!source.contains("shuttleRateLabel"))
        #expect(!source.contains("shuttleGuideStep"))
        #expect(!source.contains("updateShuttleGuide(displacement:"))
        #expect(!source.contains("setNeedsDisplay()"))

        // Removing the duplicate visual owner must not change touch
        // arbitration or the shuttle's playback lifecycle.
        #expect(source.contains("onShuttleBegan(displacement)"))
        #expect(source.contains("onShuttleChanged(displacement)"))
        #expect(source.contains("onShuttleEnded()"))
    }

    @Test func fastSearchMaximumLivesInControlSettingsAndFeedsTheRuntime() throws {
        let settings = try Self.sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
        )
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )

        #expect(settings.contains("var fastSearchMaximumRateRow: some View"))
        #expect(settings.contains("settingsFastSearchMaximumRateTitle"))
        #expect(settings.contains("settingsFastSearchMaximumRateDetail"))
        #expect(settings.contains("settings.updatingFastSearchMaximumRate("))
        #expect(settings.contains("slider.settings.fast_search_maximum_rate"))
        #expect(settings.contains("fastSearchMaximumRateRow"))
        #expect(trackpad.contains(
            "maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)"
        ))
    }

    @Test func controlSlidersShareOneTrackAndValueBadgeColumnWidth() throws {
        let owner = try Self.sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        )
        let common = try Self.sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift"
        )
        let components = try Self.sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )
        let rows = try Self.sourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
        )

        #expect(owner.contains("static let sliderControlWidth = CGFloat(tokens.slider.controlWidth)"))
        #expect(owner.contains("static let sliderValueBadgeWidth = CGFloat(tokens.slider.valueBadgeWidth)"))
        #expect(components.contains("width: EditorSettingsPopupView.Metrics.sliderControlWidth"))
        #expect(components.contains("EditorSettingsPopupView.Metrics.sliderValueBadgeWidth"))
        #expect(common.contains("valueWidth: CGFloat = Metrics.sliderValueBadgeWidth"))
        #expect(!rows.contains("valueWidth:"))
    }

    @Test func selectedOrEngagedFastSearchGuideStaysOnTransportAndPreciseScrubLeavesNoVerticalRuler() throws {
        let shared = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let touchSurface = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let pad = try Self.sourceText(
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift"
        )
        let phone = try Self.sourceText(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )

        #expect(shared.contains("private struct PlaybackShuttleSpeedGuideView"))
        #expect(shared.contains("TrackpadShuttleGesturePolicy.speedSteps("))
        #expect(shared.contains(
            "maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)"
        ))
        #expect(shared.contains("if knobModeStore.playbackSearchMode == .fast"))
        #expect(shared.contains("|| knobModeStore.isFastSearchTailHeld"))
        #expect(shared.contains("|| knobModeStore.isShuttling"))
        #expect(shared.contains("knobModeStore.isShuttling\n                ? abs(knobModeStore.shuttleRate)"))
        #expect(shared.contains(": 1"))
        #expect(shared.contains("guide.video.shuttle_speed"))
        #expect(shared.contains("accessibilityValue(Self.label(for: activeMagnitude))"))
        #expect(!shared.contains("TrackpadPreciseScrubRatePolicy.rates"))
        #expect(shared.contains("activeSpeedGuidePlacement?.alignment"))
        #expect(shared.contains("PlaybackShuttleSpeedGuideView(width: transportIntrinsicWidth)"))
        #expect(shared.contains("playbackSearchModeAccent(.fast)"))
        #expect(shared.contains("palette.controlIslandPrimaryText"))
        #expect(!shared.contains("palette.primaryText.opacity(0.72)"))

        // MTE-14: the configured detail-search rate is fixed for a held
        // gesture; no vertical x0.1...x1.0 ruler or detent owner remains in
        // the touch widget.
        #expect(trackpad.contains("TrackpadPreciseScrubRatePolicy.initialRate"))
        #expect(!trackpad.contains("TimelineTrackpadPreciseScrubRateRulerView"))
        #expect(!trackpad.contains("guide.trackpad.precise_scrub_rate"))
        #expect(!trackpad.contains("forVerticalTranslation:"))
        #expect(!touchSurface.contains("TrackpadShuttleGesturePolicy.speedSteps.enumerated()"))
        #expect(touchSurface.contains("guard fastSearchTailState.engageFastSearch() else { return }"))
        #expect(touchSurface.contains("setFastSearchTailHoldPublished(true)"))
        #expect(pad.contains("shuttleGuidePlacement: isAtTop ? .below : .above"))
        #expect(phone.contains("shuttleGuidePlacement: usesTopPlaybackLane ? .below : .above"))
    }

    @Test func playbackSearchModeRoutesDirectDragWithoutPersistingPlaybackRate() throws {
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let store = try Self.sourceText(
            "Taption/UI/Release/TimelinePlayheadKnobModeStore.swift"
        )
        let transport = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        let normalPlayback = try Self.sourceText(
            "Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift"
        )
        let editingPlayback = try Self.sourceText(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )

        #expect(trackpad.contains("private var usesPersistentFastSearchRouting"))
        #expect(trackpad.contains("private var resolvedPreciseScrubRate"))
        #expect(trackpad.contains("TrackpadPreciseScrubRatePolicy.selectedModeRate"))
        #expect(trackpad.contains("if usesPersistentFastSearchRouting"))
        #expect(trackpad.contains("shuttleController.update("))
        #expect(trackpad.contains("|| knobModeStore.playbackSearchMode == .precise"))
        #expect(trackpad.contains(".applyTouchWidgetFastSearchGesture()"))
        #expect(trackpad.contains("knobModeStore.setPlaybackSearchMode(.precise)"))
        #expect(trackpad.contains("knobModeStore.setPlaybackSearchMode(.normal)"))
        #expect(trackpad.contains(
            "maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)"
        ))
        #expect(transport.contains("longPressToggle: knobModeStore.cyclePlaybackSearchMode"))
        #expect(transport.contains("action: onTogglePlayback"))
        #expect(normalPlayback.contains(
            "TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(.normal)"
        ))
        #expect(editingPlayback.contains(
            "TimelinePlayheadKnobModeStore.shared.setPlaybackSearchMode(.normal)"
        ))
        #expect(!store.contains("UserDefaults"))
        #expect(store.contains("TrackpadPreciseScrubRatePolicy.selectedModeRate"))
        #expect(!store.contains("setPlaybackRate"))
        #expect(!trackpad.contains("player.rate ="))
    }

    @Test func shuttleGuideMatchesTransportIntrinsicWidthAndClearsItsChrome() {
        let buttonSize: CGFloat = 43.4
        let buttonSpacing: CGFloat = 4.2
        #expect(PlaybackShuttleGuideLayoutPolicy.transportButtonCount == 9)
        let expectedTransportWidth = CGFloat(9) * buttonSize
            + CGFloat(8) * buttonSpacing
            + PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding * 2

        #expect(abs(
            PlaybackShuttleGuideLayoutPolicy.transportIntrinsicWidth(
                buttonSize: buttonSize,
                buttonSpacing: buttonSpacing
            ) - expectedTransportWidth
        ) < 0.001)
        #expect(PlaybackShuttleGuideLayoutPolicy.guideHeight == 38)
        #expect(PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin == 6)

        let clearDistance = PlaybackShuttleGuideLayoutPolicy.guideHeight
            + PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
        #expect(PlaybackShuttleGuidePlacement.above.verticalOffset == -clearDistance)
        #expect(PlaybackShuttleGuidePlacement.below.verticalOffset == clearDistance)

        let rates = TrackpadShuttleGesturePolicy.speedSteps
        #expect(PlaybackShuttleGuideLayoutPolicy.tickX(
            index: 0,
            tickCount: rates.count,
            guideWidth: expectedTransportWidth
        ) == PlaybackShuttleGuideLayoutPolicy.guideHorizontalInset)
        #expect(abs(
            PlaybackShuttleGuideLayoutPolicy.tickX(
                index: rates.count - 1,
                tickCount: rates.count,
                guideWidth: expectedTransportWidth
            ) - (expectedTransportWidth - PlaybackShuttleGuideLayoutPolicy.guideHorizontalInset)
        ) < 0.001)
    }

    @Test func pinchRemainderCannotBecomeAPlayheadDragAndAnchorIsLatched() throws {
        let surface = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadTouchSurface.swift"
        )
        let trackpad = try Self.sourceText(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )

        #expect(surface.contains("suppressesMultitouchRemainderUntilAllTouchesLift"))
        #expect(surface.contains("terminalMode == .pinch || terminalMode == .twoFingerSlice"))
        #expect(surface.contains("logTouchMode(\"multitouch_remainder_suppressed\""))
        #expect(surface.contains("guard !suppressesMultitouchRemainderUntilAllTouchesLift else"))
        #expect(surface.contains("guard suppressedTouchSequence == .none else"))
        #expect(trackpad.contains("@State private var trackpadPinchAnchor"))
        #expect(trackpad.contains("projectFrame: anchor.projectFrame"))
        #expect(trackpad.contains("baseScale: anchor.baseScale"))
        #expect(trackpad.contains("trackpadPinchAnchor = nil"))
    }

    @Test func everyStepBoundaryIsExactlyOneDetent() {
        let deadZone = TrackpadShuttleGesturePolicy.engagementDeadZone
        let band = TrackpadShuttleGesturePolicy.stepBandWidth
        var detents = 0
        var previous = TrackpadShuttleGesturePolicy.signedStep(forDisplacement: 0)
        var displacement: CGFloat = 0
        while displacement <= deadZone + band * CGFloat(TrackpadShuttleGesturePolicy.speedSteps.count) {
            let current = TrackpadShuttleGesturePolicy.signedStep(forDisplacement: displacement)
            if TrackpadShuttleGesturePolicy.crossesDetent(
                previousSignedStep: previous,
                currentSignedStep: current
            ) {
                detents += 1
                previous = current
            }
            displacement += 0.5
        }
        // Engagement plus every 0.5x band crossing.
        #expect(detents == TrackpadShuttleGesturePolicy.speedSteps.count)
    }

    @Test func reversingDirectionIsItsOwnDetent() {
        let engaged = TrackpadShuttleGesturePolicy.engagementDeadZone + 1
        let forward = TrackpadShuttleGesturePolicy.signedStep(forDisplacement: engaged)
        let backward = TrackpadShuttleGesturePolicy.signedStep(forDisplacement: -engaged)
        #expect(forward == 1)
        #expect(backward == -1)
        #expect(TrackpadShuttleGesturePolicy.crossesDetent(
            previousSignedStep: forward,
            currentSignedStep: backward
        ))
    }

    @Test func fractionalRatesAccumulateInsteadOfRoundingToZero() {
        // 0.25x at 30fps is 7.5 frames per second: a 120Hz tick advances 0.0625
        // frames, so without a carry it would never move at all.
        var accumulator: Double = 0
        var frames = 0
        for _ in 0..<120 {
            let advance = TrackpadShuttleGesturePolicy.frameAdvance(
                rate: 0.25,
                fps: 30,
                deltaTime: 1.0 / 120.0,
                accumulator: accumulator
            )
            accumulator = advance.accumulator
            frames += advance.frames
        }
        #expect(frames == 7)
    }

    @Test func aStarvedTickCannotTeleportTheTimeline() {
        let advance = TrackpadShuttleGesturePolicy.frameAdvance(
            rate: 8,
            fps: 30,
            deltaTime: 60,
            accumulator: 0
        )
        #expect(advance.frames == TrackpadShuttleGesturePolicy.maximumFrameAdvancePerTick)
        // The dropped overflow is NOT banked; the next tick starts clean.
        #expect(advance.accumulator == 0)
    }

    @Test func unusableSamplesAdvanceNothing() {
        #expect(TrackpadShuttleGesturePolicy.frameAdvance(
            rate: .nan, fps: 30, deltaTime: 0.008, accumulator: 0
        ).frames == 0)
        #expect(TrackpadShuttleGesturePolicy.frameAdvance(
            rate: 1, fps: 0, deltaTime: 0.008, accumulator: 0
        ).frames == 0)
        #expect(TrackpadShuttleGesturePolicy.frameAdvance(
            rate: 1, fps: 30, deltaTime: -1, accumulator: 0
        ).frames == 0)
        #expect(TrackpadShuttleGesturePolicy.frameAdvance(
            rate: 1, fps: 30, deltaTime: 0.008, accumulator: .nan
        ).accumulator == 0)
    }

    @Test func advanceClampsInsideTheTimeline() {
        #expect(TrackpadShuttleGesturePolicy.advancedFrame(
            currentFrame: 5, frameAdvance: -100, totalFrames: 100
        ) == 0)
        #expect(TrackpadShuttleGesturePolicy.advancedFrame(
            currentFrame: 95, frameAdvance: 100, totalFrames: 100
        ) == 99)
    }

    // MARK: - Invariant 6/7: release stops, snaps, and parks the tick

    @MainActor
    @Test func releaseStopsSnapsAndParksTheClock() {
        let controller = TrackpadShuttleController()
        var publishedFrames: [Int] = []
        var detents = 0
        controller.configure(
            onAdvance: { publishedFrames.append($0) },
            onDetent: { detents += 1 }
        )

        controller.begin(fromFrame: 100, fps: 30, totalFrames: 10_000)
        #expect(controller.isActive)
        #expect(controller.activationCount == 1)
        #expect(controller.deactivationCount == 0)

        controller.update(
            displacement: TrackpadShuttleGesturePolicy.maximumRateReachTravel + 1
        )
        #expect(controller.rate == 6)
        #expect(detents == 1)
        #expect(publishedFrames == [101])

        controller.tickForTesting(deltaTime: 1.0 / 60.0)
        #expect(publishedFrames.count == 2)
        let settledFrame = controller.frame

        let released = controller.end()
        #expect(released == settledFrame)
        #expect(!controller.isActive)
        // Invariant 6: no residual velocity of any kind.
        #expect(controller.rate == 0)
        #expect(controller.displacement == 0)
        // Invariant 7: wake and park are paired.
        #expect(controller.activationCount == controller.deactivationCount)

        // A tick that somehow arrives after release must publish nothing.
        controller.tickForTesting(deltaTime: 1.0 / 60.0)
        #expect(publishedFrames.count == 2)
        #expect(controller.frame == settledFrame)
    }

    @MainActor
    @Test func configuredMaximumRateCapsTheControllerSession() {
        let controller = TrackpadShuttleController(audio: nil)
        controller.configure(onAdvance: { _ in }, onDetent: {})
        controller.begin(
            fromFrame: 100,
            fps: 30,
            totalFrames: 10_000,
            maximumRate: 2
        )

        controller.update(
            displacement: TrackpadShuttleGesturePolicy.maximumRateReachTravel + 1
        )

        #expect(controller.rate == 2)
        #expect(controller.end() != nil)
    }

    @MainActor
    @Test func fastSearchEngagementPublishesBeforeTheInputCallbackReturns() {
        let controller = TrackpadShuttleController()
        var publishedFrames: [Int] = []
        controller.configure(
            onAdvance: { publishedFrames.append($0) },
            onDetent: {}
        )
        controller.begin(fromFrame: 20, fps: 30, totalFrames: 100)

        controller.update(
            displacement: TrackpadShuttleGesturePolicy.engagementDeadZone
        )

        #expect(publishedFrames == [21])
        #expect(controller.frame == 21)
        #expect(controller.end() == 21)
    }

    @MainActor
    @Test func repeatedBeginAndEndKeepWakeParkPaired() {
        let controller = TrackpadShuttleController()
        controller.configure(onAdvance: { _ in }, onDetent: {})

        for _ in 0..<5 {
            controller.begin(fromFrame: 0, fps: 30, totalFrames: 1_000)
            controller.begin(fromFrame: 0, fps: 30, totalFrames: 1_000)
            controller.update(displacement: 100)
            controller.end()
            controller.end()
            #expect(!controller.isActive)
            #expect(controller.activationCount == controller.deactivationCount)
        }
        #expect(controller.activationCount == 5)
    }

    @MainActor
    @Test func aShuttleThatNeverMovedStillParksCleanly() {
        let controller = TrackpadShuttleController()
        var published = 0
        controller.configure(onAdvance: { _ in published += 1 }, onDetent: {})
        controller.begin(fromFrame: 42, fps: 30, totalFrames: 1_000)
        // Held inside the dead zone: engaged, but rate 0.
        controller.update(displacement: 4)
        controller.tickForTesting(deltaTime: 1.0 / 60.0)
        #expect(published == 0)
        #expect(controller.end() == 42)
        #expect(controller.activationCount == controller.deactivationCount)
    }

    @MainActor
    @Test func endingAnInactiveShuttleIsNotAPark() {
        let controller = TrackpadShuttleController()
        controller.configure(onAdvance: { _ in }, onDetent: {})
        #expect(controller.end() == nil)
        #expect(controller.activationCount == 0)
        #expect(controller.deactivationCount == 0)
    }

    // MARK: - Invariant 8: detent count == frames moved (owner Q4)

    @Test func fixedMappingIsEightPointsPerFrameRegardlessOfZoom() {
        #expect(TrackpadFrameDetentPolicy.pointsPerFrame == 8)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 1_000, translationX: 8, totalFrames: 100_000
        ) == 1_001)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 1_000, translationX: -80, totalFrames: 100_000
        ) == 990)
        // Sub-frame travel does not move the frame at all.
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 1_000, translationX: 7.9, totalFrames: 100_000
        ) == 1_000)
        // Clamped into the timeline at both ends.
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 2, translationX: -1_000, totalFrames: 100
        ) == 0)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 98, translationX: 1_000, totalFrames: 100
        ) == 99)
    }

    @Test func fixedMappingFailsClosedOnUnusableInput() {
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 10, translationX: .nan, totalFrames: 100
        ) == nil)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 10, translationX: .infinity, totalFrames: 100
        ) == nil)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 10, translationX: 16, totalFrames: 0
        ) == nil)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 10, translationX: 16, totalFrames: 100, pointsPerFrame: 0
        ) == nil)
    }

    @Test func detentCountEqualsFrameDelta() {
        #expect(TrackpadFrameDetentPolicy.detentCount(fromFrame: 100, toFrame: 103) == 3)
        #expect(TrackpadFrameDetentPolicy.detentCount(fromFrame: 103, toFrame: 100) == 3)
        #expect(TrackpadFrameDetentPolicy.detentCount(fromFrame: 100, toFrame: 100) == 0)
    }

    @MainActor
    @Test func hapticTickCountMatchesFramesMovedInTheSteppingRegime() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadFrameDetentEmitter(haptics: haptics)
        emitter.begin(atFrame: 1_000)

        // Walk one frame at a time, exactly what an 8pt-per-frame drag does.
        var expectedFrames = 0
        for frame in 1_001...1_030 {
            emitter.note(frame: frame)
            expectedFrames += 1
        }
        #expect(haptics.lightFeedbackCount == expectedFrames)
        #expect(emitter.emittedTickCount == expectedFrames)

        // Reverse direction: still one tick per crossed frame.
        for frame in stride(from: 1_029, through: 1_020, by: -1) {
            emitter.note(frame: frame)
            expectedFrames += 1
        }
        #expect(haptics.lightFeedbackCount == expectedFrames)
    }

    @MainActor
    @Test func republishingTheSameFrameEmitsNoDetent() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadFrameDetentEmitter(haptics: haptics)
        emitter.begin(atFrame: 500)
        for _ in 0..<20 {
            emitter.note(frame: 500)
        }
        #expect(haptics.lightFeedbackCount == 0)
    }

    @MainActor
    @Test func disabledDetentHapticsStillAdvanceFrameStateWithoutFeedback() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadFrameDetentEmitter(haptics: haptics)
        emitter.setHapticsEnabled(false)
        emitter.begin(atFrame: 500)

        #expect(emitter.note(frame: 503) == 0)
        #expect(haptics.lightFeedbackCount == 0)
        #expect(emitter.emittedTickCount == 0)

        emitter.setHapticsEnabled(true)
        #expect(emitter.note(frame: 504) == 1)
        #expect(haptics.lightFeedbackCount == 1)
    }

    @Test func aFlickCollapsesToOneSlipTickInsteadOfASmear() {
        let burst = TrackpadFrameDetentPolicy.maximumDetentBurst
        #expect(TrackpadFrameDetentPolicy.hapticTickCount(detentCount: 0) == 0)
        #expect(TrackpadFrameDetentPolicy.hapticTickCount(detentCount: 1) == 1)
        #expect(TrackpadFrameDetentPolicy.hapticTickCount(detentCount: burst) == burst)
        #expect(TrackpadFrameDetentPolicy.hapticTickCount(detentCount: burst + 1) == 1)
        #expect(TrackpadFrameDetentPolicy.hapticTickCount(detentCount: 5_000) == 1)
    }

    @MainActor
    @Test func detentEmitterIgnoresTheFirstFrameAfterReset() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadFrameDetentEmitter(haptics: haptics)
        emitter.end()
        // No begin: the first note only seeds, it never fires.
        emitter.note(frame: 900)
        #expect(haptics.lightFeedbackCount == 0)
        emitter.note(frame: 901)
        #expect(haptics.lightFeedbackCount == 1)
    }

    @MainActor
    @Test func segmentBoundaryEmitterTicksForSubtitleAndClipCrossings() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadSegmentBoundaryHapticEmitter(haptics: haptics)
        emitter.begin(
            atFrame: 10,
            index: TouchWidgetSegmentBoundaryIndex(
                subtitleFrames: [20, 40],
                clipFrames: [30, 40]
            ),
            hapticsEnabled: true
        )

        #expect(emitter.note(frame: 19).isEmpty)
        #expect(emitter.note(frame: 21) == .subtitle)
        #expect(emitter.note(frame: 31) == .clip)
        #expect(emitter.note(frame: 41) == [.subtitle, .clip])
        #expect(haptics.mediumFeedbackCount == 3)
        #expect(emitter.emittedTickCount == 3)
    }

    @MainActor
    @Test func disabledSegmentBoundaryHapticsStillAdvanceTheCrossingCursor() {
        let haptics = MockHapticFeedbackProvider()
        let emitter = TrackpadSegmentBoundaryHapticEmitter(haptics: haptics)
        emitter.begin(
            atFrame: 10,
            index: TouchWidgetSegmentBoundaryIndex(
                subtitleFrames: [20],
                clipFrames: []
            ),
            hapticsEnabled: false
        )

        #expect(emitter.note(frame: 21) == .subtitle)
        #expect(emitter.note(frame: 22).isEmpty)
        #expect(haptics.mediumFeedbackCount == 0)
    }

    private static func sourceText(_ path: String) throws -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosDirectory.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
