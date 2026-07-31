import Foundation
import Testing
@testable import Taption

/// Owner (2026-07-29), two keyboard-lifecycle contracts:
///
/// 1. "연필이나 키보드 숨기기 누르면 편집모드 종료다" — ONLY the pencil/F2 re-tap
///    and the software keyboard's hide key end edit mode and drop the software
///    keyboard. Every other exit (Return commit, dismiss touch, row transfer)
///    keeps the keyboard up so the next subtitle can be edited without a
///    re-tap.
/// 2. "소프트키보드 → 외장키보드 연결시 키보드 사라지고 일반모드에서 편집이
///    되야함" — a hardware-keyboard connect removes the software keyboard
///    without ending the editing session.
///
/// `EditorInputScenePolicyTests` pins the pure policy. This file pins the
/// call sites, because contract 1's outcome is decided by an explicit
/// `keepsSoftwareKeyboardOverride` at the call site, not by the policy alone —
/// fixing only the policy leaves behaviour unchanged.
struct EditorKeyboardExitContractSourceTests {
    // MARK: - Contract 1

    /// Direction A (keyboard MUST drop): the pencil/F2 re-tap is the terminal
    /// exit. It latches the explicit-hide request and forces
    /// `keepsSoftwareKeyboardOverride: false`, which is also the only override
    /// allowed anywhere in the edit-mode file.
    @Test func pencilExitIsTheOnlyOverrideThatDropsTheSoftwareKeyboard() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let toggleBody = try sourceSlice(
            source,
            from: "func handleEditModeTogglePressed",
            to: "case .enterEditing:"
        )
        #expect(toggleBody.contains("beginExplicitKeyboardHideRequest(for: targetID)"))
        #expect(toggleBody.contains("cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()"))
        #expect(toggleBody.contains("keepsSoftwareKeyboardOverride: false"))

