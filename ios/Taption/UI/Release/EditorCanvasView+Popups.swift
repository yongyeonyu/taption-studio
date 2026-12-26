import TaptionBottomMenuKit
import SwiftUI
import TaptionCoreEngine
import UIKit

extension EditorCanvasView {
    func requestForcedPopupFixturesIfNeeded() {
        requestForcedTimelineInlineEditIfNeeded()
        requestForcedSubtitleEditorInlineEditIfNeeded()
        requestForcedSubtitleSplitPopupIfNeeded()
        requestForcedSilencePlayheadAddPopupIfNeeded()
        requestForcedSubtitleMergePopupIfNeeded()
        requestForcedNLEClipMergePopupIfNeeded()
        requestForcedSegmentLongPressMergePopupIfNeeded()
        requestForcedSegmentSelectionPopupIfNeeded()
        requestForcedSubtitleStylePopupIfNeeded()
        requestForcedEditorSettingsPopupIfNeeded()
        requestForcedVideoAnalysisPopupIfNeeded()
        requestForcedVoiceInputPanelIfNeeded()
        requestForcedVoiceInputSpeechPanelIfNeeded()
        requestForcedVoiceInputLiveVADPanelIfNeeded()
        requestForcedVideoFrameJumpPopupIfNeeded()
        requestForcedVideoInfoPopupIfNeeded()
    }

    func requestForcedVideoDependentPopupsIfNeeded() {
        requestForcedSilencePlayheadAddPopupIfNeeded()
        requestForcedVoiceInputPanelIfNeeded()
        requestForcedVoiceInputSpeechPanelIfNeeded()
        requestForcedVoiceInputLiveVADPanelIfNeeded()
        requestForcedVideoFrameJumpPopupIfNeeded()
        requestForcedVideoInfoPopupIfNeeded()
        requestForcedVideoAnalysisPopupIfNeeded()
    }

    @ViewBuilder
    func outsideEditorPanelDismissOverlay(subtitleSegmentsWidgetFrame: CGRect?) -> some View {
        if let subtitleSegmentsWidgetFrame {
            ZStack {
                if pendingSilencePlayheadAddDraft != nil {
                    outsideRectDismissOverlay(
                        excludedRect: subtitleSegmentsWidgetFrame,
                        action: cancelSilencePlayheadAddPopup
                    )
                }
                if isVoiceInputBoundaryPanelVisible {
                    outsideRectDismissOverlay(
                        excludedRect: subtitleSegmentsWidgetFrame,
                        action: cancelVoiceInputPanels
                    )
                }
            }
        }
    }

