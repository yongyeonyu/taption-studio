import Foundation
import Testing

/// App-wide regression pins for the owner contract that a user-visible input
/// mutation is published before its owning main-actor callback returns.
struct EditorInputCallbackVisibilityContractTests {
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

    @Test func lowZoomEditEntryDoesNotScheduleASecondToggle() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(source: String)",
            to: "func dismissActiveSubtitleEditor()"
        )

        #expect(body.contains("timelineZoomState.setVisibleDuration("))
        #expect(body.contains("guard allowsSubtitleTimelineEditingAtCurrentZoom else"))
        #expect(!body.contains("DispatchQueue.main.asyncAfter"))
        #expect(!body.contains("handleEditModeTogglePressed(source: source)"))
    }

    @Test func pencilEntryUsesTheCanonicalEditingScene() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed(source: String)",
            to: "func dismissActiveSubtitleEditor()"
        )

        // A detached or stale text-input registration is not an editing
        // session. Letting it override `editorInputScene` consumes the first
        // pencil tap as a no-op exit and makes edit mode appear unreachable.
        #expect(body.contains("let pencilAction = editorInputScene.pencilAction"))
        #expect(!body.contains("isEditingOrRetainingKeyboard(editorUIMode: nil)"))
        #expect(!body.contains("hasLiveEditingContext"))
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

        #expect(publishBody.contains("editorMode = editorMode"))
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

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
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
