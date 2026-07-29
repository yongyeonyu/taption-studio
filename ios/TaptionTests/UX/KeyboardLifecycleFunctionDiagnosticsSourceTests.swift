import Foundation
import Testing
@testable import Taption

struct KeyboardLifecycleFunctionDiagnosticsSourceTests {
    private static let auditedCallsiteMinimums: [String: Int] = [
        "Taption/UI/Common/SharedEditorHomeViews.swift": 2,
        "Taption/UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift": 13,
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
        "Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift": 1,
        "Taption/UI/Release/SubtitleLearning/WordCorrectionNoteEditorView.swift": 1,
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
        "Taption/Core/Engine/Policy/KeyboardNavigationOverlayPolicy.swift": 11,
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
        #expect(retentionSource.contains("let resigned = !wasFirstResponder || uiView.resignFirstResponder()"))
    }

    @Test func endedTimelineTextViewCannotRearmItsOwnKeyboardFocus() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleMultilineTextInputView.swift"
        )

        #expect(!source.contains("did_end_ignored_recent_keyboard_preserving_touch"))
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
