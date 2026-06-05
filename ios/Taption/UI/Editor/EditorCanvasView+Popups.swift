import SwiftUI

extension EditorCanvasView {
    func requestForcedPopupFixturesIfNeeded() {
        requestForcedTimelineInlineEditIfNeeded()
        requestForcedSubtitleEditorInlineEditIfNeeded()
        requestForcedSubtitleSplitPopupIfNeeded()
        requestForcedSilencePlayheadAddPopupIfNeeded()
        requestForcedSubtitleMergePopupIfNeeded()
        requestForcedSegmentLongPressMergePopupIfNeeded()
        requestForcedSegmentSelectionPopupIfNeeded()
        requestForcedSubtitleStylePopupIfNeeded()
        requestForcedEditorSettingsPopupIfNeeded()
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
                if isVoiceInputPanelVisible {
                    outsideRectDismissOverlay(
                        excludedRect: subtitleSegmentsWidgetFrame,
                        action: cancelVoiceInputPanels
                    )
                }
            }
        }
    }

    func outsideRectDismissOverlay(
        excludedRect: CGRect,
        action: @escaping () -> Void
    ) -> some View {
        Color.black.opacity(0.001)
            .contentShape(
                EditorCanvasOutsideRectDismissShape(excludedRect: excludedRect),
                eoFill: true
            )
            .onTapGesture(perform: action)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }

    func presentPremiumFeaturePrompt(_ feature: PremiumFeature) {
        premiumFeaturePrompt = feature
    }

    func dismissPremiumFeaturePrompt() {
        if premiumFeaturePrompt != nil {
            premiumFeaturePrompt = nil
        } else {
            onDismissExternalPremiumFeaturePrompt()
        }
    }

    func requestSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(proposal.draggedSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = proposal
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
    }

    func requestSubtitleSelectionAction(_ selection: SubtitleSegmentSelectionActionState) {
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onCancelSubtitleBoundaryDrag()
        onSelectSubtitle(selection.anchorSegmentID)
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingVideoFrameJumpDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingSubtitleSelectionAction = selection
        activeSubtitleSelectionMove = nil
    }

    func requestSilencePlayheadAdd(silence: SubtitleSegment, playheadFrame: Int) {
        guard silence.isGap else { return }
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        timelineSelectionFocusToken = nil
        pendingSubtitleSplitDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = nil
        pendingSilencePlayheadAddDraft = SilencePlayheadAddDraftState(
            silenceSegment: silence,
            playheadFrame: playheadFrame,
            fps: videoState.normalizedFPS
        )
    }

    func requestForcedTimelineInlineEditIfNeeded() {
        guard KeyboardConfig.shared.forceTimelineInlineEdit,
              editingTimelineSubtitleID == nil,
              let segmentID = timelineSubtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginTimelineSubtitleTextEditing(segmentID)
        }
    }

    func requestForcedSubtitleEditorInlineEditIfNeeded() {
        guard KeyboardConfig.shared.forceSubtitleEditorInlineEdit,
              editingSubtitleEditorID == nil,
              let segmentID = editorSubtitles.first(where: { !$0.isGap })?.id else {
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            beginSubtitleEditorTextEditing(segmentID)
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

    func requestForcedSegmentLongPressMergePopupIfNeeded() {
        guard KeyboardConfig.shared.forceSegmentLongPressMergePopup,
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

    func requestVideoFrameJump() {
        guard videoState.totalFrames > 0 else { return }
        onPausePlaybackForTimelineInteraction()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        pendingVideoFrameJumpDraft = VideoFrameJumpDraftState(
            currentFrame: videoState.currentFrame,
            totalFrames: videoState.totalFrames,
            fps: videoState.normalizedFPS
        )
    }

    func requestVideoInfo() {
        guard isVideoLoaded else { return }
        onOpenVideoInfo()
        cancelVoiceInputPanels()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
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
        guard KeyboardConfig.shared.forceEditorSettingsPopup,
              !didRequestForcedEditorSettingsPopup,
              !isEditorSettingsPopupPresented else {
            return
        }
        didRequestForcedEditorSettingsPopup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            isEditorSettingsPopupPresented = true
        }
    }
}
