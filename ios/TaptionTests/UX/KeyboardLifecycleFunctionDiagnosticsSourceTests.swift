import Foundation
import Testing
@testable import Taption

struct KeyboardLifecycleFunctionDiagnosticsSourceTests {
    /// Minimum traced call sites per audited owner. A minimum only moves DOWN
    /// when a commit deleted the traced function itself; a trace dropped out of
    /// a surviving call site is a regression this audit must keep catching.
    private static let auditedCallsiteMinimums: [String: Int] = [
        "Taption/UI/Common/SharedEditorHomeViews.swift": 2,
        // 13 -> 12 in a528ed581 ("Implement 240Hz interaction budget and unified
        // edit mode"): the `dismissActiveSubtitleEditor()` forwarding overload
        // was folded into `transitionSubtitleEditingToNormal(trigger:source:)`,
        // so its trace went away with the function.
        "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift": 12,
        "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleSegmentEditMode.swift": 5,
        "Taption/UI/Release/EditorCanvasView+Actions.swift": 5,
        "Taption/UI/Release/EditorCanvasView+Keyboard.swift": 17,
        "Taption/UI/Release/EditorCanvasView+KeyboardNavigation.swift": 10,
        "Taption/UI/Release/EditorCanvasView+Popups.swift": 2,
        "Taption/UI/Release/EditorCanvasView.swift": 7,
        "Taption/UI/Release/GlobalKeyboardShortcutView.swift": 10,
        "Taption/UI/Release/KeyboardRetentionResponderView.swift": 8,
        "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift": 3,
        "Taption/UI/Release/NormalMode/EditorCanvasView+NormalTimelineNavigation.swift": 2,
        "Taption/UI/Release/SegmentTimelineBlockView.swift": 1,
        "Taption/UI/Release/SubtitleEditorPanelView.swift": 4,
        "Taption/UI/Release/SubtitleEditorRowView.swift": 3,
        "Taption/UI/Release/Features/SubtitleLearning/SubtitleLearningHostView.swift": 1,
        "Taption/UI/Release/Features/SubtitleLearning/WordCorrectionNoteEditorView.swift": 1,
        "Taption/UI/Release/SubtitleMultilineTextInputView.swift": 10,
        "Taption/UI/Release/SubtitleMultilineUITextView.swift": 8,
        "Taption/UI/Release/SubtitleStylePanelView+Presets.swift": 2,
        "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift": 1,
        "Taption/UI/Release/TimelineDiamondHandleView.swift": 4,
        "Taption/UI/Release/TimelineMarkerMemoPopupView.swift": 1,
        "Taption/UI/Release/TimelineTrackpadTouchSurface.swift": 6,
        "Taption/UI/Release/TouchWidgetPopupViews.swift": 1,
        "Taption/UI/Release/TrackpadSpecialTouchAreaView.swift": 8,
        "Taption/UI/Release/VideoPlayerPanelOverlays.swift": 9,
        "Taption/UI/Release/VideoPlayerPanelView.swift": 2,
        "Taption/UI/Release/VideoPlayerPanelVolume.swift": 2,
        "Taption/Core/Engine/Policy/EditorInputScenePolicy.swift": 3,
        "Taption/Core/Engine/Policy/KeyboardHideContextClassifier.swift": 1,
        // 11 -> 5 in a528ed581: the same commit deleted six now-unreachable
        // hide/dismiss policies (`shouldDismissEditingOnSoftwareKeyboardHide`,
        // `isUserInitiatedKeyboardHide`,
        // `shouldDismissEmptyTimelineEditingOnKeyboardHide`,
        // `shouldDismissGapEditingOnKeyboardHide`,
        // `shouldPreserveKeyboardHideForNavigationFocus`,
        // `shouldFinalizeEditingOnSoftwareKeyboardDidHide`), each of which
        // carried exactly one trace.
        "Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift": 5,
        "Taption/UX/Release/EditorTextInputNavigationController.swift": 46,
        "Taption/UX/Release/SubtitleEditModeCoordinator.swift": 7
    ]

    @Test func allAuditedKeyboardLifecycleCallsitesRemainInstrumented() throws {
        var observedTotal = 0

        for (path, expectedMinimum) in Self.auditedCallsiteMinimums {
            let source = try sourceText(path)
            let observed = source.components(
                separatedBy: "logKeyboardLifecycleFunction("
            ).count - 1
            observedTotal += observed
            #expect(
                observed >= expectedMinimum,
                "\(path) has \(observed) keyboard lifecycle traces; expected at least \(expectedMinimum)"
            )
        }