        // Exactly one `false` override in the whole file, and it is the
        // pencil's. A new `false` at any other exit would silently reintroduce
        // the "keyboard drops after one subtitle" defect.
        #expect(
            source.components(separatedBy: "keepsSoftwareKeyboardOverride: false").count == 2
        )
    }

    /// Direction B (keyboard MUST stay): the convenience entry point resolves
    /// through the scene, and the keep branch hands first responder to the
    /// retention field before the session teardown. Fail-closed: a failed
    /// claim falls back to the honest full release.
    @Test func sceneResolvedExitRetainsTheSoftwareKeyboardThroughTheRetentionHold() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let convenienceBody = try sourceSlice(
            source,
            from: "func commitAndExitSubtitleEditing(source: String) {",
            to: "func commitAndExitSubtitleEditing(\n        source:"
        )
        #expect(convenienceBody.contains("keepsSoftwareKeyboardOverride: nil"))

        let exitBody = try sourceSlice(
            source,
            from: "func commitAndExitSubtitleEditing(\n        source:",
            to: "func handleEditModeTogglePressed"
        )
        #expect(exitBody.contains("?? editorInputScene.exitKeepsSoftwareKeyboard"))
        // The explicit-hide latch is reached only on a non-keeping exit.
        #expect(exitBody.contains("if !keepsKeyboard,"))
        #expect(exitBody.contains("if keepsKeyboard,"))
        #expect(exitBody.contains("beginEditExitKeyboardRetentionHold()"))
        #expect(exitBody.contains("dismissActiveSubtitleEditor(keepsSoftwareKeyboard: true)"))
        // Fallback when the retention claim fails.
        #expect(exitBody.contains("dismissActiveSubtitleEditor()"))
    }

    /// Direction B, call sites: the Return commit and the dismiss touch must
    /// resolve through the scene. Neither surface may pass an override.
    @Test func returnCommitAndDismissTouchCallSitesCarryNoKeyboardOverride() throws {
        let panelSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let timelineSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )
        #expect(panelSource.contains(
            #"commitAndExitSubtitleEditing(source: "return_key_subtitle_editor")"#
        ))
        #expect(panelSource.contains(
            #"commitAndExitSubtitleEditing(source: "editing_dismiss_touch")"#
        ))
        #expect(timelineSource.contains(
            #"commitAndExitSubtitleEditing(source: "editing_dismiss_touch")"#
        ))
        #expect(timelineSource.contains(
            "commitAndExitSubtitleEditing(source: route.returnCommitSource)"
        ))
        for source in [panelSource, timelineSource] {
            #expect(!source.contains("keepsSoftwareKeyboardOverride"))
        }
    }

    /// Direction A (keyboard MUST drop): the software keyboard's hide key is
    /// the second terminal exit. It commits pending text and explicitly
    /// overrides retention so the keyboard and edit mode end together.
    @Test func softwareKeyboardHideKeyCommitsAndEndsEditing() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try sourceSlice(
            source,
            from: "func handleSoftwareKeyboardDismissRequestedFromResponder(source: String) {",
            to: "func handleKeyboardEscapePressed()"
        )
        #expect(body.contains("beginExplicitKeyboardHideRequest(for: targetID)"))
        #expect(body.contains("cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide()"))
        #expect(body.contains("keyboardHeight = 0"))
        #expect(body.contains("commitAndExitSubtitleEditing("))
        #expect(body.contains("keepsSoftwareKeyboardOverride: false"))
        #expect(!body.contains("keepsSoftwareKeyboardOverride: true"))
    }

    /// UIKit's did-hide notification is the terminal fallback for the same
    /// owner action. Stale retention/focus bookkeeping must not leave the
    /// editor in timeline-edit mode after the keyboard is visibly gone.
    @Test func softwareKeyboardDidHideCommitsAndReturnsToNormalMode() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let body = try sourceSlice(
            source,
            from: "private func finalizeKeyboardDismissIfNeeded()",
            to: "func handleTabPressed(source: String)"
        )

        #expect(body.contains("shouldFinalizeEditingOnSoftwareKeyboardDidHide"))
        #expect(body.contains(#"source: "software_keyboard_did_hide""#))
        #expect(body.contains("keepsSoftwareKeyboardOverride: false"))
        #expect(!body.contains("dismissActiveSubtitleEditor()"))
    }

    /// The on-screen Return key is NOT a commit-and-exit: it reaches the
    /// delegate as a plain newline and keeps editing the same subtitle. Pinned
    /// because contract 1 depends on it — if this ever became a terminal exit
    /// it would have to keep the keyboard too.
    @Test func onScreenReturnStaysInsideTheSameSubtitleEdit() throws {
        let delegateSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        #expect(delegateSource.contains(
            "// The on-screen Return key arrives here as a plain newline."
        ))
        #expect(delegateSource.contains("SubtitleMultilineTextPolicy.canReplace"))

        // The commit-and-exit callback has exactly one invocation, and it sits
        // on the hardware key-command path only.
        let textViewSource = try sourceFile("Taption/UI/Release/SubtitleMultilineUITextView.swift")
        #expect(textViewSource.components(separatedBy: "onReturnWithoutShift?()").count == 2)
        let commandBody = try sourceSlice(
            textViewSource,
            from: "private func handleHardwareTextCommand(",
            to: "func publishHardwareKeyboardActivity(source: String) {"
        )
        #expect(commandBody.contains("onReturnWithoutShift?()"))
    }

    // MARK: - Contract 2

    /// A hardware-keyboard connect flips only the keyboard axis: the software
    /// keyboard is suppressed (empty input view + zero height + the edit-exit
    /// retention hold released) while the editing session survives, so editing
    /// continues in normal (non-lifted) layout.
    @Test func hardwareKeyboardConnectDropsTheSoftwareKeyboardWithoutEndingEditing() throws {
        let keyboardSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let body = try sourceSlice(
            keyboardSource,
            from: "func recordHardwareKeyboardActivity(source: String) {",
            to: "/// Unconditional upstream release for the hardware-keyboard presumption."
        )
        // Software keyboard goes away.
        #expect(body.contains("isHardwareKeyboardConnected = true"))
        #expect(body.contains("keyboardHeight = 0"))
        #expect(body.contains("endEditExitKeyboardRetentionHoldForHardwareKeyboard()"))
        // Editing continues — no session teardown on this path.
        #expect(!body.contains("dismissActiveSubtitleEditor"))
        #expect(!body.contains("editorMode = .normal"))
        #expect(!body.contains("commitAndExitSubtitleEditing"))

        // The connect notification is observed at all.
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        #expect(canvasSource.contains("NSNotification.Name.GCKeyboardDidConnect"))
        #expect(canvasSource.contains(#"onActivity("gc_keyboard_connected")"#))
        // ... and drives the empty-input-view suppression for every editor text input.
        #expect(canvasSource.contains(
            "\\.suppressesSoftwareKeyboardForHardwareKeyboard,\n            isHardwareKeyboardConnected"
        ))
    }

    /// The suppression swap must keep first responder — that is what lets
    /// editing continue while the software keyboard disappears. Both responder
    /// classes (subtitle text view and retention field) reload input views
    /// in place instead of resigning.
    @Test func softwareKeyboardSuppressionSwapsInputViewWithoutResigning() throws {
        for path in [
            "Taption/UI/Release/SubtitleMultilineUITextView.swift",
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        ] {
            let source = try sourceFile(path)
            let body = try sourceSlice(
                source,
                from: "var suppressesSoftwareKeyboard = false {",
                to: "private let softwareKeyboardSuppressionView"
            )
            #expect(body.contains("if isFirstResponder {"))
            #expect(body.contains("reloadInputViews()"))
            #expect(!body.contains("resignFirstResponder"))
            #expect(source.contains(
                "return suppressesSoftwareKeyboard ? softwareKeyboardSuppressionView : super.inputView"
            ))
        }
    }

    /// With a hardware keyboard attached there is no software keyboard to hold
    /// layout space for, so the synthetic retention lift stands down. This is
    /// the "일반모드에서 편집" half of contract 2.
    @Test func hardwareKeyboardRemovesTheSyntheticKeyboardLift() {
        #expect(
            KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: 0,
                isHardwareKeyboardActive: true
            ) == 0
        )
        #expect(
            KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: 320,
                isHardwareKeyboardActive: true
            ) == 0
        )
        #expect(
            KeyboardNavigationOverlayPolicy.retainedSoftwareKeyboardHeight(
                current: 0,
                isHardwareKeyboardActive: false
            ) == KeyboardNavigationOverlayPolicy.simulatedKeyboardHeight
        )
    }

    // MARK: - Contract 1 follow-up: row tap moves the caret, never restarts

    /// Owner (2026-07-29): "탭한 행으로 커서가 옮긴다". A tap on another row
    /// must reach the retarget entry (`onBeginTextEditing`), never the
    /// end-and-restart path (`onDismissEditingTouch`), and both tap surfaces
    /// must feed the retained-keyboard term so the retarget also works while
    /// only the edit-exit hold keeps the keyboard up.
    @Test func rowTapRetargetsEditingInsteadOfEndingTheSession() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")

        let chromeBody = try sourceSlice(
            source,
            from: "func selectRowIfDisplayMode()",
            to: "func handleSubtitleTextTap"
        )
        let textBody = try sourceSlice(
            source,
            from: "func handleSubtitleTextTap",
            to: "func applyTapIntent"
        )
        for body in [chromeBody, textBody] {
            #expect(body.contains("hasActiveEditingSession: hasAnyActiveEditingSession"))
            #expect(body.contains("hasRetainedSoftwareKeyboardFromEditing"))
        }
        #expect(source.contains(
            "keyboardNavigationController.isEditExitKeyboardRetentionHoldActive"
        ))

        // The retarget branch must not dismiss. `dismissActiveEditingIfNeeded`
        // stays on the `.select` branch only (gap rows), so exactly one
        // occurrence may appear in this slice.
        let applyBody = try sourceSlice(
            source,
            from: "func applyTapIntent(",
            to: "func dismissActiveEditingIfNeeded()"
        )
        #expect(applyBody.contains("onBeginTextEditing(segment.id)"))
        #expect(applyBody.components(separatedBy: "dismissActiveEditingIfNeeded()").count == 2)

        // The retarget reuses the keyboard-preserving transfer handoff.
        let keyboardSource = try sourceFile("Taption/UI/Release/EditorCanvasView+Keyboard.swift")
        let transferBody = try sourceSlice(
            keyboardSource,
            from: "func prepareTextEditingTransferIfNeeded(",
            to: "func handleSelectedSubtitleIDChange"
        )
        #expect(transferBody.contains("hasRetainedSoftwareKeyboardFromEditing:"))
        #expect(transferBody.contains("isEditExitKeyboardRetentionHoldActive"))
    }

    /// The outgoing row's text must be saved when the caret leaves it, and each
    /// commit must be keyed to that row's own segment so undo stays per row.
    @Test func leavingARowCommitsThatRowsTextAsItsOwnUndoUnit() throws {
        let source = try sourceFile("Taption/UI/Release/SubtitleEditorRowView.swift")
        // Focus loss (the transfer path) and row teardown both flush.
        #expect(source.contains("if !focused {\n                flushPendingTextCommit()\n            }"))
        #expect(source.contains(".onDisappear {\n            flushPendingTextCommit()\n        }"))

        let flushBody = try sourceSlice(
            source,
            from: "func flushPendingTextCommit()",
            to: "var isEditingText: Bool"
        )
        #expect(flushBody.contains("onEditText(segment.id, draftText)"))
        let scheduleBody = try sourceSlice(
            source,
            from: "func scheduleTextCommit(",
            to: "func flushPendingTextCommit()"
        )
        #expect(scheduleBody.contains("onEditText(segment.id, newValue)"))

        // One model call registers one history entry, so per-row commits stay
        // separate undo units.
        let modelSource = try sourceFile(
            "Taption/UI/Release/ContentViewModel+SubtitleSegmentEdit.swift"
        )
        let updateBody = try sourceSlice(
            modelSource,
            from: "func updateSubtitleText(for segmentID: UUID, to newText: String) {",
            to: "\n    func "
        )
        #expect(updateBody.contains("registerSubtitleEdit("))
    }

    // MARK: - Helpers

    private func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: sourceURL, encoding: .utf8)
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
}
