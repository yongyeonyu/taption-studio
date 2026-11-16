import Foundation
import Testing
@testable import Taption

/// App-wide regression pins for the owner contract that a user-visible input
/// mutation is published before its owning main-actor callback returns.
struct EditorInputCallbackVisibilityContractTests {
    @Test @MainActor
    func pencilContactActionTargetAndResponderUseOneCorrelationID() {
        let segmentID = UUID()
        let contactID = PencilEditEntryDiagnostics.beginButtonContact(
            controlID: "button.video.editSubtitle",
            isEnabled: true,
            hasCallback: true
        )
        let actionID = PencilEditEntryDiagnostics.beginButtonAction(
            controlID: "button.video.editSubtitle",
            isEnabled: true,
            hasCallback: true
        )
        #expect(actionID == contactID)

        let consumedID = PencilEditEntryDiagnostics.consumeCorrelationID(
            source: "transport_pencil"
        )
        #expect(consumedID == contactID)

        PencilEditEntryDiagnostics.bindEditingTarget(
            correlationID: consumedID,
            segmentID: segmentID,
            surface: "subtitle_editor"
        )
        #expect(PencilEditEntryDiagnostics.correlationID(for: segmentID) == contactID)
        PencilEditEntryDiagnostics.clearBoundEditingTarget(correlationID: consumedID)
        #expect(PencilEditEntryDiagnostics.correlationID(for: segmentID) == nil)
    }

    @Test func subtitlePopupActionExecutesBeforeCosmeticResetTask() throws {
        let source = try sourceFile("Taption/UI/Release/TouchWidgetPopupViews.swift")
        let body = try sourceSlice(
            source,
            from: "struct SubtitleActionGridButton: View",
            to: "private struct SubtitleSelectionRangeStepButton"
        )

        try expect("action()", before: "Task { @MainActor in", in: body)
        #expect(!body.contains("45_000_000"))
    }

    @Test func editModeSubtitleOverlayConsumesLiveCueBoundaryWithoutDeferral() throws {
        let overlaySource = try sourceFile(
            "Taption/UI/Release/EditMode/EditModeSubtitleOverlayView.swift"
        )
        let receiver = try sourceSlice(
            overlaySource,
            from: ".onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher)",
            to: ".onChange(of: sourceName)"
        )

        #expect(receiver.contains("transaction.sourceName == sourceName"))
        #expect(receiver.contains("transaction.presentationSource.isTimelineScrub"))
        #expect(receiver.contains("acceptsVisualTransaction("))
        #expect(receiver.contains("liveActiveSubtitleID = transaction.activeSubtitleID"))
        #expect(receiver.contains("liveActiveSubtitleSource = transaction.presentationSource"))
        #expect(!receiver.contains("DispatchQueue.main.async"))
        #expect(!receiver.contains("Task {"))

        let landscapeSource = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        #expect(landscapeSource.contains("sourceName: timelineContext.videoState.sourceName"))
        #expect(landscapeSource.contains("isPlaying: timelineContext.isPlaying"))
    }