        #expect(observedTotal >= 216)
    }

    @Test func traceSchemaCarriesCallsiteAndThreadIdentity() throws {
        let source = try sourceText(
            "Taption/Core/Common/Diagnostics/KeyboardLifecycleFunctionDiagnostics.swift"
        )

        #expect(source.contains("\"input_keyboard_lifecycle_function\""))
        #expect(source.contains("\"function\": .string(function)"))
        #expect(source.contains("\"file\": .string(file)"))
        #expect(source.contains("\"line\": .int(line)"))
        #expect(source.contains("\"is_main_thread\": .bool(Thread.isMainThread)"))
        #expect(source.contains("fields: @autoclosure () -> [String: AutomationLogValue]"))
        #expect(source.contains("guard diagnostics.isEnabled else { return }"))
        #expect(source.contains("minimumInterval: TimeInterval = 0.20"))
    }

    @Test func functionTraceIsOptInAndSupportsTheLegacyDiagnosticKey() {
        #expect(!KeyboardLifecycleFunctionTracePolicy.isEnabled(environment: [:]))
        #expect(
            KeyboardLifecycleFunctionTracePolicy.isEnabled(
                environment: ["TAPTION_KEYBOARD_LIFECYCLE_TRACE": "1"]
            )
        )
        #expect(
            KeyboardLifecycleFunctionTracePolicy.isEnabled(
                environment: ["AISS_KEYBOARD_LIFECYCLE_TRACE": "1"]
            )
        )
        #expect(
            !KeyboardLifecycleFunctionTracePolicy.isEnabled(
                environment: ["TAPTION_KEYBOARD_LIFECYCLE_TRACE": "0"]
            )
        )
    }

    @Test func directFirstResponderCallsStayInsideTheFiveKeyboardOwners() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let taptionRoot = iosRoot.appendingPathComponent("Taption")
        let allowedOwners: Set<String> = [
            "Taption/UI/Release/GlobalKeyboardShortcutView.swift",
            "Taption/UI/Release/KeyboardRetentionResponderView.swift",
            // FCK012B414 (1abef49cd) shortcut capture: the Help sheet's private
            // capture responder takes first responder only while recording a
            // chord. CODEMAP "App-wide keyboard remapping" and FEATURE_BOUNDARIES
            // name `KeyboardShortcutsHelpView.swift` as the capture/reset owner.
            "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift",
            "Taption/UI/Release/SubtitleMultilineUITextView.swift",
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        ]
        let enumerator = try #require(
            FileManager.default.enumerator(
                at: taptionRoot,
                includingPropertiesForKeys: nil
            )
        )
        var observedOwners: Set<String> = []
        for case let fileURL as URL in enumerator where fileURL.pathExtension == "swift" {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            guard source.contains(".becomeFirstResponder()")
                    || source.contains(".resignFirstResponder()") else {
                continue
            }
            observedOwners.insert(
                "Taption/" + fileURL.path.replacingOccurrences(
                    of: taptionRoot.path + "/",
                    with: ""
                )
            )
        }

        #expect(observedOwners == allowedOwners)
    }

    @Test func keyboardReleaseHasNoDelayedOrResponderChainWideFallbacks() throws {
        let controllerSource = try sourceText(
            "Taption/UX/Release/EditorTextInputNavigationController.swift"
        )
        let editModeSource = try sourceText(
            "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift"
        )
        let retentionSource = try sourceText(
            "Taption/UI/Release/KeyboardRetentionResponderView.swift"
        )

        #expect(!controllerSource.contains("pendingExplicitKeyboardHideResponderSweepTask"))
        #expect(!controllerSource.contains("scheduleExplicitKeyboardHideResponderSweep"))
        #expect(!controllerSource.contains("explicit_keyboard_hide_responder_sweep"))
        #expect(!controllerSource.contains("UIApplication.shared.sendAction"))
        #expect(!editModeSource.contains("UIApplication.shared.sendAction"))
        #expect(!editModeSource.contains("global_resign_action_dispatched"))
        #expect(!retentionSource.contains("keyboard_retention_field_async_claim_completed"))
        #expect(!retentionSource.contains("keyboard_retention_field_async_resign_completed"))
        #expect(
            controllerSource.components(separatedBy: "keyboardRetentionTextField.becomeFirstResponder()").count - 1
                == 1
        )
        // a528ed581 ("Implement 240Hz interaction budget and unified edit mode")
        // moved the dismantle onto `resignFirstResponderForControllerTransition()`,
        // which only raises the controller-transition flag so the field's own
        // user-hide branch is skipped, then calls `resignFirstResponder()`
        // straight through. The contract this test defends is unchanged: the
        // teardown resigns THIS field once, synchronously, and only when it
        // actually held first responder.
        #expect(retentionSource.contains("let wasFirstResponder = uiView.isFirstResponder"))
        #expect(retentionSource.contains("let resigned = !wasFirstResponder"))
        #expect(
            retentionSource.contains(
                "|| uiView.resignFirstResponderForControllerTransition()"
            )
        )
        #expect(!retentionSource.contains("UIApplication.shared.sendAction"))
        #expect(!retentionSource.contains("DispatchQueue"))
        #expect(!retentionSource.contains("asyncAfter"))
    }

    @Test func endedTimelineTextViewCannotRearmItsOwnKeyboardFocus() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )

        #expect(!source.contains("did_end_ignored_recent_keyboard_preserving_touch"))
    }

    // MARK: - Owner 10-step items 7+8: `keyboard_visibility_changed`

    /// One row per real transition. UIKit responder churn posts complete
    /// show/hide cycles mid-session, so a repeat of the same visibility, height
    /// AND active popup must be dropped.
    @Test func keyboardVisibilityRowIsEmittedOncePerRealTransition() {
        let popups = UIPopupLifecycleLedger()
        let diagnostics = KeyboardVisibilityDiagnostics()
        #expect(
            KeyboardVisibilityDiagnostics.eventName == "keyboard_visibility_changed"
        )

        for _ in 0..<40 {
            diagnostics.recordVisibility(
                isVisible: true,
                keyboardHeight: 336,
                phase: "did_show",
                editorModeKind: "editingTimeline",
                popupLedger: popups
            )
        }
        #expect(diagnostics.loggedRecordCount == 1)

        for _ in 0..<40 {
            diagnostics.recordVisibility(
                isVisible: false,
                keyboardHeight: 0,
                phase: "did_hide",
                editorModeKind: "normal",
                popupLedger: popups
            )
        }
        #expect(diagnostics.loggedRecordCount == 2)
    }

    /// The marker-popup class of bug: the same keyboard height means something
    /// different depending on which popup was on screen, so a popup change is a
    /// new fact even when the height did not move.
    @Test func keyboardVisibilityRowNamesTheOpenPopup() {
        let popups = UIPopupLifecycleLedger()
        let diagnostics = KeyboardVisibilityDiagnostics()

        diagnostics.recordVisibility(
            isVisible: true,
            keyboardHeight: 336,
            phase: "did_show",
            editorModeKind: "editingTimeline",
            popupLedger: popups
        )
        #expect(diagnostics.loggedRecordCount == 1)

        popups.recordPresented(
            popupKind: "marker_memo",
            presentationToken: "K",
            keyboardHeight: 336
        )
        diagnostics.recordVisibility(
            isVisible: true,
            keyboardHeight: 336,
            phase: "did_show",
            editorModeKind: "editingTimeline",
            popupLedger: popups
        )
        #expect(diagnostics.loggedRecordCount == 2)
    }

    @Test func keyboardVisibilityRowsAreCappedPerSession() {
        let diagnostics = KeyboardVisibilityDiagnostics()
        for index in 0..<(KeyboardVisibilityDiagnostics.sessionRecordCap + 20) {
            diagnostics.recordVisibility(
                isVisible: index.isMultiple(of: 2),
                keyboardHeight: index.isMultiple(of: 2) ? 336 : 0,
                phase: "did_show",
                editorModeKind: "normal",
                popupLedger: UIPopupLifecycleLedger()
            )
        }
        #expect(
            diagnostics.loggedRecordCount
                == KeyboardVisibilityDiagnostics.sessionRecordCap
        )
    }

    /// Emitted from the TERMINAL notifications only. A will-show/will-hide row
    /// would report a keyboard that has not moved, and a deferred live-session
    /// collapse would report a hide that never happened.
    @Test func keyboardVisibilityRowsComeFromTheTerminalNotificationsOnly() throws {
        let canvas = try sourceText("Taption/UI/Release/EditorCanvasView.swift")

        #expect(
            canvas.components(
                separatedBy: "KeyboardVisibilityDiagnostics.shared.recordVisibility("
            ).count == 3,
            "exactly one show row and one hide row"
        )
        #expect(canvas.contains(#"phase: "did_show""#))
        #expect(canvas.contains(#"phase: "did_hide""#))

        let willShow = try sourceSlice(
            in: canvas,
            from: "private func handleKeyboardWillShow(",
            to: "private func handleKeyboardDidShow("
        )
        #expect(!willShow.contains("KeyboardVisibilityDiagnostics"))

        let willHide = try sourceSlice(
            in: canvas,
            from: "private func handleKeyboardWillHide(",
            to: "private func handleKeyboardWillShow("
        )
        #expect(!willHide.contains("KeyboardVisibilityDiagnostics"))
    }

    private func sourceSlice(
        in source: String,
        from start: String,
        to end: String
    ) throws -> String {
        guard let startRange = source.range(of: start),
              let endRange = source.range(
                  of: end,
                  range: startRange.upperBound..<source.endIndex
              )
        else {
            throw NSError(
                domain: "KeyboardLifecycleFunctionDiagnosticsSourceTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Missing source slice markers"]
            )
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
