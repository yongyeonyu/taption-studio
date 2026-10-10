import Foundation
import Testing
import UIKit
@testable import Taption

/// Structural proof of the explicit user intents that end subtitle edit mode.
struct EditorKeyboardExitContractSourceTests {
    @Test func terminalExitTriggerIncludesHardwareReturn() throws {
        let source = try sourceFile(
            "Taption/UI/Release/Mode/EditorMode.swift"
        )
        let enumBody = try sourceSlice(
            source,
            from: "enum SubtitleEditingTerminalExitTrigger",
            to: "public struct EditorEditingSession"
        )

        #expect(enumBody.contains(#"case pencilToggle = "pencil_toggle""#))
        #expect(enumBody.contains(#"case softwareKeyboardHide = "software_keyboard_hide""#))
        #expect(enumBody.contains(#"case hardwareReturn = "hardware_return""#))
        #expect(enumBody.components(separatedBy: "case ").count == 4)
    }

    @Test func terminalWriterIsPrivateAndCalledOnlyByTypedOwner() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let ownerBody = try sourceSlice(
            source,
            from: "func commitAndExitSubtitleEditing(",
            to: "func handlePencilEditModeButtonPressed("
        )
        #expect(ownerBody.contains("transitionSubtitleEditingToNormal(trigger: trigger, source: source)"))
        #expect(source.contains("private func transitionSubtitleEditingToNormal("))
        #expect(source.components(separatedBy: "transitionSubtitleEditingToNormal(").count == 3)
    }

    @Test func productionTerminalCallersStayWithinKnownOwners() throws {
        let editSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let keyboardSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
        )
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")

        // Declaration + pencil invocation.
        #expect(editSource.components(separatedBy: "commitAndExitSubtitleEditing(").count == 3)
        #expect(editSource.contains("trigger: .pencilToggle"))
        // Responder-origin software hide invocation only.
        #expect(keyboardSource.components(separatedBy: "commitAndExitSubtitleEditing(").count == 2)
        let responderBody = try sourceSlice(
            keyboardSource,
            from: "func handleSoftwareKeyboardDismissRequestedFromResponder(",
            to: "func handleKeyboardEscapePressed()"
        )
        #expect(responderBody.contains("trigger: .softwareKeyboardHide"))
        #expect(responderBody.contains("token: SoftwareKeyboardHideIntentToken"))
        #expect(!responderBody.contains("shouldClassifyBlockedResignAsUserKeyboardDismiss"))
        // The existing queue document lock also forces a keyboard-hide exit.
        // Keep that gate explicit rather than treating it as a keyboard event.
        #expect(canvasSource.components(separatedBy: "commitAndExitSubtitleEditing(").count == 2)
        let lockBody = try sourceSlice(
            canvasSource,
            from: ".onChange(of: isDocumentEditingBlocked, initial: true)",
            to: "isEditorSettingsPopupPresented = false"
        )
        #expect(lockBody.contains("guard locked else { return }"))
        #expect(lockBody.contains("trigger: .softwareKeyboardHide"))
        #expect(lockBody.contains(#"source: "batch_caption_queue_document_lock""#))
        for path in [
            "EditorCanvasView+PrimaryPanelWidgets.swift",
            "EditorCanvasView+TimelineContextFactory.swift",
            "EditorCanvasView+KeyboardShortcuts.swift"
        ] {
            let source = try sourceFile("Taption/UI/Release/" + path)
            #expect(source.components(separatedBy: "commitAndExitSubtitleEditing(").count == 2)
            #expect(source.contains("trigger: .hardwareReturn"))
        }
    }

    @Test func hardwareReturnExitsWhileOutsideTouchPreservesTheSession() throws {
        let panelSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        )
        let timelineSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+TimelineContextFactory.swift"
        )
        let popupSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        for source in [panelSource, timelineSource] {
            let returnBody = try sourceSlice(
                source, from: "onKeyboardReturnCommit: {", to: "},"
            )
            #expect(returnBody.contains("commitAndExitSubtitleEditing("))
            #expect(returnBody.contains("trigger: .hardwareReturn"))
        }
        #expect(!popupSource.contains("commitAndExitSubtitleEditing("))
        #expect(panelSource.contains("commitSubtitleEditingDraftPreservingSession"))
        #expect(popupSource.contains("commitSubtitleEditingDraftPreservingSession"))
    }

    @Test func responderHideIsClassifiedBeforeQueueAndSurvivesRemount() throws {
        let controllerSource = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let classifierBody = try sourceSlice(
            controllerSource,
            from: "func classifySoftwareKeyboardDismissFromResponder(",
            to: "func requestSoftwareKeyboardDismissFromResponder("
        )
        #expect(classifierBody.contains("isAuthoritativeSubtitleTextInputFocusOwner"))
        #expect(classifierBody.contains("software_keyboard_dismiss_classification_rejected_stale_focus_owner"))
        #expect(classifierBody.contains("guard shouldClassifyBlockedResignAsUserKeyboardDismiss"))
        #expect(classifierBody.contains("|| isSettledIncomingReplacementOwner"))
        #expect(classifierBody.contains("|| isRetentionResponderWithoutLiveHandoffShield else"))
        #expect(classifierBody.contains("&& effectiveFocusAcquisitionShieldSegmentID == nil"))
        #expect(classifierBody.contains("retireCompletedBoundaryDragPreservationForKeyboardHideIfNeeded"))
        #expect(classifierBody.contains("software_keyboard_dismiss_intent_classified"))

        let deliveryBody = try sourceSlice(
            controllerSource,
            from: "func requestSoftwareKeyboardDismissFromResponder(",
            to: "/// B-6 measurement."
        )
        #expect(deliveryBody.contains("guard let intent = classifiedResponderKeyboardHideIntent else"))
        #expect(deliveryBody.contains("classifiedResponderKeyboardHideIntent = nil"))
        #expect(deliveryBody.contains("onSoftwareKeyboardDismissRequested?(intent)"))
        #expect(!deliveryBody.contains("guard shouldClassifyBlockedResignAsUserKeyboardDismiss else"))
    }

    @Test func visibleAndRetentionRespondersShareOneUserHideRoute() throws {
        let visibleSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )
        let retentionSource = try sourceFile(
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        )
        #expect(visibleSource.contains("requestSoftwareKeyboardDismissFromResponder"))
        #expect(retentionSource.contains("requestSoftwareKeyboardDismissFromResponder"))
        #expect(retentionSource.contains("resignFirstResponderForControllerTransition"))
    }

    @Test func responderHidePublishesNormalModeWithoutRunloopDeferral() throws {
        let visibleSource = try sourceFile(
            "Taption/UI/Release/SubtitleMultilineUITextView.swift"
        )
        let visibleResignBody = try sourceSlice(
            visibleSource,
            from: "override func resignFirstResponder() -> Bool",
            to: "/// SwiftUI focus synchronization"
        )
        let retentionSource = try sourceFile(
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        )
        let retentionResignBody = try sourceSlice(
            retentionSource,
            from: "override func resignFirstResponder() -> Bool",
            to: "@discardableResult\n    func resignFirstResponderForControllerTransition"
        )
        let controllerSource = try sourceFile(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let deliveryBody = try sourceSlice(
            controllerSource,
            from: "func requestSoftwareKeyboardDismissFromResponder(",
            to: "/// B-6 measurement."
        )

        for body in [visibleResignBody, retentionResignBody] {
            #expect(body.contains("onUserRequestedKeyboardDismiss()"))
            #expect(body.contains("super.resignFirstResponder()"))
            #expect(!body.contains("DispatchQueue.main.async"))
        }
        #expect(deliveryBody.contains("isDeliveringResponderKeyboardHideIntent = true"))
        #expect(deliveryBody.contains("return true"))
    }

    @Test func terminalExitRestoresRetainedSubtitleSurfaceInline() throws {
        let source = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let body = try sourceSlice(
            source,
            from: "private func transitionSubtitleEditingToNormal(",
            to: "func subtitleEditorWidgetFrame("
        )
        let exitIndex = try #require(
            body.range(of: "editorModeTransitionStore.exitEditing(")?.lowerBound
        )
        let restoreIndex = try #require(
            body.range(of: "committedSubtitlePresentationCoordinator\n            .publishLive(")?.lowerBound
        )
        #expect(exitIndex < restoreIndex)
        #expect(body.contains("phase: .cancelled"))
        #expect(body.contains("frameRanges: [:]"))
        #expect(body.contains("normal_restore_applied_consumer_count"))
        #expect(!body.contains("DispatchQueue.main.async"))
    }

    @Test func subtitleDoubleTapHasNoTerminalExitRoute() throws {
        let timelineGestureSource = try sourceFile(
            "Taption/UI/Release/SegmentTimelineBlockView+Gestures.swift"
        )
        let timelineBlockSource = try sourceFile(
            "Taption/UI/Release/SegmentTimelineBlockView.swift"
        )
        let subtitleRowSource = try sourceFile(
            "Taption/UI/Release/SubtitleEditorRowView.swift"
        )
        for source in [
            timelineGestureSource,
            timelineBlockSource,
            subtitleRowSource
        ] {
            #expect(!source.contains("commitAndExitSubtitleEditing("))
            #expect(!source.contains("exitEditing("))
            #expect(!source.contains("editorMode = .normal"))
        }
    }

    @Test func keyboardNotificationsNeverCreateTerminalExitIntent() throws {
        let canvasSource = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let keyboardSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
        )
        let policySource = try sourceFile(
            "Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift"
        )
        let willHideBody = try sourceSlice(
            canvasSource,
            from: "private func handleKeyboardWillHide()",
            to: "private func handleKeyboardWillShow"
        )
        let didHideBody = try sourceSlice(
            canvasSource,
            from: "private func finalizeKeyboardDismissIfNeeded()",
            to: "func handleTabPressed(source: String)"
        )
        for body in [willHideBody, didHideBody] {
            #expect(body.contains("keyboardHeight = 0"))
            #expect(body.contains(#""terminal_exit": .bool(false)"#))
            #expect(body.contains(#""hide_intent_inferred": .bool(false)"#))
            for forbiddenInference in [
                "isUserInitiatedKeyboardHide(",
                "shouldDismissEditingOnSoftwareKeyboardHide(",
                "shouldFinalizeEditingOnSoftwareKeyboardDidHide(",
                "beginExplicitKeyboardHideRequest(",
                "commitSubtitleEditingDraftPreservingSession(",
                "commitAndExitSubtitleEditing(",
                "dismissEmptyTimelineEditingOnKeyboardHideIfNeeded(",
                "dismissGapEditingOnKeyboardHideIfNeeded("
            ] {
                #expect(!body.contains(forbiddenInference))
            }
        }
        #expect(willHideBody.contains(#"phase: "will_hide_notification_observed""#))
        #expect(didHideBody.contains(#"phase: "did_hide_notification_observed""#))
        #expect(didHideBody.contains("!hadEditingSession"))
        #expect(didHideBody.contains("textInputNavigationController.clear("))
        #expect(!didHideBody.contains("editorModeTransitionStore"))

        let frameBody = try sourceSlice(
            keyboardSource,
            from: "func updateKeyboardHeight(from notification: Notification)",
            to: "func handleTextFocusChanged("
        )
        #expect(frameBody.contains(#""terminal_exit": .bool(false)"#))
        #expect(frameBody.contains(#""hide_intent_inferred": .bool(false)"#))
        #expect(!frameBody.contains("isUserInitiatedKeyboardHide("))
        #expect(!frameBody.contains("shouldDismissEditingOnSoftwareKeyboardHide("))
        #expect(!frameBody.contains("beginExplicitKeyboardHideRequest("))
        #expect(!frameBody.contains("commitSubtitleEditingDraftPreservingSession("))
        #expect(!frameBody.contains("commitAndExitSubtitleEditing("))

        for removedNotificationInference in [
            "isUserInitiatedKeyboardHide(",
            "shouldDismissEditingOnSoftwareKeyboardHide(",
            "shouldDismissEmptyTimelineEditingOnKeyboardHide(",
            "shouldDismissGapEditingOnKeyboardHide(",
            "shouldFinalizeEditingOnSoftwareKeyboardDidHide("
        ] {
            #expect(!keyboardSource.contains(removedNotificationInference))
            #expect(!policySource.contains(removedNotificationInference))
        }
    }

    @Test func f2EscapeAndHardwareDisconnectPreserveEditing() throws {
        let shortcutSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+KeyboardShortcuts.swift"
        )
        let f2Body = try sourceSlice(
            shortcutSource,
            from: "private func editSelectedSubtitleForKeyboardShortcut()",
            to: "private func adjustSelectedSubtitleStartForKeyboardShortcut("
        )
        #expect(f2Body.contains("trigger: .f2"))
        let editSource = try sourceFile(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let requestBody = try sourceSlice(
            editSource,
            from: "func handleEditModeTogglePressed(",
            to: "private func beginPencilEditingTarget("
        )
        #expect(requestBody.contains("case .noOp(reason: .f2PreservesActiveSession):"))
        #expect(requestBody.contains("f2_ignored_editing_preserved"))

        let keyboardSource = try sourceFile(
            "Taption/UI/Release/EditorCanvasView+Keyboard.swift"
        )
        let disconnectBody = try sourceSlice(
            keyboardSource,
            from: "func recordHardwareKeyboardDisconnect()",
            to: "func handleSoftwareKeyboardDismissRequestedFromResponder"
        )
        #expect(disconnectBody.contains(#""returned_to_normal_mode": .bool(false)"#))
        #expect(!disconnectBody.contains("commitAndExitSubtitleEditing("))
        #expect(!disconnectBody.contains("editorMode = .normal"))

        let escapeBody = try sourceSlice(
            keyboardSource,
            from: "func handleKeyboardEscapePressed()",
            to: "func preserveKeyboardForLockedEditingIfNeeded()"
        )
        #expect(escapeBody.contains("editing_preserved_non_terminal_key"))
        #expect(!escapeBody.contains("commitAndExitSubtitleEditing("))
        #expect(!escapeBody.contains("editorMode = .normal"))
    }

    @Test func canvasLifecycleTeardownDoesNotPublishEditExit() throws {
        let source = try sourceFile("Taption/UI/Release/EditorCanvasView.swift")
        let body = try sourceSlice(
            source,
            from: "private func handleEditorCanvasDisappear()",
            to: "private func handleKeyboardWillHide()"
        )
        #expect(!body.contains("onEditingModeChanged(false)"))
        #expect(!body.contains("editorMode = .normal"))
    }

    @Test func transitionStoreIsTheOnlyEditorModeWriter() throws {
        let modeSource = try sourceFile("Taption/UI/Release/Mode/EditorMode.swift")
        #expect(modeSource.contains("@Published private(set) var mode: EditorMode"))
        #expect(modeSource.contains("final class EditorModeTransitionStore"))

        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let productRoot = iosRoot.appendingPathComponent("Taption")
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: productRoot,
                includingPropertiesForKeys: nil
            )
        )
        for case let sourceURL as URL in enumerator
        where sourceURL.pathExtension == "swift" {
            let source = try String(contentsOf: sourceURL, encoding: .utf8)
            #expect(
                !source.contains("editorMode = ."),
                "Direct editorMode writer remains in \(sourceURL.lastPathComponent)"
            )
        }
    }

    @Test func hardwareReturnCommitsAndExitsEditing() {
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter
            ) == .commitAndExitEditing
        )
        #expect(
            SubtitleHardwareTextCommandPolicy.command(
                keyCode: .keyboardReturnOrEnter,
                modifierFlags: [.shift]
            ) == .commitAndInsertSoftBreak
        )
    }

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