    @ViewBuilder
    func subtitleSplitOutsideDismissOverlay() -> some View {
        if pendingSubtitleSplitDraft != nil,
           let popupFrame = subtitleSplitPopupInteractionFrame,
           let trackpadFrame = subtitleSplitTrackpadInteractionFrame {
            GeometryReader { proxy in
                let overlayFrame = proxy.frame(in: .global)
                let excludedRects = [
                    popupFrame.insetBy(dx: -4, dy: -4).offsetBy(
                        dx: -overlayFrame.minX,
                        dy: -overlayFrame.minY
                    ),
                    trackpadFrame.offsetBy(
                        dx: -overlayFrame.minX,
                        dy: -overlayFrame.minY
                    )
                ]
                let regions = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
                    canvasSize: proxy.size,
                    excludedRects: excludedRects
                )

                EditorOutsideDismissHitSurface(
                    regions: regions,
                    onDismiss: cancelSubtitleSplitPopup
                )
            }
            .accessibilityHidden(true)
        }
    }

    func outsideRectDismissOverlay(
        excludedRect: CGRect,
        action: @escaping () -> Void
    ) -> some View {
        GeometryReader { proxy in
            let regions = EditorOutsideRectDismissLayoutPolicy.dismissRegions(
                canvasSize: proxy.size,
                excludedRect: excludedRect
            )
            ZStack(alignment: .topLeading) {
                ForEach(Array(regions.enumerated()), id: \.offset) { _, region in
                    Color.black.opacity(0.001)
                        .frame(width: region.width, height: region.height)
                        .position(x: region.midX, y: region.midY)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: action)
                }
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    func phoneOutsideKeyboardEditDismissOverlay(
        containerSize: CGSize,
        baseMode: EditorWidgetLayoutMode
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        if KeyboardNavigationOverlayPolicy.shouldUsePhoneOutsideKeyboardEditDismissOverlay(
            baseMode: baseMode,
            keyboardHeight: layoutKeyboardHeight,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        ),
           let frame = KeyboardNavigationOverlayPolicy.phoneOutsideKeyboardEditDismissFrame(
               containerSize: containerSize,
               keyboardHeight: layoutKeyboardHeight
           ) {
            Color.black.opacity(0.001)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
                .contentShape(Rectangle())
                .onTapGesture {
                    commitSubtitleEditingDraftPreservingSession(
                        source: "phone_outside_keyboard_edit_touch"
                    )
                }
                .accessibilityHidden(true)
        }
    }

    // The paid-upfront app entitles every feature, so a premium upsell prompt is
    // never shown. This no-op keeps the (now unreachable) locked-feature branches
    // compiling without reintroducing any purchase surface.
    func presentPremiumFeaturePrompt(_ feature: PremiumFeature) {
        _ = feature
    }

    func requestSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        prepareNonTextPopupPresentation("subtitle_merge_proposal")
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(proposal.draggedSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(proposal.draggedSegmentID)
        }
        pendingVideoFrameJumpDraft = nil
        subtitleMergeKeyboardSelection = proposal.presentation == .overwriteSweep
            ? .overwrite
            : .mergeSingle
        pendingSubtitleMergeProposal = proposal
        pendingSubtitleSelectionAction = nil
        pendingPlayheadSliceAction = nil
        pendingNLEClipMergeProposal = nil
        activeSubtitleSelectionMove = nil
        AutomationLogger.shared.log(
            "subtitle_merge_proposal_popup_presented",
            fields: AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        )
    }

    func requestSubtitleOverwriteProposalFromKeyboard(targetPrevious: Bool) {
        guard pendingSubtitleSplitDraft == nil,
              pendingSubtitleMergeProposal == nil,
              pendingSubtitleSelectionAction == nil,
              pendingNLEClipMergeProposal == nil,
              let segmentID = SubtitleSegmentMergeProposal.keyboardSourceSegmentID(
                from: timelineSubtitles,
                editingSegmentID: editorMode.activeEditingSession?.targetSegmentID,
                selectedSegmentID: selectedSubtitleID,
                activeSegmentID: activeSubtitleID,
                currentFrame: videoState.currentFrame,
                fps: videoState.normalizedFPS
              ),
              let proposal = SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
                from: timelineSubtitles,
                segmentID: segmentID,
                target: targetPrevious ? .previous : .next,
                fps: videoState.normalizedFPS,
                totalFrames: videoState.totalFrames
              ) else {
            return
        }
        requestSubtitleMergeProposal(proposal)
    }

    func navigateSubtitleMergePopupFromKeyboard(horizontal: Int, vertical: Int) {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        subtitleMergeKeyboardSelection = subtitleMergeKeyboardSelection.moved(
            horizontal: horizontal,
            vertical: vertical,
            menuState: .resolve(from: proposal)
        )
    }

    func confirmSubtitleMergePopupFromKeyboard() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        let menuState = SubtitleMergeProposalActionMenuState.resolve(from: proposal)
        guard menuState.isEnabled(subtitleMergeKeyboardSelection) else { return }
        switch subtitleMergeKeyboardSelection {
        case .mergeSingle:
            confirmSubtitleMergeProposal(mergeStyle: .singleLine)
        case .overwrite:
            confirmSubtitleOverwriteProposal()
        case .mergeMulti:
            confirmSubtitleMergeProposal(mergeStyle: .multiLine)
        case .delete:
            confirmDeleteSubtitleMergeProposal()
        }
    }

    func requestSubtitleSelectionAction(_ selection: SubtitleSegmentSelectionActionState) {
        HelpPracticeSignalLedger.shared.recordSelectionActionRequested()
        prepareNonTextPopupPresentation("subtitle_selection_action")
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(selection.anchorSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingVideoFrameJumpDraft = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selection.anchorSegmentID)
        }
        pendingSubtitleSelectionAction = selection
        pendingPlayheadSliceAction = nil
        pendingNLEClipMergeProposal = nil
        activeSubtitleSelectionMove = nil
        AutomationLogger.shared.log(
            "subtitle_selection_action_popup_presented",
            fields: AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        )
    }

    func requestSelectedNLEClipAdjustment(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int
    ) -> Bool {
        // Boundary arrows are direct trim controls. Clip merging remains on
        // the dedicated green-bean/long-press interaction so a normal outward
        // trim can never be intercepted by the merge proposal popup.
        pendingNLEClipMergeProposal = nil
        return onAdjustSelectedNLEClip(edge, direction, frameDelta)
    }

    func requestSelectedNLEClipMergeProposal(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        requestedFrameDelta: Int?
    ) -> Bool {
        guard let proposal = onSelectedNLEClipMergeProposal(edge, requestedFrameDelta) else {
            pendingNLEClipMergeProposal = nil
            return false
        }
        requestNLEClipMergeProposal(proposal)
        return true
    }

    func requestNLEClipMergeProposal(
        _ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal
    ) {
        prepareNonTextPopupPresentation("nle_clip_merge_proposal")
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectNLEClip(proposal.clipID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingPlayheadSliceAction = nil
        activeSubtitleSelectionMove = nil
        pendingVideoFrameJumpDraft = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        pendingNLEClipMergeProposal = proposal
        AutomationLogger.shared.log(
            "nle_clip_merge_proposal_popup_presented",
            fields: nleClipMergeProposalFields(proposal)
        )
    }

    func requestSilencePlayheadAdd(silence: SubtitleSegment, playheadFrame: Int) {
        guard silence.isGap else { return }
        guard !isPlayheadOnSegmentBoundary(playheadFrame, segment: silence) else {
            logEditorInteractionTrace(
                action: "silence_segment_split",
                phase: "ignored",
                source: "playhead_slice",
                fields: [
                    "target_segment_id": .string(silence.id.uuidString),
                    "playhead_frame": .int(playheadFrame),
                    "ignore_reason": .string("silence_boundary_exact_noop")
                ],
                flush: true
            )
            return
        }
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingPlayheadSliceAction = nil
        pendingNLEClipMergeProposal = nil
        activeSubtitleSelectionMove = nil
        pendingVideoFrameJumpDraft = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        onSplitSilenceSegmentAtFrame(silence, playheadFrame)
    }

    func requestForcedTimelineInlineEditIfNeeded() {
        let subtitles = timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
        guard KeyboardConfig.shared.forceTimelineInlineEdit,
              !didRequestForcedTimelineInlineEdit,
              editingTimelineSubtitleID == nil,
              let segmentID = subtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        didRequestForcedTimelineInlineEdit = true
        if !allowsSubtitleTimelineEditingAtCurrentZoom {
            let duration = videoState.duration > 0
                ? videoState.duration
                : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
            timelineZoomState.setVisibleDuration(
                seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                totalDuration: duration,
            probeSource: "editor_canvas_popups.zoom_gate"
            )
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginTimelineSubtitleTextEditing(
                segmentID,
                syncPlayback: false,
                recenterSelection: false,
                admission: .entry(.pencil)
            )
        }
    }

    func requestForcedSubtitleEditorInlineEditIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard KeyboardConfig.shared.forceSubtitleEditorInlineEdit,
              !didRequestForcedSubtitleEditorInlineEdit,
              editingTimelineSubtitleID == nil,
              let segmentID = editorSubtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        didRequestForcedSubtitleEditorInlineEdit = true
        if !allowsSubtitleTimelineEditingAtCurrentZoom {
            let duration = videoState.duration > 0
                ? videoState.duration
                : Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
            timelineZoomState.setVisibleDuration(
                seconds: editorInterfaceSettings.zoomWindowDurationSeconds,
                totalDuration: duration,
            probeSource: "editor_canvas_popups.zoom_gate"
            )
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginSubtitleEditorTextEditing(
                segmentID,
                syncPlayback: false,
                recenterSelection: false,
                admission: .entry(.pencil)
            )
        }
    }

    func requestForcedSubtitleSplitPopupIfNeeded() {
        guard KeyboardConfig.shared.forceSubtitleSplitPopup,
              !didRequestForcedSubtitleSplitPopup,
              pendingSubtitleSplitDraft == nil,
              let segment = timelineSubtitles.first(where: { !$0.isGap }) else {
            return
        }
        didRequestForcedSubtitleSplitPopup = true
        let fps = videoState.normalizedFPS
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
        let splitFrame = range.lowerBound + max(1, (range.upperBound - range.lowerBound) / 2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSplit(segmentID: segment.id, splitFrame: splitFrame)
        }
    }

    func requestForcedSilencePlayheadAddPopupIfNeeded() {
        guard KeyboardConfig.shared.forceSilencePlayheadAddPopup,
              !didRequestForcedSilencePlayheadAddPopup,
              pendingSilencePlayheadAddDraft == nil,
              videoState.totalFrames > 0 else {
            return
        }
        let fps = videoState.normalizedFPS
        guard let silence = timelineSubtitles.first(where: { segment in
            guard segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            return range.upperBound - range.lowerBound >= 2
        }) ?? forcedSilencePlayheadAddDraftFallback(fps: fps) else {
            return
        }
        didRequestForcedSilencePlayheadAddPopup = true
        let range = FrameClockSync.segmentFrameRange(for: silence, fps: fps)
        let playheadFrame = range.lowerBound + max(1, (range.upperBound - range.lowerBound) / 2)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onScrubTimelineNavigationToFrame(
                playheadFrame,
                true,
                !timelineZoomState.isFitToView,
                false,
                false,
                false
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                requestSilencePlayheadAdd(silence: silence, playheadFrame: playheadFrame)
            }
        }
    }

    func forcedSilencePlayheadAddDraftFallback(fps: Double) -> SubtitleSegment? {
        let totalFrames = max(videoState.totalFrames, 0)
        guard totalFrames >= 6 else {
            return nil
        }
        let syntheticStartFrame = max(1, min(totalFrames - 4, totalFrames / 3))
        let syntheticEndFrame = min(
            totalFrames - 1,
            syntheticStartFrame + max(3, Int(round(FrameClockSync.normalizeFPS(fps) * 0.4)))
        )
        guard syntheticEndFrame - syntheticStartFrame >= 2 else {
            return nil
        }
        let indexSeed = timelineSubtitles.first?.index ?? 0
        return SubtitleTimelineRows.silenceSegment(
            startFrame: syntheticStartFrame,
            endFrame: syntheticEndFrame,
            fps: fps,
            index: indexSeed
        )
    }

    func requestForcedSubtitleMergePopupIfNeeded() {
        guard KeyboardConfig.shared.forceSubtitleMergePopup,
              !didRequestForcedSubtitleMergePopup,
              pendingSubtitleMergeProposal == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2 else { return }
        didRequestForcedSubtitleMergePopup = true
        let fps = videoState.normalizedFPS
        let left = realSubtitles[0]
        let right = realSubtitles[1]
        let leftRange = FrameClockSync.segmentFrameRange(for: left, fps: fps)
        let rightRange = FrameClockSync.segmentFrameRange(for: right, fps: fps)
        let proposal = SubtitleSegmentMergeProposal(
            leftSegmentID: left.id,
            rightSegmentID: right.id,
            keepSegmentID: left.id,
            coveredSegmentIDs: [right.id],
            draggedSegmentID: left.id,
            target: .next,
            proposedStartFrame: leftRange.lowerBound,
            proposedEndFrame: rightRange.upperBound
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleMergeProposal(proposal)
        }
    }

    func requestForcedNLEClipMergePopupIfNeeded() {
        guard KeyboardConfig.shared.forceNLEClipMergePopup,
              !didRequestForcedNLEClipMergePopup,
              pendingNLEClipMergeProposal == nil else {
            return
        }
        didRequestForcedNLEClipMergePopup = true
        requestForcedNLEClipMergePopupAttempt(0)
    }

    func requestForcedNLEClipMergePopupAttempt(_ attempt: Int) {
        let delay: TimeInterval = attempt == 0 ? 0.35 : 0.15
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard pendingNLEClipMergeProposal == nil else { return }
            guard let proposal = onSelectedNLEClipMergeProposal(.trailing, nil) else {
                retryForcedNLEClipMergePopupIfPossible(attempt)
                return
            }
            requestNLEClipMergeProposal(proposal)
        }
    }

    func retryForcedNLEClipMergePopupIfPossible(_ attempt: Int) {
        guard attempt < 40 else {
            AutomationLogger.shared.log(
                "nle_clip_merge_proposal_forced_popup_unavailable",
                fields: [
                    "source": .string("debug_env"),
                    "attempt": .int(attempt),
                    "clip_count": .int(nleTimelineClips.count),
                    "selected_clip_id": .string(selectedNLEClipID ?? ""),
                    "status": .string("unavailable")
                ]
            )
            return
        }
        requestForcedNLEClipMergePopupAttempt(attempt + 1)
    }

    func requestForcedSegmentLongPressMergePopupIfNeeded() {
        guard SubtitleSegmentLongPressMergeGesturePolicy.isEnabled,
              KeyboardConfig.shared.forceSegmentLongPressMergePopup,
              !didRequestForcedSegmentLongPressMergePopup,
              pendingSubtitleSelectionAction == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2,
              let selection = SubtitleSegmentSelectionActionState.resolve(
                from: realSubtitles,
                anchorSegmentID: realSubtitles[0].id,
                translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
                targetFrame: FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: videoState.normalizedFPS).lowerBound,
                fps: videoState.normalizedFPS
              ) else {
            return
        }
        didRequestForcedSegmentLongPressMergePopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSelectionAction(selection)
        }
    }

    func requestForcedSegmentSelectionPopupIfNeeded() {
        guard KeyboardConfig.shared.forceSegmentSelectionPopup,
              !didRequestForcedSegmentSelectionPopup,
              pendingSubtitleSelectionAction == nil else {
            return
        }
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2,
              let selection = SubtitleSegmentSelectionActionState.resolve(
                from: realSubtitles,
                anchorSegmentID: realSubtitles[0].id,
                translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
                targetFrame: FrameClockSync.segmentFrameRange(for: realSubtitles[1], fps: videoState.normalizedFPS).lowerBound,
                fps: videoState.normalizedFPS
              ) else {
            return
        }
        didRequestForcedSegmentSelectionPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestSubtitleSelectionAction(selection)
        }
    }

    /// Phase 3 (A4 #9 올가미): range availability for the selection popup's
    /// ◀ / ▶ steppers. The row scan is guarded by the pending-selection check so
    /// it only runs while the (modal) popup is actually presented.
    var subtitleSelectionRangeStepAvailability: SubtitleSegmentSelectionActionState.RangeStepAvailability {
        guard let selection = pendingSubtitleSelectionAction else { return .none }
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: timelineSubtitles,
            fps: videoState.normalizedFPS
        )
        return selection.rangeStepAvailability(using: context)
    }

    /// Phase 3 (A4 #9 올가미): grows / shrinks the pending selection by one row.
    /// `step` is `-1` for the previous row and `+1` for the next; the anchor row
    /// stays fixed and only the moving edge travels, so repeated steps sweep the
    /// range out from the anchor and back again (shift+arrow semantics).
    func stepPendingSubtitleSelectionRange(_ step: Int) {
        guard let selection = pendingSubtitleSelectionAction else { return }
        let context = SubtitleSegmentSelectionActionState.ResolutionContext(
            from: timelineSubtitles,
            fps: videoState.normalizedFPS
        )
        guard let updated = selection.steppingTarget(using: context, step: step) else { return }
        // The anchor row never moves while stepping, so the editor selection
        // stays where `requestSubtitleSelectionAction` put it.
        pendingSubtitleSelectionAction = updated
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: updated)
        fields["step"] = .int(step)
        AutomationLogger.shared.log("subtitle_selection_action_range_stepped", fields: fields)
    }

    /// Phase 3 (A4 #9 올가미): enters the multi-segment selection interaction from
    /// the special button. Seeds a range selection anchored at the current
    /// selection (or the first real subtitle) extended to the next segment, then
    /// surfaces the existing selection-action popup (cover / merge / delete).
    /// The popup's ◀ / ▶ steppers grow or shrink that seed to N segments.
    /// Reuses `SubtitleSegmentSelectionActionState.resolve` +
    /// `requestSubtitleSelectionAction`, mirroring the long-press multi-select path.
    func beginLassoSelectionFromSpecialButton() {
        let realSubtitles = timelineSubtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 2 else { return }
        // Anchor at the current selection when it is a real subtitle, else the first.
        let anchorID = selectedSubtitleID.flatMap { id in
            realSubtitles.contains(where: { $0.id == id }) ? id : nil
        } ?? realSubtitles[0].id
        guard let anchorIndex = realSubtitles.firstIndex(where: { $0.id == anchorID }) else {
            return
        }
        // Seed a forward pair (anchor → next); step back one if the anchor is last.
        let baseIndex = min(anchorIndex, realSubtitles.count - 2)
        let anchorSegment = realSubtitles[baseIndex]
        let neighbor = realSubtitles[baseIndex + 1]
        let targetFrame = FrameClockSync.segmentFrameRange(
            for: neighbor,
            fps: videoState.normalizedFPS
        ).lowerBound
        guard let selection = SubtitleSegmentSelectionActionState.resolve(
            from: realSubtitles,
            anchorSegmentID: anchorSegment.id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            return
        }
        HelpPracticeSignalLedger.shared.nextSelectionActionSource = "keyboard_shortcut"
        requestSubtitleSelectionAction(selection)
    }

    /// Which presentation-scoped gate owns the touch widget's inputs right now.
    /// One resolver for every gate, so two of them can never claim the same
    /// input; the editor's own request paths keep these mutually exclusive.
    var touchWidgetTrackpadPresentation: TouchWidgetTrackpadPresentation {
        TouchWidgetTrackpadPresentationPolicy.presentation(
            isSubtitleSplitPresented: pendingSubtitleSplitDraft != nil,
            isVideoFrameJumpPresented: pendingVideoFrameJumpDraft != nil,
            isHomeRecentListVisible: isHomeRecentProjectListVisible
        )
    }

    func requestVideoFrameJump() {
        guard videoState.totalFrames > 0 else { return }
        prepareNonTextPopupPresentation("video_frame_jump")
        onPausePlaybackForTimelineInteraction()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingNLEClipMergeProposal = nil
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        pendingVideoFrameJumpDraft = VideoFrameJumpDraftState(
            currentFrame: videoState.currentFrame,
            totalFrames: videoState.totalFrames,
            fps: videoState.normalizedFPS
        )
    }

    func requestVideoInfo() {
        guard isVideoLoaded else { return }
        prepareNonTextPopupPresentation("video_info")
        onOpenVideoInfo()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingNLEClipMergeProposal = nil
        pendingVideoFrameJumpDraft = nil
        let popupMode = VideoInfoPopupFocusPolicy.modeAfterOpeningVideoInfo(
            currentMode: editorMode
        )
        if popupMode.isEditing {
            editorModeTransitionStore.updateEditingSession(popupMode)
        } else {
            editorModeTransitionStore.updateNormalSelection(
                popupMode.selectedSubtitleID
            )
        }
        isVideoInfoPopupPresented = true
    }

    func requestForcedVideoFrameJumpPopupIfNeeded() {
        guard KeyboardConfig.shared.forceVideoFrameJumpPopup,
              !didRequestForcedVideoFrameJumpPopup,
              pendingVideoFrameJumpDraft == nil,
              videoState.totalFrames > 0 else {
            return
        }
        didRequestForcedVideoFrameJumpPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestVideoFrameJump()
        }
    }

    func requestForcedVideoInfoPopupIfNeeded() {
        guard KeyboardConfig.shared.forceVideoInfoPopup,
              !didRequestForcedVideoInfoPopup,
              isVideoLoaded,
              !isVideoInfoPopupPresented else {
            return
        }
        didRequestForcedVideoInfoPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            requestVideoInfo()
        }
    }

    func requestForcedEditorSettingsPopupIfNeeded() {
        guard !isDocumentEditingBlocked,
              KeyboardConfig.shared.forceEditorSettingsPopup,
              !didRequestForcedEditorSettingsPopup,
              !isEditorSettingsPopupPresented else {
            return
        }
        didRequestForcedEditorSettingsPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            guard !isDocumentEditingBlocked else { return }
            prepareNonTextPopupPresentation("editor_settings")
            isSubtitleStylePopupPresented = false
            isWhisperRecognitionPopupPresented = false
            editorSettingsInitialCategory = KeyboardConfig.shared.forcedEditorSettingsCategoryRawValue
                .flatMap(EditorSettingsPopupView.SettingsCategory.init(rawValue:))
                ?? .control
            onRefreshTemporaryWorkspaceUsage()
            isEditorSettingsPopupPresented = true
        }
    }

    /// Capture lane for the analysis tabs: opens the merged 자동 자막 menu on
    /// its VAD tab, where the video-analysis settings now live.
    func requestForcedVideoAnalysisPopupIfNeeded() {
        guard KeyboardConfig.shared.forceVideoAnalysisPopup,
              !didRequestForcedVideoAnalysisPopup,
              isVideoLoaded,
              !isWhisperRecognitionPopupPresented else {
            return
        }
        didRequestForcedVideoAnalysisPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            prepareNonTextPopupPresentation("video_analysis")
            isSubtitleStylePopupPresented = false
            isEditorSettingsPopupPresented = false
            cancelVoiceInputPanels()
            // Same menu-open contract as the bottom-menu entry: the selection
            // is resolved against the installed models before the popup renders.
            onPrewarmWhisperRecognitionModel()
            autoCaptionMenuInitialTab = .vad
            isWhisperRecognitionPopupPresented = true
        }
    }

    /// Single dismissal for the merged menu, so every tab's start closes the
    /// same popup.
    func dismissAutoCaptionMenu() {
        isWhisperRecognitionPopupPresented = false
    }

    func requestForcedSubtitleStylePopupIfNeeded() {
        guard !isDocumentEditingBlocked,
              KeyboardConfig.shared.forceSubtitleStylePopup,
              !didRequestForcedSubtitleStylePopup else {
            return
        }
        didRequestForcedSubtitleStylePopup = true
        prepareNonTextPopupPresentation("subtitle_style")
        isEditorSettingsPopupPresented = false
        isWhisperRecognitionPopupPresented = false
        #if DEBUG
        if SubtitleStyleFooterExportPopupView.forcesPresentation() {
            isSubtitleStylePopupPresented = false
            isSubtitleStyleExportPopupPresented = true
            return
        }
        #endif
        isSubtitleStylePopupPresented = true
    }

    func prepareNonTextPopupPresentation(_ popupName: String) {
        let _ = logKeyboardLifecycleFunction()
        onWillPresentPopup()
        releaseStaleTextEditingStateForNonTextInteractionIfNeeded(
            reason: "non_text_popup_presentation:\(popupName)",
            source: "popup"
        )
    }

    func cancelSubtitleSplitPopup() {
        pendingSubtitleSplitDraft = nil
    }

    func cancelSubtitleTimeEditPopup() {
        onCancelSubtitleTimingPreview()
        pendingSubtitleTimeEditDraft = nil
    }

    func updateSubtitleSplitCursor(_ cursor: Int) {
        updateSubtitleSplitCursor(cursor, source: "subtitle_split_popup")
    }

    /// Owner (build 34): a touch-widget drag moves the 자막 분할 handle. It runs
    /// through the dialog's own cursor path, so a pad drag and a diamond drag are
    /// the same mutation with the same clamping — only the diagnostics source
    /// differs, and neither commits anything.
    func updateSubtitleSplitCursorFromTrackpad(_ cursor: Int) {
        updateSubtitleSplitCursor(cursor, source: "timeline_trackpad")
    }

    private func updateSubtitleSplitCursor(_ cursor: Int, source: String) {
        guard let draft = pendingSubtitleSplitDraft else { return }
        let cursorUpdatedDraft = draft.updatingTextCursor(cursor)
        guard cursorUpdatedDraft.textCursor != draft.textCursor else { return }
        pendingSubtitleSplitDraft = cursorUpdatedDraft
        logEditorInteractionTrace(
            action: "subtitle_split_text_cursor",
            phase: "updated_anchor_preserved",
            source: source,
            fields: [
                "segment_id": .string(draft.segmentID.uuidString),
                "text_cursor": .int(cursorUpdatedDraft.textCursor),
                "split_frame": .int(draft.splitFrame)
            ]
        )
    }

    @discardableResult
    func scrubSubtitleSplitDraftPlayhead(
        toFrame frame: Int,
        finished: Bool,
        source: String = "timeline_trackpad"
    ) -> Int? {
        guard let draft = pendingSubtitleSplitDraft,
              let segment = timelineSubtitles.first(where: {
                  $0.id == draft.segmentID && !$0.isGap
              }) else {
            return nil
        }
        let segmentRange = FrameClockSync.segmentFrameRange(
            for: segment,
            fps: videoState.normalizedFPS
        )
        let updatedDraft = draft.updatingSplitFrame(
            frame,
            segmentFrameRange: segmentRange
        )
        pendingSubtitleSplitDraft = updatedDraft
        // The popup owns both the pending document edit and its isolated
        // preview playhead. The canonical timeline/playhead stays untouched;
        // confirmation remains the only document commit.
        logEditorInteractionTrace(
            action: "subtitle_split_playhead_drag",
            phase: finished ? "ended" : "changed",
            source: source,
            fields: [
                "segment_id": .string(draft.segmentID.uuidString),
                "requested_frame": .int(frame),
                "split_frame": .int(updatedDraft.splitFrame),
                "global_playhead_frame": .int(videoState.currentFrame),
                "split_preview_frame": .int(updatedDraft.splitFrame),
                "routes_canonical_timeline": .bool(false)
            ],
            flush: finished
        )
        return updatedDraft.splitFrame
    }

    func adjustSubtitleSplitPlayheadByKeyboard(_ delta: Int) {
        guard let draft = pendingSubtitleSplitDraft else { return }
        let nextCursor = SubtitleTextSlice.characterSplitIndex(
            in: draft.originalText,
            near: draft.textCursor + delta
        )
        updateSubtitleSplitCursor(
            nextCursor,
            source: "hardware_keyboard_character"
        )
    }

    func confirmPendingSubtitleSplitFromKeyboard() {
        guard let draft = pendingSubtitleSplitDraft else { return }
        let parts = draft.textParts
        confirmSubtitleSplit(leftText: parts.left, rightText: parts.right)
    }

    func confirmSubtitleSplit(leftText: String, rightText: String) {
        guard let draft = pendingSubtitleSplitDraft else { return }
        onSplitSubtitleSegment(draft.segmentID, draft.splitFrame, leftText, rightText)
        pendingSubtitleSplitDraft = nil
    }

    func cancelSilencePlayheadAddPopup() {
        pendingSilencePlayheadAddDraft = nil
    }

    func cancelSubtitleMergeProposalPopup() {
        let restoresEditingFocus = pendingSubtitleMergeProposal != nil && editorMode.isEditing
        if let proposal = pendingSubtitleMergeProposal {
            AutomationLogger.shared.log(
                "subtitle_merge_proposal_popup_cancelled",
                fields: AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
            )
            let affectedIDs = Set(
                proposal.coveredSegmentIDs + [proposal.draggedSegmentID]
            )
            let restoreSummary = committedSubtitlePresentationCoordinator
                .publishCanonicalRestore(
                segmentIDs: affectedIDs,
                selectedSegmentID: proposal.draggedSegmentID
            )
            AutomationLogger.shared.log(
                "subtitle_overwrite_cancel_restore_published",
                fields: [
                    "proposal_id": .string(proposal.id.uuidString),
                    "dragged_segment_id": .string(
                        proposal.draggedSegmentID.uuidString
                    ),
                    "affected_segment_count": .int(affectedIDs.count),
                    "canonical_revision": .int(
                        committedSubtitlePresentationCoordinator
                            .latestCommittedPresentation?.revision ?? -1
                    ),
                    "consumer_count": .int(
                        restoreSummary.consumerCount
                    ),
                    "applied_consumer_count": .int(
                        restoreSummary.appliedConsumerCount
                    ),
                    "maximum_consumer_ms": .double(
                        restoreSummary.maximumConsumerMilliseconds
                    ),
                    "elapsed_ms": .double(
                        restoreSummary.elapsedMilliseconds
                    ),
                    "all_consumers_applied": .bool(
                        restoreSummary.allMountedConsumersApplied
                    )
                ]
            )
        }
        pendingSubtitleMergeProposal = nil
        subtitleMergeKeyboardSelection = .mergeSingle
        if restoresEditingFocus {
            endKeyboardNavigationInteraction()
        }
    }

    func confirmSubtitleMergeProposal(mergeStyle: SubtitleMergeStyle) {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["action"] = .string("merge")
        fields["merge_style"] = .string(mergeStyle.rawValue)
        AutomationLogger.shared.log("subtitle_merge_proposal_popup_confirmed", fields: fields)
        onMergeSubtitleSegments(proposal, mergeStyle)
        pendingSubtitleMergeProposal = nil
        subtitleMergeKeyboardSelection = .mergeSingle
        if editorMode.isEditing {
            endKeyboardNavigationInteraction()
        }
    }

    func confirmSubtitleOverwriteProposal() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        if proposal.presentation == .overwriteSweep,
           let expectedRevision = proposal.sourceRevision {
            let currentRanges = SubtitleBoundaryAdjustment.frameRangesByID(
                from: timelineSubtitles,
                fps: videoState.normalizedFPS
            )
            let currentRevision = SubtitleSegmentUXSourceRevision.resolve(
                source: timelineSubtitles,
                sourceFrameRanges: currentRanges
            )
            guard currentRevision == expectedRevision else {
                var staleFields = AutomationLogger.proposalFields(
                    prefix: "proposal",
                    proposal: proposal
                )
                staleFields["actual_source_revision"] = .string(
                    String(currentRevision)
                )
                staleFields["status"] = .string("stale_source_revision")
                AutomationLogger.shared.log(
                    "subtitle_overwrite_confirmation_rejected",
                    fields: staleFields
                )
                cancelSubtitleMergeProposalPopup()
                return
            }
        }
        var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["action"] = .string("overwrite")
        AutomationLogger.shared.log("subtitle_merge_proposal_popup_confirmed", fields: fields)
        onOverwriteSubtitleMergeProposal(proposal)
        if proposal.presentation == .overwriteSweep {
            // The action callback is intentionally fail-closed and returns no
            // success value. Clear the retained proposal transaction on both
            // success and failure so a rejected source projection cannot leave
            // ghost/dashed chrome stuck above canonical subtitles.
            _ = committedSubtitlePresentationCoordinator.publishLive(
                phase: .cancelled,
                frameRanges: [:],
                selectedSegmentID: proposal.draggedSegmentID
            )
        }
        pendingSubtitleMergeProposal = nil
        subtitleMergeKeyboardSelection = .mergeSingle
        if editorMode.isEditing {
            endKeyboardNavigationInteraction()
        }
    }

    func confirmDeleteSubtitleMergeProposal() {
        guard let proposal = pendingSubtitleMergeProposal else { return }
        var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["action"] = .string("delete")
        AutomationLogger.shared.log("subtitle_merge_proposal_popup_confirmed", fields: fields)
        onDeleteSubtitleMergeProposal(proposal)
        pendingSubtitleMergeProposal = nil
        subtitleMergeKeyboardSelection = .mergeSingle
        if editorMode.isEditing {
            endKeyboardNavigationInteraction()
        }
    }

    func cancelSubtitleSelectionActionPopup() {
        if let selection = pendingSubtitleSelectionAction {
            AutomationLogger.shared.log(
                "subtitle_selection_action_popup_cancelled",
                fields: AutomationLogger.selectionFields(prefix: "selection", selection: selection)
            )
        }
        pendingSubtitleSelectionAction = nil
    }

    func cancelPlayheadSliceActionMenu() {
        if let actionState = pendingPlayheadSliceAction {
            AutomationLogger.shared.log(
                "playhead_slice_action_menu_cancelled",
                fields: playheadSliceActionFields(actionState)
            )
        }
        pendingPlayheadSliceAction = nil
    }

    func cancelNLEClipMergeProposalPopup() {
        if let proposal = pendingNLEClipMergeProposal {
            AutomationLogger.shared.log(
                "nle_clip_merge_proposal_popup_cancelled",
                fields: nleClipMergeProposalFields(proposal)
            )
        }
        pendingNLEClipMergeProposal = nil
    }

    func confirmPlayheadSliceSubtitleDelete() {
        guard let actionState = pendingPlayheadSliceAction else { return }
        var fields = playheadSliceActionFields(actionState)
        fields["action"] = .string("delete_subtitle")
        fields["status"] = .string("requested")
        AutomationLogger.shared.log("playhead_slice_action_menu_confirmed", fields: fields)
        pendingPlayheadSliceAction = nil
        requestSubtitleDelete(segmentID: actionState.segmentID)
    }

    func confirmPlayheadSliceClipSplit() {
        guard let actionState = pendingPlayheadSliceAction else { return }
        var fields = playheadSliceActionFields(actionState)
        fields["action"] = .string("split_clip")
        fields["status"] = .string("requested")
        AutomationLogger.shared.log("playhead_slice_action_menu_confirmed", fields: fields)
        pendingPlayheadSliceAction = nil
        _ = requestSelectedNLEClipSplitIfAvailable(
            playheadFrame: actionState.playheadFrame,
            source: "playhead_slice_action_menu",
            alignsSubtitleTiming: true
        )
    }

    func playheadSliceActionFields(_ actionState: PlayheadSliceActionState) -> [String: AutomationLogValue] {
        [
            "target_segment_id": .string(actionState.segmentID.uuidString),
            "playhead_frame": .int(actionState.playheadFrame),
            "can_split_clip": .bool(actionState.canSplitClip)
        ]
    }

    func confirmNLEClipMergeProposal() {
        guard let proposal = pendingNLEClipMergeProposal else { return }
        var fields = nleClipMergeProposalFields(proposal)
        fields["action"] = .string("merge")
        AutomationLogger.shared.log("nle_clip_merge_proposal_popup_confirmed", fields: fields)
        _ = onMergeNLEClipProposal(proposal)
        pendingNLEClipMergeProposal = nil
    }

    func confirmDeleteNLEClipMergeProposal() {
        guard let proposal = pendingNLEClipMergeProposal else { return }
        var fields = nleClipMergeProposalFields(proposal)
        fields["action"] = .string("delete")
        AutomationLogger.shared.log("nle_clip_merge_proposal_popup_confirmed", fields: fields)
        _ = onDeleteNLEClipMergeProposal(proposal)
        pendingNLEClipMergeProposal = nil
    }

    func nleClipMergeProposalFields(
        _ proposal: NLEMulticlipTimelinePlanner.ClipMergeProposal
    ) -> [String: AutomationLogValue] {
        [
            "clip_id": .string(proposal.clipID),
            "covered_clip_id": .string(proposal.coveredClipID),
            "keep_clip_id": .string(proposal.keepClipID),
            "left_clip_id": .string(proposal.leftClipID),
            "right_clip_id": .string(proposal.rightClipID),
            "target": .string(proposal.target.rawValue),
            "edge": .string("\(proposal.edge)"),
            "proposed_start_frame": .int(proposal.proposedStartFrame),
            "proposed_end_frame": .int(proposal.proposedEndFrame),
            "allows_merge": .bool(proposal.allowsMerge),
            "allows_overwrite": .bool(proposal.allowsOverwrite)
        ]
    }

    func confirmSubtitleSelectionMerge(mergeStyle: SubtitleMergeStyle) {
        guard let selection = pendingSubtitleSelectionAction else { return }
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["action"] = .string("merge")
        fields["merge_style"] = .string(mergeStyle.rawValue)
        AutomationLogger.shared.log("subtitle_selection_action_popup_confirmed", fields: fields)
        onMergeSubtitleSelection(selection, mergeStyle)
        pendingSubtitleSelectionAction = nil
    }

    func confirmSubtitleSelectionOverwrite() {
        guard let selection = pendingSubtitleSelectionAction else { return }
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["action"] = .string("overwrite")
        AutomationLogger.shared.log("subtitle_selection_action_popup_confirmed", fields: fields)
        onOverwriteSubtitleSelection(selection)
        pendingSubtitleSelectionAction = nil
    }

    func confirmDeleteSubtitleSelection() {
        guard let selection = pendingSubtitleSelectionAction else { return }
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["action"] = .string("delete")
        AutomationLogger.shared.log("subtitle_selection_action_popup_confirmed", fields: fields)
        onDeleteSubtitleSelection(selection)
        pendingSubtitleSelectionAction = nil
    }

    func cancelSubtitleSelectionMove() {
        if let selection = activeSubtitleSelectionMove {
            AutomationLogger.shared.log(
                "subtitle_selection_move_cancelled",
                fields: AutomationLogger.selectionFields(prefix: "selection", selection: selection)
            )
        }
        activeSubtitleSelectionMove = nil
    }

    func requestSubtitleTimeEdit(_ segment: SubtitleSegment) {
        prepareNonTextPopupPresentation("subtitle_time_edit")
        onCancelSubtitleTimingPreview()
        cancelSubtitleSplitPopup()
        cancelSilencePlayheadAddPopup()
        cancelSubtitleMergeProposalPopup()
        cancelSubtitleSelectionActionPopup()
        cancelPlayheadSliceActionMenu()
        cancelNLEClipMergeProposalPopup()
        cancelSubtitleSelectionMove()
        onPausePlaybackForTimelineInteraction()
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        isWhisperRecognitionPopupPresented = false
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        isVideoInfoPopupPresented = false
        pendingVideoFrameJumpDraft = nil
        cancelVoiceInputPanels()

        pendingSubtitleTimeEditDraft = SubtitleTimeEditDraftState(
            segmentID: segment.id,
            segmentIndex: segment.index,
            startTime: segment.start,
            endTime: segment.end,
            fps: videoState.normalizedFPS,
            totalFrames: subtitleTimeEditTotalFrames ?? timelineTotalFrames,
            displayFormat: editorInterfaceSettings.subtitleTimeDisplayFormat
        )
    }

    func commitSubtitleTimeEdit(
        segmentID: UUID,
        startFrame: Int,
        endFrame: Int,
        movesPreviousSubtitles: Bool,
        movesFollowingSubtitles: Bool
    ) {
        onEditSubtitleTiming(
            segmentID,
            startFrame,
            endFrame,
            movesPreviousSubtitles,
            movesFollowingSubtitles
        )
        pendingSubtitleTimeEditDraft = nil
    }

    func prepareDiagnosticsLogPackageForSharing() {
        Task { @MainActor in
            do {
                let logPackageURL = try await onPrepareDiagnosticsLogPackage()
                // Keep only data in state. Localize the message at the view
                // boundary so a runtime language change cannot leave a stale
                // English success string in the alert.
                diagnosticsLogExportSuccessMessage = logPackageURL.lastPathComponent
                isDiagnosticsLogExportSuccessPresented = true
            } catch let deliveryError as TaptionDiagnosticsLogDeliveryError {
                // iCloud Drive is off, but the package was written locally.
                // Offer it through the share sheet (Files / AirDrop / Mail)
                // instead of leaving the user with no way to get the logs out.
                if let localPackageURL = deliveryError.localPackageURL {
                    diagnosticsLogPackageShareItem = DiagnosticsLogPackageShareItem(
                        fileURL: localPackageURL
                    )
                    AutomationLogger.shared.log(
                        "diagnostics_log_package_failed",
                        fields: [
                            "reason": .string(deliveryError.localizedDescription),
                            "filename": .string(localPackageURL.lastPathComponent),
                            "status": .string("fallback_local_share")
                        ]
                    )
                } else {
                    let reason = deliveryError.localizedDescription
                    diagnosticsLogExportErrorMessage = appUILocalization.text(
                        AppUIStrings.diagnosticsLogPackageFailedTemplate,
                        replacements: ["{reason}": reason]
                    )
                    isDiagnosticsLogExportErrorPresented = true
                    AutomationLogger.shared.log(
                        "diagnostics_log_package_failed",
                        fields: [
                            "reason": .string(reason),
                            "status": .string("failed")
                        ]
                    )
                }
            } catch {
                let reason = error.localizedDescription
                diagnosticsLogExportErrorMessage = appUILocalization.text(
                    AppUIStrings.diagnosticsLogPackageFailedTemplate,
                    replacements: ["{reason}": reason]
                )
                isDiagnosticsLogExportErrorPresented = true
                AutomationLogger.shared.log(
                    "diagnostics_log_package_failed",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("failed")
                    ]
                )
            }
        }
    }

    /// Consent has already been granted by Settings. The share sheet is the
    /// route for a device with no Mail account; its dismissal removes the file.
    func exportBugReportFile() {
        Task { @MainActor in
            do {
                let packageURL = try await onPrepareBugReportLogPackage()
                diagnosticsLogPackageShareItem = DiagnosticsLogPackageShareItem(
                    fileURL: packageURL,
                    removesFileAfterSharing: true
                )
                AutomationLogger.shared.log(
                    "bug_report_share_result",
                    fields: ["status": .string("prepared")]
                )
            } catch {
                diagnosticsLogExportErrorMessage = AppUIStrings.bugReportPreparationFailedMessage
                isDiagnosticsLogExportErrorPresented = true
                AutomationLogger.shared.log(
                    "bug_report_share_result",
                    fields: ["status": .string("failed")]
                )
            }
        }
    }

    /// Consent has already been granted by Settings. The sanitized report text
    /// is built now (it may include events newer than the review) and sent to
    /// PostHog; nothing is written to disk (BGXPOS1126).
    func sendBugReportToPostHog() {
        let reportText: String
        do {
            reportText = try onPrepareBugReportReviewText()
        } catch {
            presentBugReportSendFailure(status: "prepare_failed")
            return
        }
        let environment = BugReportEnvironment.current(packageFilename: "posthog")
        Task { @MainActor in
            do {
                bugReportSentID = try await BugReportPostHogSender().send(
                    reportText: reportText,
                    environment: environment
                )
                AutomationLogger.shared.log(
                    "bug_report_send_result",
                    fields: ["status": .string("sent")]
                )
            } catch {
                presentBugReportSendFailure(status: "send_failed")
            }
        }
    }

    private func presentBugReportSendFailure(status: String) {
        diagnosticsLogExportErrorMessage = appUILocalization.text(
            AppUIStrings.bugReportSendFailedMessage
        )
        isDiagnosticsLogExportErrorPresented = true
        AutomationLogger.shared.log(
            "bug_report_send_result",
            fields: ["status": .string(status)]
        )
    }

    // Keep the aggregate popup value out of the interaction reader's generic
    // return buffer. The Group retains the existing child order and identity;
    // only the construction boundary is erased.
    func popupOverlays() -> AnyView {
        AnyView(Group {
            if let marker = pendingTimelineMarkerMemo {
                TimelineMarkerMemoPopupView(
                    marker: marker,
                    fps: videoState.normalizedFPS,
                    keyboardHeight: layoutKeyboardHeight,
                    onCancel: {
                        pendingTimelineMarkerMemo = nil
                    },
                    onSave: { memo, chapterTitle in
                        onUpdateTimelineMarkerMemo(marker.id, memo, chapterTitle)
                        pendingTimelineMarkerMemo = nil
                    },
                    onDelete: {
                        onRemoveTimelineMarker(marker.id)
                        pendingTimelineMarkerMemo = nil
                    }
                )
                .id(marker.id)
                .onAppear {
                    AutomationLogger.shared.log(
                        "timeline_marker_memo_popup_presented",
                        fields: [
                            "marker_id": .string(marker.id),
                            "frame": .int(marker.frame)
                        ]
                    )
                }
            }
            if let frame = playheadKnobActionFrame {
                PlayheadKnobActionPopupView(
                    frame: frame,
                    fps: videoState.normalizedFPS,
                    hasMarkerAtPlayhead: playheadKnobMarkerAtFrame != nil,
                    movableMarkers: playheadKnobMovableMarkers,
                    destinationOccupied: playheadKnobMoveDestinationIsOccupied,
                    keyboardHeight: layoutKeyboardHeight,
                    onOpenMarkerMemo: editPlayheadKnobMarkerMemo,
                    onMoveMarker: moveMarkerFromPlayheadKnobPopup,
                    onDismiss: { playheadKnobActionFrame = nil }
                )
            }
            if isProjectMenuPopupPresented {
                ProjectMenuPopupView(
                    onPresentProjectExport: {
                        isProjectMenuPopupPresented = false
                        onPresentProjectExport()
                    },
                    onImportProjectFile: {
                        isProjectMenuPopupPresented = false
                        onImportProjectFile()
                    },
                    onOpenProjectFile: {
                        isProjectMenuPopupPresented = false
                        onOpenProjectFile()
                    },
                    onOpenMediaManager: {
                        // MEDMGR1104: the model presents the popup; a notification
                        // keeps this host free of another stored closure.
                        isProjectMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentFinalierMediaManager,
                            object: nil
                        )
                    },
                    onOpenReviewPackage: {
                        // REVPKG1104: same model-driven route as the Media Manager.
                        isProjectMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentReviewPackage,
                            object: nil
                        )
                    },
                    onOpenSpeechCleanup: {
                        // AIASST1128: same model-driven route.
                        isProjectMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentSpeechCleanup,
                            object: nil
                        )
                    },
                    onOpenAvatarPacks: {
                        // AVTPCK1104: same model-driven route.
                        isProjectMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentAvatarPackManager,
                            object: nil
                        )
                    },
                    onDismiss: {
                        isProjectMenuPopupPresented = false
                    }
                )
            }
            if isSubtitleStyleExportPopupPresented && !isDocumentEditingBlocked {
                SubtitleStyleFooterExportPopupView(
                    isTranslatedSRTEnabled: hasExportableSubtitleTranslationTracks,
                    onExport: { destination in
                        isSubtitleStyleExportPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionCommitPendingSubtitleTextEdits,
                            object: nil
                        )
                        persistCurrentTimelineWorkspace()
                        onSaveAndExportSubtitleStyle(
                            destination,
                            subtitleStyleSettings.normalized,
                            editorInterfaceSettings.subtitleSaveFormat
                        )
                    },
                    onDismiss: {
                        isSubtitleStyleExportPopupPresented = false
                    }
                )
            }
            // Phone Phase 1 (batch 2026-08-04 #10): 더보기 popup for the tab
            // bar. Each row reuses the exact action closure (preparation,
            // premium gating, workspace persistence) its pre-restructure menu
            // entry ran, so behavior is unchanged — only the surface moved.
            if isPhoneMoreMenuPopupPresented {
                PhoneMoreMenuPopupView(
                    showsFCPXMLMenu: featureAccessSnapshot.finalCutProjectExport.isVisible,
                    showsLumaMenu: featureAccessSnapshot.lumaTools.isVisible,
                    onSave: {
                        isPhoneMoreMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionCommitPendingSubtitleTextEdits,
                            object: nil
                        )
                        persistCurrentTimelineWorkspace()
                        onSaveSRT()
                    },
                    onSubtitleStyleExport: {
                        guard !isDocumentEditingBlocked else { return }
                        isPhoneMoreMenuPopupPresented = false
                        prepareNonTextPopupPresentation("subtitle_style_export")
                        isSubtitleStyleExportPopupPresented = true
                    },
                    onOpenVideo: {
                        isPhoneMoreMenuPopupPresented = false
                        onOpenVideo()
                    },
                    onPresentProjectExport: {
                        isPhoneMoreMenuPopupPresented = false
                        onPresentProjectExport()
                    },
                    onImportProjectFile: {
                        isPhoneMoreMenuPopupPresented = false
                        onImportProjectFile()
                    },
                    onOpenProjectFile: {
                        isPhoneMoreMenuPopupPresented = false
                        onOpenProjectFile()
                    },
                    onOpenMediaManager: {
                        isPhoneMoreMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentFinalierMediaManager,
                            object: nil
                        )
                    },
                    onOpenReviewPackage: {
                        isPhoneMoreMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentReviewPackage,
                            object: nil
                        )
                    },
                    onOpenSpeechCleanup: {
                        isPhoneMoreMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentSpeechCleanup,
                            object: nil
                        )
                    },
                    onOpenAvatarPacks: {
                        isPhoneMoreMenuPopupPresented = false
                        NotificationCenter.default.post(
                            name: .taptionPresentAvatarPackManager,
                            object: nil
                        )
                    },
                    onExportFCPXML: { mode in
                        isPhoneMoreMenuPopupPresented = false
                        guard isPremiumActive else {
                            presentPremiumFeaturePrompt(.finalCutProjectExport)
                            return
                        }
                        persistCurrentTimelineWorkspace()
                        onExportFCPXML(mode)
                    },
                    onExportLuma: {
                        isPhoneMoreMenuPopupPresented = false
                        guard isPremiumActive else {
                            presentPremiumFeaturePrompt(.lumaTools)
                            return
                        }
                        onExportLuma()
                    },
                    onExit: {
                        isPhoneMoreMenuPopupPresented = false
                        persistCurrentTimelineWorkspace()
                        onExit()
                    },
                    onSettings: {
                        guard !isDocumentEditingBlocked else { return }
                        isPhoneMoreMenuPopupPresented = false
                        prepareNonTextPopupPresentation("editor_settings")
                        editorSettingsInitialCategory = .control
                        onRefreshTemporaryWorkspaceUsage()
                        isEditorSettingsPopupPresented = true
                    },
                    onHelp: {
                        isPhoneMoreMenuPopupPresented = false
                        onHelp()
                    },
                    onDismiss: {
                        isPhoneMoreMenuPopupPresented = false
                    }
                )
                .background(VideoSurfaceControlExclusion())
            }
            if isEditorSettingsPopupPresented && !isDocumentEditingBlocked {
                EditorSettingsPopupView(
                    settings: editorInterfaceSettings,
                    isPremiumActive: isPremiumActive,
                    showsVoiceSettings: featureAccessSnapshot.voiceTools.isVisible,
                    showsSpeakerSettings: featureAccessSnapshot.speakerSettings.isVisible,
                    showsDiagnosticsLogExport: true,
                    temporaryWorkspaceUsage: temporaryWorkspaceUsage,
                    whisperModelStorageSummary: whisperModelStorageSummary,
                    onDeleteUnusedWhisperModels: onDeleteUnusedWhisperModels,
                    initialCategory: editorSettingsInitialCategory,
                    onChange: onPreviewEditorInterfaceSettings,
                    onCommit: onApplyEditorInterfaceSettings,
                    onPreviewTheme: onPreviewEditorInterfaceSettings,
                    onCommitTheme: onCommitPreviewedEditorInterfaceSettings,
                    onFactoryReset: onFactoryResetEditorSettings,
                    latestSettings: latestEditorInterfaceSettings,
                    onLoadUserDefault: onLoadEditorInterfaceUserSettings,
                    onSaveUserDefault: onSaveEditorInterfaceUserSettings,
                    onRequestPremiumFeature: { _ in },
                    onRefreshTemporaryWorkspaceUsage: onRefreshTemporaryWorkspaceUsage,
                    onClearTemporaryWorkspace: onClearTemporaryWorkspace,
                    onPrepareDiagnosticsLogPackage: {
                        prepareDiagnosticsLogPackageForSharing()
                    },
                    onSendBugReport: {
                        sendBugReportToPostHog()
                    },
                    onExportBugReportFile: {
                        exportBugReportFile()
                    },
                    onReviewBugReport: {
                        try? onPrepareBugReportReviewText()
                    },
                    subtitleLearningCaptions: timelineSubtitles,
                    subtitleLearningSourceRevision: subtitleSourceRevision,
                    subtitleLearningSourceFPS: videoState.normalizedFPS,
                    subtitleLearningLanguageTag: editorInterfaceSettings.voiceInputLocaleIdentifier,
                    onApplyWordCorrections: onApplyWordCorrections,
                    onApplySubtitleLearningProposalBatch:
                        onApplySubtitleLearningProposalBatch,
                    onPrepareEnglishTranslation: onPrepareEnglishTranslation,
                    subtitleLearningLocalModelPresentation:
                        subtitleTranslationProviderPresentation.localModel,
                    onSelectSubtitleLearningLocalModel: onSelectTranslationLocalModel,
                    onInstallSubtitleLearningLocalModel: onInstallTranslationLocalModel,
                    onCancelSubtitleLearningLocalModelDownload:
                        onCancelTranslationLocalModelDownload,
                    onDeleteSubtitleLearningLocalModel: onDeleteTranslationLocalModel,
                    externalAIProjectURL: externalAIProjectURL,
                    onAgentCommand: { action, value in
                        guard !isDocumentEditingBlocked, !isBatchCaptionQueueMode,
                              !isAppModalInputBlocked, !isWritingOnTrackpad,
                              EditorAgentActions.ids.contains(action) || action == EditorAgentActions.preview
                        else { return false }
                        if action == EditorAgentActions.preview {
                            guard value == nil, let preview = agentToolBridge?.preview(),
                                  preview.canShowSelectedVideo else { return false }
                            isEditorSettingsPopupPresented = false
                            onSeekToFrame(preview.start)
                            return true
                        }
                        if let tool = EditorAgentTool(rawValue: action) {
                            return performAgentTool(tool, value: value)
                        }
                        if action == EditorAgentActions.trim { return true }
                        if let panel = EditorAgentActions.panels.first(where: { "open_" + $0.rawValue == action }) {
                            let dock = phoneToolDockActions
                            guard dock.isAvailable(panel), dock.isEnabled(panel) else { return false }
                            isEditorSettingsPopupPresented = false
                            dock.perform(panel)
                        } else if action == "open_export" {
                            isEditorSettingsPopupPresented = false
                            performPhoneTopBarAction(.export)
                        } else if action == "undo" {
                            return canUndoSubtitleEdit && onUndoSubtitleEdit()
                        } else if action == "redo" {
                            return canRedoSubtitleEdit && onRedoSubtitleEdit()
                        } else {
                            performRemappableKeyboardShortcut(action)
                        }
                        return true
                    },
                    onDismiss: {
                        isEditorSettingsPopupPresented = false
                        editorSettingsInitialCategory = .control
                    }
                )
            }
            if isChapterNavigationListPresented {
                let rows = chapterNavigationEntries()
                ChapterNavigationListPanelView(
                    entries: rows,
                    currentIndex: ChapterNavigationList.currentIndex(
                        entries: rows,
                        frame: chapterNavigationCurrentFrame()
                    ),
                    onSelect: onSelectChapterNavigationEntry,
                    onEditChapter: onEditChapterNavigationEntry,
                    onDeleteChapter: onDeleteChapterNavigationEntry,
                    onAddChapterAtPlayhead: onAddChapterAtPlayhead,
                    onCopyChapters: onCopyChapterNavigationList,
                    onClose: onDismissChapterNavigationList
                )
            }
            if isSubtitleStylePopupPresented && !isDocumentEditingBlocked {
                SubtitleStylePopupView(
                    settings: subtitleStyleSettings,
                    isPremiumActive: isPremiumActive || featureAccessSnapshot.speakerSettings.isUnlocked,
                    showsSpeakerSettings: featureAccessSnapshot.speakerSettings.isVisible,
                    showsCustomFontImport: featureAccessSnapshot.customFontImport.isVisible,
                    showsIconAlignment: featureAccessSnapshot.iconAlignment.isVisible,
                    showsUHD: true,
                    onCancel: {
                        liveSubtitleStyleSettings = nil
                        isSubtitleStylePopupPresented = false
                    },
                    onRequestPremiumFeature: { _ in },
                    onChange: { settings in
                        guard !isDocumentEditingBlocked else { return }
                        liveSubtitleStyleSettings = settings
                    },
                    onApply: { settings in
                        guard !isDocumentEditingBlocked else { return }
                        liveSubtitleStyleSettings = nil
                        onApplySubtitleStyle(settings)
                        isSubtitleStylePopupPresented = false
                    },
                    onApplyPreset: { preset in
                        guard !isDocumentEditingBlocked else { return }
                        liveSubtitleStyleSettings = nil
                        onApplySubtitleStylePreset(preset)
                        isSubtitleStylePopupPresented = false
                    },
                    onLoadUserDefault: {
                        onLoadSubtitleStyleUserSettings()
                    },
                    onSaveUserDefault: { settings in
                        onSaveSubtitleStyleUserSettings(settings)
                    },
                    subtitleSaveFormat: editorInterfaceSettings.subtitleSaveFormat,
                    onSetSubtitleSaveFormat: { format in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingSubtitleSaveFormat(format)
                        )
                    },
                    isSpeakerRecognitionEnabled: editorInterfaceSettings.speakerRecognitionEnabled,
                    isSpeakerLearningEnabled: editorInterfaceSettings.resolvedSpeakerLearningEnabled,
                    onForgetLearnedSpeakerVoices: onResetLearnedSpeakerProfiles,
                    keyboardHeight: layoutKeyboardHeight
                )
            }
            // ONE merged 자동 자막 menu (owner): the standalone Auto Caption
            // popup became this popup's first tab and the standalone 영상 분석
            // menu is gone. Every start path below is the pre-merge entry
            // point, unchanged.
            if isWhisperRecognitionPopupPresented {
                WaveformVADRunPopupView(
                    settings: editorInterfaceSettings,
                    loadState: waveformSpeechRegionLoadState,
                    hasLoadedMedia: isVideoLoaded,
                    initialTab: autoCaptionMenuInitialTab,
                    precisionStep: clipAnalysisPrecisionStep,
                    subtitleAutoSnapEnabled: subtitleAutoSnapToCutEnabled,
                    silenceCutSplitEnabled: silenceCutSplitEnabled,
                    silenceCutAutoDeleteEnabled: silenceCutAutoDeleteEnabled,
                    silenceCutMinimumSeconds: silenceCutMinimumSeconds,
                    silenceCutSpeechGuardSeconds: silenceCutSpeechGuardSeconds,
                    silenceCutDeleteInProgress: silenceCutDeleteInProgress,
                    clipAnalysisProgress: clipAnalysisProgress,
                    clipAnalysisProgressDetail: clipAnalysisProgressDetail,
                    canStartSpeakerRecognition: isVideoLoaded && timelineSubtitles.contains {
                        !$0.isGap
                            && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    },
                    hasSourceSubtitlesForTranslation: timelineSubtitles.contains {
                        !$0.isGap
                            && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    },
                    isSpeakerRecognitionEnabled: editorInterfaceSettings.speakerRecognitionEnabled,
                    isSpeakerLearningEnabled: editorInterfaceSettings.resolvedSpeakerLearningEnabled,
                    speakerDiarizationProgress: speakerDiarizationProgress,
                    autoCaptionMenuRunState: autoCaptionMenuRunState,
                    subtitleTranslationState: subtitleTranslationState,
                    subtitleTranslationPresentation: subtitleTranslationPresentation,
                    subtitleTranslationLanguageCandidates:
                        subtitleTranslationLanguageCandidates,
                    subtitleTranslationSearchText: subtitleTranslationSearchText,
                    subtitleTranslationSourceLanguageTag:
                        subtitleTranslationSourceLanguageTag,
                    subtitleTranslationProviderPresentation:
                        subtitleTranslationProviderPresentation,
                    autoCaptionTab: STTRecognitionPopupView(
                        state: whisperRecognitionMenuState,
                        showsSTT2CandidateControls: showsSTT2CandidateControls,
                        isFeatureEnabled: editorInterfaceSettings.autoCaptionEnabled,
                        isFeatureToggleEnabled: !whisperRecognitionMenuState.isRecognitionRunning
                            && !autoCaptionMenuRunState.isRunning,
                        onSetFeatureEnabled: { enabled in
                            onApplyEditorInterfaceSettings(
                                editorInterfaceSettings.updatingAutoCaptionEnabled(enabled)
                            )
                        },
                        onSelectModel: onSelectWhisperRecognitionModel,
                        onDownloadModel: onDownloadWhisperRecognitionModel,
                        onUpdateModel: onUpdateWhisperRecognitionModel,
                        onCancelDownload: onCancelWhisperRecognitionModelDownload,
                        onDeleteModel: onDeleteWhisperRecognitionModel,
                        onDownloadModelID: onDownloadWhisperRecognitionModelID,
                        onUpdateModelID: onUpdateWhisperRecognitionModelID,
                        onDeleteModelID: onDeleteWhisperRecognitionModelID,
                        onToggleSTT2FullComparison: onToggleWhisperRecognitionSTT2FullComparison,
                        usesLoRA: editorInterfaceSettings.autoCaptionUsesLoRA,
                        onSetUsesLoRA: { enabled in
                            onApplyEditorInterfaceSettings(
                                editorInterfaceSettings.updatingAutoCaptionUsesLoRA(enabled)
                            )
                        },
                        usesDL: editorInterfaceSettings.autoCaptionUsesDL,
                        onSetUsesDL: { enabled in
                            onApplyEditorInterfaceSettings(
                                editorInterfaceSettings.updatingAutoCaptionUsesDL(enabled)
                            )
                        },
                        alignsCutsAndGapsOnStart: autoCaptionAlignsCutsAndGapsOnStart,
                        onSetAlignCutsAndGapsOnStart: onSetAutoCaptionAlignsCutsAndGapsOnStart,
                        cutAnalysisPrecisionStep: clipAnalysisPrecisionStep,
                        onStartRecognition: { authorization in
                            guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                            onResetNLETimelineForFreshVAD()
                            if silenceCutSplitEnabled {
                                onStartSilencePreparedAutoCaption(authorization)
                            } else {
                                onStartWhisperRecognition(authorization)
                            }
                            dismissAutoCaptionMenu()
                        }
                    ),
                    whisperRecognitionMenuState: whisperRecognitionMenuState,
                    audioEnhancementCoordinator: audioEnhancementCoordinator,
                    onRunAudioEnhancement: onRunAudioEnhancement,
                    onApplyAudioEnhancement: onApplyAudioEnhancement,
                    onBypassAudioEnhancement: onBypassAudioEnhancement,
                    onSetAudioEnhancementApplyFilter: onSetAudioEnhancementApplyFilter,
                    onCancelAudioEnhancement: onCancelAudioEnhancement,
                    audioEnhancementProgress: audioEnhancementProgress,
                    // Save applies the project draft, persists user defaults,
                    // and keeps the popup open. Only Start resets the timeline.
                    onApply: { settings in
                        guard !isDocumentEditingBlocked else { return }
                        onApplyEditorInterfaceSettings(settings)
                        onApplyAutoCaptionMenuSettings()
                    },
                    onSaveUserDefault: { settings, precisionStep, subtitleAutoSnapEnabled, report in
                        guard !isDocumentEditingBlocked else { return false }
                        return onSaveAutoCaptionMenuUserSettings(
                            settings,
                            precisionStep,
                            subtitleAutoSnapEnabled,
                            report
                        )
                    },
                    onStart: { settings in
                        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                        onApplyEditorInterfaceSettings(settings)
                        onResetNLETimelineForFreshVAD()
                        onStartWaveformVADDetection()
                        dismissAutoCaptionMenu()
                    },
                    onStartCombinedRun: { settings, authorization in
                        guard !isBatchCaptionQueueRunning else { return }
                        // The combined run applies all four tabs' configured
                        // settings: the VAD draft lands here, and the cut,
                        // speaker and Auto Caption settings are already
                        // persisted by their own controls.
                        if !isDocumentEditingBlocked {
                            onApplyEditorInterfaceSettings(settings)
                        }
                        if !isBatchCaptionQueueMode {
                            guard !isDocumentEditingBlocked else { return }
                            onResetNLETimelineForFreshVAD()
                        }
                        onStartCombinedAutoCaptionRun(authorization)
                        dismissAutoCaptionMenu()
                    },
                    onStopRun: onStopCombinedAutoCaptionRun,
                    onChangePrecision: onChangeClipAnalysisPrecision,
                    onChangeSubtitleAutoSnap: onChangeSubtitleAutoSnapToCut,
                    onChangeSilenceCutSplit: { enabled in
                        if enabled && !editorInterfaceSettings.waveformVADEnabled {
                            onApplyEditorInterfaceSettings(
                                editorInterfaceSettings.updatingWaveformVADEnabled(true)
                            )
                        }
                        onChangeSilenceCutSplit(enabled)
                    },
                    onChangeSilenceCutAutoDelete: { enabled in
                        if enabled && !editorInterfaceSettings.waveformVADEnabled {
                            onApplyEditorInterfaceSettings(
                                editorInterfaceSettings.updatingWaveformVADEnabled(true)
                            )
                        }
                        onChangeSilenceCutAutoDelete(enabled)
                    },
                    onChangeSilenceCutMinimumSeconds: onChangeSilenceCutMinimumSeconds,
                    onChangeSilenceCutSpeechGuardSeconds: onChangeSilenceCutSpeechGuardSeconds,
                    // The press is the request, so the model makes it true
                    // instead of asking the user to flip 무음 컷 분할 first.
                    // The popup stays open: the button's own title reports the
                    // delete, and the timeline is visible behind it.
                    onStartSilenceCutDelete: onStartSilenceCutDelete,
                    onStartClipAnalysis: {
                        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                        // Background run (owner): start analysis, close the popup so
                        // subtitle editing continues; the bottom-menu button turns
                        // blue while running and reopening shows live progress.
                        onStartVideoClipAnalysis()
                        dismissAutoCaptionMenu()
                    },
                    onStartSpeakerRecognition: {
                        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                        onStartSpeakerDiarization()
                        dismissAutoCaptionMenu()
                    },
                    onSetVADEnabled: { enabled in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingWaveformVADEnabled(enabled)
                        )
                        if !enabled { onChangeSilenceCutSplit(false) }
                    },
                    onSetCutAnalysisEnabled: { enabled in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingClipAnalysisEnabled(enabled)
                        )
                    },
                    onSetSpeakerRecognitionEnabled: { enabled in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingSpeakerRecognitionEnabled(enabled)
                        )
                    },
                    onSetSpeakerRecognitionMaximumSpeakerCount: { count in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings
                                .updatingSpeakerRecognitionMaximumSpeakerCount(count)
                        )
                    },
                    onSetSpeakerLearningEnabled: { enabled in
                        onApplyEditorInterfaceSettings(
                            editorInterfaceSettings.updatingSpeakerLearningEnabled(enabled)
                        )
                    },
                    onSetSpeakerDiarizationEngine: onSetSpeakerDiarizationEngine,
                    onSetTranslationEnabled: onSetSubtitleTranslationEnabled,
                    onSetTranslationOutputStyle: onSetSubtitleTranslationOutputStyle,
                    onUpdateTranslationSearch: onUpdateSubtitleTranslationSearch,
                    onRefreshTranslationLanguages:
                        onRefreshSubtitleTranslationLanguages,
                    onAddTranslationTarget: onAddSubtitleTranslationTarget,
                    onRemoveTranslationTarget: onRemoveSubtitleTranslationTarget,
                    onSelectTranslationTrack: onSelectSubtitleTranslationTrack,
                    onStartTranslation: {
                        guard !isBatchCaptionQueueMode, !isDocumentEditingBlocked else { return }
                        if onStartSubtitleTranslation() {
                            dismissAutoCaptionMenu()
                        }
                    },
                    onCancelTranslation: onCancelSubtitleTranslation,
                    onExportTranslationSRT: onExportSubtitleTranslationSRT,
                    onSelectTranslationProvider: onSelectTranslationProvider,
                    onSelectTranslationLocalModel: onSelectTranslationLocalModel,
                    onInstallTranslationLocalModel: onInstallTranslationLocalModel,
                    onCancelTranslationLocalModelDownload: onCancelTranslationLocalModelDownload,
                    onDeleteTranslationLocalModel: onDeleteTranslationLocalModel,
                    onPrepareExternalAIRequest: onPrepareExternalAIRequest,
                    onCopyExternalAIRequest: onCopyExternalAIRequest,
                    onImportExternalAIResult: onImportExternalAIResult,
                    onApplyExternalAIProposal: onApplyExternalAIProposal,
                    onClearExternalAIExchange: onClearExternalAIExchange,
                    onDismiss: dismissAutoCaptionMenu
                )
            }
            TouchWidgetEditPopupLayer(
                subtitleSplitDraft: pendingSubtitleSplitDraft,
                subtitleMergeProposal: pendingSubtitleMergeProposal,
                subtitleMergeKeyboardSelection: subtitleMergeKeyboardSelection,
                showsSubtitleMergeKeyboardNavigation:
                    isHardwareKeyboardActiveForInputRouting,
                subtitleSelectionActionState: pendingSubtitleSelectionAction,
                subtitleSelectionRangeStepAvailability: subtitleSelectionRangeStepAvailability,
                onStepSubtitleSelectionRange: stepPendingSubtitleSelectionRange,
                playheadSliceActionState: pendingPlayheadSliceAction,
                nleClipMergeProposal: pendingNLEClipMergeProposal,
                keyboardHeight: layoutKeyboardHeight,
                placementSource: "editor_root",
                logsLayout: true,
                onCancelSubtitleSplit: cancelSubtitleSplitPopup,
                onSubtitleSplitCursorChanged: updateSubtitleSplitCursor,
                onConfirmSubtitleSplit: confirmSubtitleSplit,
                onCancelSubtitleMergeProposal: cancelSubtitleMergeProposalPopup,
                onConfirmSubtitleMerge: confirmSubtitleMergeProposal,
                onConfirmSubtitleOverwrite: confirmSubtitleOverwriteProposal,
                onConfirmDeleteSubtitleMergeProposal: confirmDeleteSubtitleMergeProposal,
                onCancelSubtitleSelectionAction: cancelSubtitleSelectionActionPopup,
                onConfirmSubtitleSelectionMerge: confirmSubtitleSelectionMerge,
                onConfirmSubtitleSelectionOverwrite: confirmSubtitleSelectionOverwrite,
                onConfirmDeleteSubtitleSelection: confirmDeleteSubtitleSelection,
                onCancelPlayheadSliceAction: cancelPlayheadSliceActionMenu,
                onConfirmPlayheadSliceSubtitleDelete: confirmPlayheadSliceSubtitleDelete,
                onConfirmPlayheadSliceClipSplit: confirmPlayheadSliceClipSplit,
                onCancelNLEClipMergeProposal: cancelNLEClipMergeProposalPopup,
                onConfirmNLEClipMerge: confirmNLEClipMergeProposal,
                onConfirmDeleteNLEClipMergeProposal: confirmDeleteNLEClipMergeProposal
            )
            if isSubtitleVideoExportInProgress {
                SubtitleVideoExportProgressPopupView(
                    operation: subtitleVideoExportOperation ?? .subtitleOnly,
                    outputFormat: editorInterfaceSettings.videoExportFormat,
                    progress: subtitleVideoExportProgress,
                    onCancel: onCancelSubtitleVideoExport
                )
            }
            if editorInterfaceSettings.waveformVADEnabled,
               case .loading(_, let progress) = waveformSpeechRegionLoadState {
                VStack(alignment: .leading, spacing: 8) {
                    Text(appUILocalization.text(AppUIStrings.settingsWaveformVADTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.panelTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    ProgressView(value: progress, total: 1.0)
                        .progressViewStyle(.linear)
                        .tint(editorInterfaceSettings.palette.accentPrimaryStroke)
                        .frame(width: 220)
                }
                .padding(.horizontal, TaptionDesignMetrics.relaxedSpacing)
                .padding(.vertical, 12)
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .accessibilityIdentifier("popup.waveform_vad_progress")
            }
            if let draft = pendingVideoFrameJumpDraft {
                VideoFrameJumpPopupView(
                    draft: draft,
                    trackpadPresentation: touchWidgetTrackpadPresentation,
                    keyboardHeight: layoutKeyboardHeight,
                    onPreview: { frame in
                        onPreviewFrameJump(frame)
                    },
                    onCancel: { originalFrame, presentationToken in
                        // The first outside tap cancels immediately. Keep the
                        // presentation-identity guard so a stale callback can
                        // never roll back a committed jump or close a popup the
                        // user just reopened on the same frame.
                        guard VideoFrameJumpTrackpadRoutingPolicy.allowsDebouncedCancel(
                            scheduledPresentation: presentationToken,
                            presentedPresentation: pendingVideoFrameJumpDraft?.presentationToken
                        ) else {
                            return
                        }
                        onCancelPreviewedFrameJump(originalFrame)
                        pendingVideoFrameJumpDraft = nil
                    },
                    onCommit: { frame in
                        // Idempotent: whichever explicit action resolves this
                        // presentation first wins, and a duplicate cannot seek
                        // a second time.
                        guard pendingVideoFrameJumpDraft != nil else { return }
                        onSeekToFrame(frame)
                        pendingVideoFrameJumpDraft = nil
                    }
                )
            }
            if isVideoInfoPopupPresented {
                VideoInfoDetailPopupView(
                    videoState: videoState,
                    nleTimelineClips: nleTimelineClips,
                    resolveSourceReferences: resolveVideoInfoSourceReferences,
                    keyboardHeight: layoutKeyboardHeight,
                    onDismiss: {
                        isVideoInfoPopupPresented = false
                    }
                )
            }
            if let draft = pendingSubtitleTimeEditDraft {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())
                        .onTapGesture(perform: cancelSubtitleTimeEditPopup)

                    SubtitleTimeEditPopupView(
                        draft: draft,
                        keyboardHeight: layoutKeyboardHeight,
                        onPreview: { startFrame, endFrame, movesPrevious, movesFollowing in
                            onPreviewSubtitleTiming(
                                draft.segmentID,
                                startFrame,
                                endFrame,
                                movesPrevious,
                                movesFollowing
                            )
                        },
                        onApply: { startFrame, endFrame, movesPrevious, movesFollowing in
                            commitSubtitleTimeEdit(
                                segmentID: draft.segmentID,
                                startFrame: startFrame,
                                endFrame: endFrame,
                                movesPreviousSubtitles: movesPrevious,
                                movesFollowingSubtitles: movesFollowing
                            )
                        }
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(VideoSurfaceControlExclusion())
            }
            if let speakerSavePrompt = subtitleSpeakerSavePrompt {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onCancelSpeakerTaggedSRTSave)

                    SubtitleSpeakerSavePopupView(
                        prompt: speakerSavePrompt,
                        onSavePlain: {
                            onConfirmSpeakerTaggedSRTSave(false)
                        },
                        onSaveSpeakerColors: {
                            onConfirmSpeakerTaggedSRTSave(true)
                        },
                        onCancel: onCancelSpeakerTaggedSRTSave
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let repairPrompt = subtitleImportRepairPrompt {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onCancelSubtitleImportRepair)

                    SubtitleImportRepairPopupView(
                        prompt: repairPrompt,
                        onConfirm: onConfirmSubtitleImportRepair
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let av1TranscodingPrompt {
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onCancelAV1Transcoding)

                    AV1TranscodingPromptPopupView(
                        codecName: av1TranscodingPrompt.sourceCodec.displayName,
                        onConfirm: onConfirmAV1Transcoding,
                        onCancel: onCancelAV1Transcoding
                    )
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if isAV1TranscodingInProgress {
                let visibleProgress = min(max(av1TranscodingProgress, 0.0), 1.0)
                ZStack {
                    editorInterfaceSettings.palette.overlayScrim
                        .contentShape(Rectangle())

                    VStack(spacing: 20) {
                        ProgressView(value: visibleProgress, total: 1.0)
                            .progressViewStyle(.linear)
                            .tint(editorInterfaceSettings.palette.accentPrimary)
                            .frame(width: 260)

                        Text(
                            appUILocalization.text(
                                "Converting video to H.265 (HEVC)... {percent}%",
                                replacements: [
                                    "{percent}": "\(Int(visibleProgress * 100))"
                                ]
                            )
                        )
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        Button(action: onCancelAV1TranscodingActive) {
                            Text(
                                appUILocalization.text(
                                    AppUIStrings.subtitleStyleCancelTitle
                                )
                            )
                                .font(.system(
                                    size: TaptionTypographyMetrics.buttonFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                                .padding(.horizontal, 20)
                                .padding(.vertical, TaptionDesignMetrics.snugSpacing)
                                .background(editorInterfaceSettings.palette.subtleControlFill)
                                .taptionSoftControlChrome(
                                    border: editorInterfaceSettings.palette.cardBorder
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(30)
                    .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        })
    }
}

@MainActor
final class EditorOutsideDismissInputRelay {
    var onDismiss: (() -> Void)?
    private var touchState = SubtitleOutsideDismissTouchState()

    init(onDismiss: (() -> Void)? = nil) {
        self.onDismiss = onDismiss
    }

    @discardableResult
    func touchBegan() -> Bool {
        guard touchState.begin() else { return false }
        onDismiss?()
        return true
    }

    func touchEnded() {
        touchState.end()
    }
}

private struct EditorOutsideDismissHitSurface: UIViewRepresentable {
    let regions: [CGRect]
    let onDismiss: () -> Void

    func makeUIView(context: Context) -> HitView {
        let view = HitView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ uiView: HitView, context: Context) {
        uiView.regions = regions
        uiView.onDismiss = onDismiss
    }

    final class HitView: UIView {
        var regions: [CGRect] = []
        private let inputRelay = EditorOutsideDismissInputRelay()

        var onDismiss: (() -> Void)? {
            get { inputRelay.onDismiss }
            set { inputRelay.onDismiss = newValue }
        }

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard super.point(inside: point, with: event) else { return false }
            return regions.contains { $0.contains(point) }
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            // Publish the dismissal before UIKit superclass bookkeeping. This
            // is the owning callback's first mutation and keeps the split
            // outside-contact path inside the 240 Hz synchronous work budget.
            inputRelay.touchBegan()
            super.touchesBegan(touches, with: event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            inputRelay.touchEnded()
            super.touchesEnded(touches, with: event)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            inputRelay.touchEnded()
            super.touchesCancelled(touches, with: event)
        }
    }
}