    @Test func lowZoomEditEntryPreservesZoomAndDoesNotScheduleASecondToggle() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )

        #expect(!body.contains("timelineZoomState.setVisibleDuration("))
        #expect(!body.contains("editable_zoom_prepared"))
        #expect(!body.contains("zoomBeforeEntry"))
        #expect(!body.contains("DispatchQueue.main.asyncAfter"))
        #expect(!body.contains("handleEditModeTogglePressed(source: source)"))
    }

    @Test func modeTransitionPreparesUnmodifiedNormalTimelineWidthBeforeBranchMount() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let body = try sourceSlice(
            source,
            from: "let normalTransitionViewportWidth",
            to: "ZStack(alignment: .topLeading)"
        )

        try expect(
            "padLandscapeLayout?",
            before: "waveformWidgetFrame?.width",
            in: body
        )
        try expect(
            "prepareModeTransitionPresentationIfNeeded(",
            before: "ZStack(alignment: .topLeading)",
            in: source
        )
    }

    @Test func retainedSegmentHostSeedsIncomingGeometryBeforeConsumerAttachment() throws {
        let source = try sourceFile(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func makeUIView(context: Context) -> TimelineSegmentSurfaceHostUIView",
            to: "func updateUIView(_ view: TimelineSegmentSurfaceHostUIView"
        )

        try expect(
            "renderClock.updateViewportGeometry(",
            before: "renderClock.setSegmentSurfaceConsumer(",
            in: body
        )
    }

    @Test func pencilEntryUsesTheCanonicalEditingScene() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )

        // A detached or stale text-input registration is not an editing
        // session. Letting it override `editorInputScene` consumes the first
        // pencil tap as a no-op exit and makes edit mode appear unreachable.
        #expect(body.contains("SubtitleEditModeDecisionEngineAdapter.resolve("))
        #expect(body.contains("inputScene: resolvedInputScene"))
        #expect(!body.contains("isEditingOrRetainingKeyboard(editorUIMode: nil)"))
        #expect(!body.contains("hasLiveEditingContext"))
    }

    @Test func pencilEntryResolvesOneSurfaceBeforePlanningAndPublishing() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func performPackagedSubtitleEditEntry("
        )
        try expect(
            "reconcileHardwareKeyboardPresumptionIfExpired(source: source)",
            before: "EditorEditingEntryPresentationPolicy.entrySurface(",
            in: body
        )
        try expect(
            "EditorEditingEntryPresentationPolicy.entrySurface(",
            before: "SubtitleEditModeDecisionEngineAdapter.resolve(",
            in: body
        )
        #expect(body.contains("inputScene: resolvedInputScene"))
        #expect(body.contains("requestedSurface: resolvedEntrySurface"))
        #expect(body.components(separatedBy: "entrySurface: resolvedEntrySurface").count == 4)
        #expect(!body.contains("entrySurface: entrySurface"))
        #expect(body.contains("\"resolved_editing_surface\""))
    }

    @Test func pencilButtonAdmissionAndEditOutcomeShareOneCorrelationID() throws {
        let transportSource = try sourceFile(
            "Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift"
        )
        // The slice ends at the *next* transport button, not at `title: "I"`.
        // The tab-timing control used to sit after the pencil, so "I" was a
        // valid end token; commit 732d7ed0d moved it before the pencil, and the
        // old anchor no longer follows the start. Anchoring on the next button
        // instead keeps the slice correct whichever way the two are ordered.
        let pencilButton = try sourceSlice(
            transportSource,
            from: "accessibilityID: \"button.video.editSubtitle\"",
            to: "VideoTransportButton("
        )
        try expect(
            "PencilEditEntryDiagnostics.beginButtonContact(",
            before: "action: {",
            in: pencilButton
        )
        try expect(
            "PencilEditEntryDiagnostics.beginButtonAction(",
            before: "onToggleEditMode?()",
            in: pencilButton
        )

        let transportButton = try sourceSlice(
            transportSource,
            from: "struct VideoTransportButton: View",
            to: "private func handleLongPress()"
        )
        #expect(transportButton.contains("var onContactBegan: (() -> Void)? = nil"))
        #expect(transportButton.contains("pressLifecycleIsActive"))
        #expect(
            transportButton.components(
                separatedBy: "DragGesture(minimumDistance: 0)"
            ).count == 2
        )
        try expect(
            "onContactBegan?()",
            before: "guard firesActionOnTouchDown, isEnabled else { return }",
            in: transportButton
        )
        #expect(transportButton.contains(
            ".disabled(!isEnabled && longPressToggle == nil)"
        ))

        let diagnostics = try sourceSlice(
            transportSource,
            from: "enum PencilEditEntryDiagnostics",
            to: "struct FooterVideoTransportControlsView"
        )
        #expect(diagnostics.contains(#"phase: "button_contact_began""#))
        #expect(diagnostics.contains(#""control_enabled_at_contact""#))
        #expect(diagnostics.contains("pendingButtonAdmission ?? PendingButtonAdmission("))
        #expect(diagnostics.contains(#""contact_preceded_action""#))
        try expect(
            "onToggleEditMode?()",
            before: "PencilEditEntryDiagnostics.finishButtonDispatch(",
            in: pencilButton
        )

        let editSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let editEntry = try sourceSlice(
            editSource,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )
        #expect(editEntry.contains(
            "PencilEditEntryDiagnostics.consumeCorrelationID(source: source)"
        ))
        #expect(editEntry.contains(#""edit_entry_correlation_id""#))
        #expect(editEntry.contains(#"phase: "scene_resolved""#))
        #expect(editEntry.contains(#"phase: "entry_result""#))
    }

    @Test func pencilCorrelationReachesMountedEditRowAndUIKitResponderOutcome() throws {
        let editSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let targetEntry = try sourceSlice(
            editSource,
            from: "private func beginPencilEditingTarget(",
            to: "private func logPencilEditEntry("
        )
        try expect(
            "PencilEditEntryDiagnostics.bindEditingTarget(",
            before: "switch entrySurface {",
            in: targetEntry
        )
        #expect(targetEntry.contains("entrySurface: EditorEditingSurface"))
        #expect(targetEntry.contains("surface: targetSurface"))
        #expect(targetEntry.contains("publishedSession?.surface == entrySurface"))
        #expect(!targetEntry.contains("EditModeTextEditingSurfaceRoutePolicy"))
        #expect(targetEntry.contains("clearBoundEditingTarget("))
        try expect(
            "let logicalSessionPublished = targetMatches && surfaceMatches",
            before: "prewarmSoftwareKeyboardForEditingEntry(to: segmentID)",
            in: targetEntry
        )
        #expect(targetEntry.contains("if logicalSessionPublished {"))

        for path in [
            "Taption/UI/Release/SubtitleEditorRowComponents.swift",
            "Taption/UI/Release/SegmentTimelineBlockView.swift",
            "Taption/UI/Release/EditMode/EditModeSubtitleOverlayView.swift"
        ] {
            let rowSource = try sourceFile(path)
            #expect(rowSource.contains("editEntryCorrelationID: PencilEditEntryDiagnostics"))
            #expect(rowSource.contains(".correlationID(for: segment.id)"))
            #expect(rowSource.contains("PencilEditEntryDiagnostics.recordEditingRowMounted("))
        }

        let responderSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        let focusLogger = try sourceSlice(
            responderSource,
            from: "func logTextFocusEvent(",
            to: "func textViewDidBeginEditing("
        )
        #expect(focusLogger.contains(#""edit_entry_correlation_id""#))
        #expect(focusLogger.contains("parent.editEntryCorrelationID?.uuidString"))
        #expect(responderSource.contains(#"phase: "become_first_responder_attempt_completed""#))
        #expect(responderSource.contains(#"phase: "focus_acquired""#))
        #expect(responderSource.contains(#"phase: "did_begin_editing""#))
    }

    @Test func pencilGapEntryPublishesLogicalSessionWithoutMainQueueDeferral() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )
        let gapCreation = try sourceSlice(
            body,
            from: "private func performPackagedSubtitleEditCreation(",
            to: "private func restorePackagedSubtitleEditPlaybackIfNeeded("
        )

        #expect(!body.contains("DispatchQueue.main.async"))
        try expect(
            "onAddSubtitleFromSilenceSegmentReturningID(",
            before: "beginPencilEditingTarget(",
            in: gapCreation
        )
        #expect(body.contains("let publishedSession = editorMode.activeEditingSession"))
        #expect(body.contains(#""logical_session_published""#))
        #expect(body.contains(#""responder_focus_deferred""#))
    }

    @Test func pencilEntryHasExplicitDiagnosticResultForEveryFormerSilentGate() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(",
            to: "private func transitionSubtitleEditingToNormal("
        )

        for result in [
            "no_target",
            "target_creation_failed"
        ] {
            #expect(body.contains(#""entry_result": .string("\#(result)")"#))
        }
        #expect(!body.contains(#""entry_result": .string("blocked_zoom")"#))
        #expect(body.contains(#"result = "entered_focus_pending""#))
        #expect(body.contains(#"result = "stale_scene""#))
        #expect(body.contains(#"result = "focus_failed""#))
    }

    @Test func boundaryJumpDefersResponderOnlyAfterLogicalPublication() throws {
        let source = try sourceFile(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )
        let publishBody = try sourceSlice(
            source,
            from: "private func publishBoundaryJumpEditingTarget(",
            to: "private struct LandscapeEditingVideoCornerHandleView"
        )
        let focusBody = try sourceSlice(
            source,
            from: "private func scheduleBoundaryJumpFocusAcquisition(",
            to: "/// Kept for the shared footer signature"
        )

        #expect(publishBody.contains("editorModeTransitionStore.updateEditingSession("))
        #expect(publishBody.contains("timelineNavigationFocusFrame ="))
        #expect(publishBody.contains("subtitleEditorScrollFollowSource = .boundaryJump"))
        #expect(!publishBody.contains("Task.sleep"))
        #expect(!publishBody.contains("DispatchQueue"))
        #expect(focusBody.contains("Task.sleep"))
        #expect(focusBody.contains("scheduleDeferredSubtitleEditTextFocus(to: targetID)"))
        #expect(!focusBody.contains("editorMode ="))
        #expect(!focusBody.contains("timelineNavigationFocusFrame ="))
        #expect(!focusBody.contains("onSelectSubtitleWithPlayhead"))
    }

    @Test func volumeRepresentablePublishesUIKitCallbacksSynchronously() throws {
        let source = try sourceFile("Taption/UI/Release/VolumeSliderTrackView.swift")
        let body = try sourceSlice(
            source,
            from: "struct VolumeSliderTrackRepresentable: UIViewRepresentable",
            to: "func updateUIView"
        )

        #expect(body.contains("volume = newVolume"))
        #expect(body.contains("onDragEnded(finalVolume)"))
        #expect(!body.contains("DispatchQueue.main.async"))
    }

    @Test func canvasAdjustmentPublishesTheRetainedPlayerBeforeInputReturns() throws {
        let panelSource = try sourceFile(
            "Taption/UI/Release/VideoPlayerPanelView.swift"
        )
        let publisher = try sourceSlice(
            panelSource,
            from: "private func publishCanvasAdjustmentPreview(",
            to: "private static func videoPlayerRenderSettings("
        )
        #expect(!publisher.contains("liveCanvasAdjustmentPreview"))
        try expect(
            "applyRetainedCanvasStillPreview(",
            before: "canvasAdjustmentFallbackPreview = appliedToPlayer ? nil : settings",
            in: publisher
        )
        #expect(publisher.contains("if !appliedToStill"))
        #expect(publisher.contains("applyRetainedCanvasPreview("))
        #expect(!publisher.contains("DispatchQueue"))
        #expect(!publisher.contains("Task"))

        let playerSource = try sourceFile(
            "Taption/UI/Release/LightweightVideoPlayerView.swift"
        )
        let retainedApply = try sourceSlice(
            playerSource,
            from: "func applyRetainedCanvasPreview(",
            to: "/// Captures the player's currently presented project time once"
        )
        #expect(retainedApply.contains("retainedView.apply("))
        #expect(!retainedApply.contains("presentation()"))
        #expect(!retainedApply.contains("DispatchQueue"))
        #expect(!retainedApply.contains("Task"))

        let stillApply = try sourceSlice(
            playerSource,
            from: "func applyRetainedCanvasStillPreview(",
            to: "/// Moves the real player"
        )
        #expect(stillApply.contains("retainedView.applyCanvasStillPreview("))
        #expect(!stillApply.contains("AVAssetImageGenerator"))
        #expect(!stillApply.contains("DispatchQueue"))
        #expect(!stillApply.contains("Task"))

        let emitPreview = try sourceSlice(
            panelSource,
            from: "private func emitPreview(",
            to: "private func axis(for translation: CGSize)"
        )
        try expect(
            "liveSettings = next",
            before: "onPreview(next)",
            in: emitPreview
        )

        let stillCapture = try sourceSlice(
            playerSource,
            from: "func beginRetainedCanvasStillFrame(",
            to: "/// Applies only the retained still layer"
        )
        #expect(stillCapture.contains("FrameClockSync.frame(for: requestedTime, fps: fps)"))
        #expect(stillCapture.contains("guard playerFrame == frameIndex"))
        #expect(stillCapture.contains("String(sessionIdentity.hashValue)"))
        #expect(stillCapture.contains("ObjectIdentifier(item)"))
        #expect(stillCapture.contains("ObjectIdentifier($0)"))
        #expect(stillCapture.contains("retainedView.playerLayer.player === player"))
        #expect(stillCapture.contains("player.currentItem === item"))
        #expect(stillCapture.contains("item.videoComposition === expectedVideoComposition"))

        let settingsChange = try sourceSlice(
            panelSource,
            from: ".onChange(of: videoCanvasDisplaySettings)",
            to: ".onReceive(\n            NotificationCenter.default.publisher(\n                for: UIApplication.didReceiveMemoryWarningNotification"
        )
        #expect(settingsChange.contains("if !isCanvasAdjustModeActive"))
        #expect(settingsChange.contains("discardCanvasAdjustmentStillFrame()"))

        let finish = try sourceSlice(
            panelSource,
            from: "private func finishCanvasAdjustment(",
            to: "private func cancelCanvasAdjustment("
        )
        try expect(
            "finishRetainedCanvasStillFrame(",
            before: "onCommitCanvasAdjustment",
            in: finish
        )
    }

    @Test func subtitleSplitOutsideContactCancelsBeforeUIKitInputReturns() throws {
        let popupSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        let relay = try sourceSlice(
            popupSource,
            from: "final class EditorOutsideDismissInputRelay",
            to: "private struct EditorOutsideDismissHitSurface"
        )
        let touchBegan = try sourceSlice(
            popupSource,
            from: "override func touchesBegan",
            to: "override func touchesEnded"
        )

        #expect(relay.contains("onDismiss?()"))
        #expect(relay.contains("SubtitleOutsideDismissTouchState"))
        #expect(!relay.contains("DispatchQueue"))
        #expect(touchBegan.contains("inputRelay.touchBegan()"))
        let relayPublish = try #require(touchBegan.range(of: "inputRelay.touchBegan()"))
        let superclassBookkeeping = try #require(
            touchBegan.range(of: "super.touchesBegan(touches, with: event)")
        )
        #expect(relayPublish.lowerBound < superclassBookkeeping.lowerBound)
        #expect(!popupSource.contains("UITapGestureRecognizer"))
        #expect(!touchBegan.contains("DispatchQueue"))
    }

    @Test func subtitleSegmentPanKeepsRetainedSurfacesLiveThroughTerminalPublish() throws {
        let source = try sourceFile(
            "Taption/UX/Release/SubtitleEditModeCoordinator.swift"
        )
        let begin = try sourceSlice(
            source,
            from: "func beginSubtitleEditModeSegmentPan(",
            to: "func updateSubtitleEditModeSegmentPan("
        )
        let update = try sourceSlice(
            source,
            from: "func updateSubtitleEditModeSegmentPan(",
            to: "\n    }\n}"
        )

        try expect(
            "PerformanceInteractionIntervalRecorder.shared.begin(",
            before: "callbacks.onUserNavigationStarted()",
            in: begin
        )
        #expect(begin.contains(
            "source: SubtitleEditModeSegmentPan.interactionSource"
        ))
        try expect(
            "callbacks.onFocusViewportCenterFrame(targetFrame, finished)",
            before: "PerformanceInteractionIntervalRecorder.shared.end(",
            in: update
        )
        #expect(update.contains(
            "source: SubtitleEditModeSegmentPan.interactionSource"
        ))
    }

    @Test func clipReorderTapUsesOneSynchronousFocusPlan() throws {
        let contentViewSource = try sourceFile("Taption/ContentView.swift")
        let callback = try sourceSlice(
            contentViewSource,
            from: "onSelectNLEClipReorderThumbnail: { clipID in",
            to: "onMoveNLEClipReorderThumbnail: { clipID, targetIndex in"
        )
        try expect(
            "clipReorderModeCoordinator.select(clipID: clipID)",
            before: "model.focusNLEClipReorderClip(clipID)",
            in: callback
        )
        #expect(!callback.contains("model.seek("))

        let modelSource = try sourceFile(
            "Taption/UI/Release/ContentViewModel+NLEClipReorderMode.swift"
        )
        let focus = try sourceSlice(
            modelSource,
            from: "func focusNLEClipReorderClip(",
            to: "func nleClipReorderResolvedSourceURLByClipID()"
        )
        try expect("pausePlaybackForTimelineInteraction()", before: "seek(", in: focus)
        try expect("seek(", before: "selectedSubtitleID = plan.subtitleID", in: focus)
        #expect(focus.contains("subtitle_resolved"))
        #expect(!focus.contains("DispatchQueue.main.async"))
        #expect(!focus.contains("Task {"))
    }

    private func sourceFile(_ relativePath: String) throws -> String {
        try EditorSourceContractReader.read(relativePath)
    }

    private func sourceSlice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(source[start...].range(of: endToken)?.lowerBound)
        return String(source[start..<end])
    }

    private func expect(
        _ earlier: String,
        before later: String,
        in source: String
    ) throws {
        let earlierRange = try #require(source.range(of: earlier))
        let laterRange = try #require(source.range(of: later))
        #expect(earlierRange.lowerBound < laterRange.lowerBound)
    }
}
