import SwiftUI

extension EditorCanvasView {
    func beginDirectVoiceInputMode() {
        guard let targetSegmentID = directVoiceInputTargetSegmentID else { return }
        beginDirectVoiceInputMode(targetSegmentID: targetSegmentID)
    }

    func beginDirectVoiceInputMode(targetSegmentID: UUID) {
        prepareDirectVoiceInputEntry()
        onSelectSubtitle(targetSegmentID)
        onStartVoiceScriptAuthoring()
        onPresentVoiceInputSpeechSession(targetSegmentID)
        editorCanvasActions.onStartVoiceInputSpeechSession()
    }

    func prepareDirectVoiceInputEntry() {
        resetVoiceInputEntryChrome()
        pendingSubtitleTimeEditDraft = nil
        voiceInputBoundaryStartFrame = nil
        isVoiceInputPanelPresented = false
        if !editorMode.isEditing {
            editorModeTransitionStore.updateNormalSelection(selectedSubtitleID)
        }
        onCancelVoiceInputLiveVADSession()
        onCancelVoiceInputSpeechSession()
        onPausePlaybackForTimelineInteraction()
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

    func resetVoiceInputEntryChrome() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingVideoFrameJumpDraft = nil
        isVideoInfoPopupPresented = false
        isSubtitleStylePopupPresented = false
        isEditorSettingsPopupPresented = false
        isWhisperRecognitionPopupPresented = false
        activeSubtitleSelectionMove = nil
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
