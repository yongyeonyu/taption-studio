import Foundation

/// DMGREP1130: which root-level surfaces block the editor's own input while
/// they are on screen.
///
/// The video stage's tap and pan recognizers sit on the window, so they see
/// every touch inside the stage rect, including a touch on a popup drawn
/// above it, and cancel that touch. A popup that covers the stage must be
/// listed here, or its buttons cannot be pressed where it overlaps the video.
/// Owner report 2026-11-30: 자막 손상 감지 popup, 복구 did nothing and the
/// popup would not close; each tap toggled playback instead.
nonisolated enum EditorModalInputBlockPolicy {
    struct Inputs: Equatable, Sendable {
        var isHelpPresented = false
        var hasSRTDocumentPreview = false
        var isQueueImportMenuPresented = false
        var isQueueSourceMenuPresented = false
        var isQueueOutputMenuPresented = false
        var isPickingQueueOutputFolder = false
        var hasSubtitleDamageRepairPrompt = false
        var hasChapterMarkerMemoPopup = false
    }

    struct VideoStageInputs: Equatable, Sendable {
        var isAppModalInputBlocked = false
        var isWritingOnTrackpad = false
        var isEditorSettingsPopupPresented = false
        var isSubtitleStylePopupPresented = false
        var isWhisperRecognitionPopupPresented = false
        var isChapterNavigationListPresented = false
        var hasTimelineMarkerMemoPopup = false
        var hasPlayheadKnobActionPopup = false
        var isProjectMenuPopupPresented = false
        var isSubtitleStyleExportPopupPresented = false
        var isPhoneMoreMenuPopupPresented = false
        var hasVideoFrameJumpDraft = false
        var isVideoInfoPopupPresented = false
        var hasSubtitleTimeEditDraft = false
        var hasSubtitleSpeakerSavePrompt = false
        var hasSubtitleImportRepairPrompt = false
        var hasAV1TranscodingPrompt = false
        var isSubtitleVideoExportInProgress = false
        var isAV1TranscodingInProgress = false
    }

    /// Negative-check switch: false restores the pre-fix list.
    static let blocksForSubtitleDamageRepairPrompt = true

    static func isBlocked(_ inputs: Inputs) -> Bool {
        inputs.isHelpPresented
            || inputs.hasSRTDocumentPreview
            || inputs.isQueueImportMenuPresented
            || inputs.isQueueSourceMenuPresented
            || inputs.isQueueOutputMenuPresented
            || inputs.isPickingQueueOutputFolder
            || (blocksForSubtitleDamageRepairPrompt && inputs.hasSubtitleDamageRepairPrompt)
            || inputs.hasChapterMarkerMemoPopup
    }

    /// CHPBLK1226: window-level video-stage recognizers steal taps from any
    /// popup drawn over the stage unless the stage disables input while that
    /// popup is presented.
    static func isVideoStageInputEnabled(_ inputs: VideoStageInputs) -> Bool {
        !(inputs.isAppModalInputBlocked
            || inputs.isWritingOnTrackpad
            || inputs.isEditorSettingsPopupPresented
            || inputs.isSubtitleStylePopupPresented
            || inputs.isWhisperRecognitionPopupPresented
            || inputs.isChapterNavigationListPresented
            || inputs.hasTimelineMarkerMemoPopup
            || inputs.hasPlayheadKnobActionPopup
            || inputs.isProjectMenuPopupPresented
            || inputs.isSubtitleStyleExportPopupPresented
            || inputs.isPhoneMoreMenuPopupPresented
            || inputs.hasVideoFrameJumpDraft
            || inputs.isVideoInfoPopupPresented
            || inputs.hasSubtitleTimeEditDraft
            || inputs.hasSubtitleSpeakerSavePrompt
            || inputs.hasSubtitleImportRepairPrompt
            || inputs.hasAV1TranscodingPrompt
            || inputs.isSubtitleVideoExportInProgress
            || inputs.isAV1TranscodingInProgress)
    }
}
