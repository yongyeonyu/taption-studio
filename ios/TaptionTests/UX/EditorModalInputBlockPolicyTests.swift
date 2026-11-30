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
    func existingBlockersStillBlockOnTheirOwn() {
        let each: [WritableKeyPath<EditorModalInputBlockPolicy.Inputs, Bool>] = [
            \.isHelpPresented,
            \.hasSRTDocumentPreview,
            \.isQueueImportMenuPresented,
            \.isQueueSourceMenuPresented,
            \.isQueueOutputMenuPresented,
            \.isPickingQueueOutputFolder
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
