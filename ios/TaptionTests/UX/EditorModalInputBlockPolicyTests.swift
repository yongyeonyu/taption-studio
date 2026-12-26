import Testing
@testable import Taption

/// DMGREP1130: the subtitle damage repair popup sits above the video stage,
/// whose window recognizers take any touch in the stage rect unless the
/// editor input is blocked. Its buttons only work while it blocks.
@MainActor
struct EditorModalInputBlockPolicyTests {
    @Test
    func subtitleDamageRepairPromptBlocksEditorInput() {
        var inputs = EditorModalInputBlockPolicy.Inputs()
        #expect(!EditorModalInputBlockPolicy.isBlocked(inputs))
        inputs.hasSubtitleDamageRepairPrompt = true
        #expect(EditorModalInputBlockPolicy.isBlocked(inputs))
    }

    @Test
    func chapterMarkerMemoPopupBlocksEditorInput() {
        var inputs = EditorModalInputBlockPolicy.Inputs()
        #expect(!EditorModalInputBlockPolicy.isBlocked(inputs))
        inputs.hasChapterMarkerMemoPopup = true
        #expect(EditorModalInputBlockPolicy.isBlocked(inputs))
    }

    @Test
    func videoStageInputDisablesForChapterListAndEveryCanvasPopup() {
        let idle = EditorModalInputBlockPolicy.VideoStageInputs()
        #expect(EditorModalInputBlockPolicy.isVideoStageInputEnabled(idle))

        let each: [WritableKeyPath<EditorModalInputBlockPolicy.VideoStageInputs, Bool>] = [
            \.isAppModalInputBlocked,
            \.isWritingOnTrackpad,
            \.isEditorSettingsPopupPresented,
            \.isSubtitleStylePopupPresented,
            \.isWhisperRecognitionPopupPresented,
            \.isChapterNavigationListPresented,
            \.hasTimelineMarkerMemoPopup,
            \.hasPlayheadKnobActionPopup,
            \.isProjectMenuPopupPresented,
            \.isSubtitleStyleExportPopupPresented,
            \.isPhoneMoreMenuPopupPresented,
            \.hasVideoFrameJumpDraft,
            \.isVideoInfoPopupPresented,
            \.hasSubtitleTimeEditDraft,
            \.hasSubtitleSpeakerSavePrompt,
            \.hasSubtitleImportRepairPrompt,
            \.hasAV1TranscodingPrompt,
            \.isSubtitleVideoExportInProgress,
            \.isAV1TranscodingInProgress
        ]
        for keyPath in each {
            var inputs = EditorModalInputBlockPolicy.VideoStageInputs()
            inputs[keyPath: keyPath] = true
            #expect(!EditorModalInputBlockPolicy.isVideoStageInputEnabled(inputs))
        }
    }

    @Test
    func existingBlockersStillBlockOnTheirOwn() {
        let each: [WritableKeyPath<EditorModalInputBlockPolicy.Inputs, Bool>] = [
            \.isHelpPresented,
            \.hasSRTDocumentPreview,
            \.isQueueImportMenuPresented,
            \.isQueueSourceMenuPresented,
            \.isQueueOutputMenuPresented,
            \.isPickingQueueOutputFolder,
            \.hasChapterMarkerMemoPopup
        ]
        for keyPath in each {
            var inputs = EditorModalInputBlockPolicy.Inputs()
            inputs[keyPath: keyPath] = true
            #expect(EditorModalInputBlockPolicy.isBlocked(inputs))
        }
    }

    /// The repair path the popup's button calls: an excessive overlap like the
    /// one in the owner's project must actually be repaired and close the
    /// popup in one undo step.
    @Test
    func repairButtonClearsThePromptAndFixesAnExcessiveOverlap() throws {
        let model = ContentViewModel(previewMode: true)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "A"),
            SubtitleSegment(index: 2, start: 1.0, end: 4.0, text: "B"),
            SubtitleSegment(index: 3, start: 4.0, end: 6.0, text: "C")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: model.subtitles, fps: 30)
        try #require(!report.repairableFindings.isEmpty)
        let prompt = SubtitleDamageRepairPromptState(projectKey: "test", report: report)
        model.subtitleDamageRepairPrompt = prompt

        model.confirmSubtitleDamageRepair(prompt)

        #expect(model.subtitleDamageRepairPrompt == nil)
        let after = SubtitleDamageScanPolicy.scan(segments: model.subtitles, fps: 30)
        #expect(after.findings.count < report.findings.count)
    }
}
