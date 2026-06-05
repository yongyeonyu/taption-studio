import SwiftUI

extension EditorCanvasView {
    func requestVoiceInputBoundaryPanel() {
        switch VoiceInputMenuContextResolver.boundaryButtonAction(
            isVoiceScriptModeActive: voiceScriptState.isActive,
            hasActiveSpeechSession: voiceInputSpeechSessionState != nil,
            isPremiumActive: isPremiumActive,
            directTargetSegmentID: directVoiceInputTargetSegmentID
        ) {
        case .exitCurrentMode:
            cancelVoiceInputPanels()
            onStopVoiceScriptAuthoring()
            return
        case .presentPremiumPrompt:
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        case .startDirectInput(let targetSegmentID):
            beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
            return
        case .noTarget:
            return
        }
    }

    func beginDirectVoiceInputMode() {
        guard let targetSegmentID = directVoiceInputTargetSegmentID else { return }
        beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
    }

    func beginDirectVoiceInputMode(targetSegmentID: UUID) {
        prepareDirectVoiceInputEntry()
        onSelectSubtitle(targetSegmentID)
        onStartVoiceScriptAuthoring()
        onPresentVoiceInputSpeechSession(targetSegmentID)
    }

    func prepareDirectVoiceInputEntry() {
        resetVoiceInputEntryChrome()
        pendingSubtitleTimeEditDraft = nil
        voiceInputBoundaryStartFrame = nil
        isVoiceInputPanelPresented = false
        isSubtitleEditorTextFocused = false
        isTimelineSubtitleTextFocused = false
        editingTimelineSubtitleID = nil
        editingSubtitleEditorID = nil
        onCancelVoiceInputLiveVADSession()
        onCancelVoiceInputSpeechSession()
        onPausePlaybackForTimelineInteraction()
    }

    func openVideoFromVoicePanel() {
        cancelVoiceInputPanels()
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        pendingVideoFrameJumpDraft = nil
        onOpenVideo()
    }

    func markVoiceInputBoundaryStart() {
        guard isVideoLoaded, videoState.totalFrames > 0 else { return }
        voiceInputBoundaryStartFrame = voiceInputBoundaryDraft.currentFrame
        isVoiceInputPanelPresented = true
    }

    func cancelVoiceInputBoundaryPanel() {
        voiceInputBoundaryStartFrame = nil
        isVoiceInputPanelPresented = false
    }

    func cancelVoiceInputPanels() {
        cancelVoiceInputBoundaryPanel()
        onCancelVoiceInputSpeechSession()
        onCancelVoiceInputLiveVADSession()
        onStopVoiceScriptAuthoring()
    }

    func createTemporaryVoiceInputSegment() {
        guard let candidateRange = voiceInputBoundaryDraft.candidateRange,
              !voiceInputRangeOverlapsExistingSubtitle else {
            return
        }
        if onCreateTemporaryVoiceInputSegment(candidateRange.lowerBound, candidateRange.upperBound) {
            cancelVoiceInputBoundaryPanel()
        }
    }

    func startVoiceScriptAuthoringFromVoicePanel() {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        guard timelineSubtitles.contains(where: { !$0.isGap }) else { return }
        cancelVoiceInputPanels()
        resetVoiceInputEntryChrome()
        onStartVoiceScriptAuthoring()
    }

    func resetVoiceInputEntryChrome() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isVideoInfoPopupPresented = false
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        activeSubtitleSelectionMove = nil
    }

    func presentVoiceInputLiveVADPanel() {
        guard isPremiumActive else {
            presentPremiumFeaturePrompt(.speechRecognition)
            return
        }
        guard isVideoLoaded, videoState.totalFrames > 0 else { return }
        cancelVoiceInputBoundaryPanel()
        onCancelVoiceInputSpeechSession()
        onPresentVoiceInputLiveVADSession()
    }

    func requestForcedVoiceInputPanelIfNeeded() {
        guard voiceInputPresentationState.shouldPresentForcedBoundaryPanel else {
            return
        }
        didRequestForcedVoiceInputPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            isVoiceInputPanelPresented = true
        }
    }

    func requestForcedVoiceInputSpeechPanelIfNeeded() {
        guard let targetSegmentID = voiceInputPresentationState.forcedSpeechTargetID else {
            return
        }
        didRequestForcedVoiceInputSpeechPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onPresentVoiceInputSpeechSession(targetSegmentID)
        }
    }

    func requestForcedVoiceInputLiveVADPanelIfNeeded() {
        guard voiceInputPresentationState.shouldPresentForcedLiveVADPanel else {
            return
        }
        didRequestForcedVoiceInputLiveVADPanel = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            onPresentVoiceInputLiveVADSession()
        }
    }
}
