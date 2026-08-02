import Foundation
import Testing
@testable import Taption

/// ipad-keyboard-spurious-popup-stuck-dismissal
///
/// Diagnostic-only coverage for `KeyboardHideContextClassifier`, the owner of
/// the `keyboardWillHideContext` string emitted from
/// `EditorCanvasView.handleKeyboardWillHide()`. The context must never become
/// authority to infer a user Hide intent or end an editing session.
struct KeyboardHideContextClassifierTests {
    /// Independent, hand-transcribed reference of the inline ladder. Any
    /// divergence between this reference and the classifier fails the
    /// cross-product test below.
    private func expectedRawValue(
        boundaryDrag: Bool,
        activeFirstResponder: Bool,
        retentionFirstResponder: Bool,
        hasRegistration: Bool
    ) -> String {
        if boundaryDrag {
            return "boundary_drag_active"
        } else if activeFirstResponder {
            return "active_text_view_first_responder"
        } else if retentionFirstResponder {
            return "keyboard_retention_text_field_first_responder"
        } else if hasRegistration {
            return "active_text_view_registered_not_first_responder"
        } else {
            return "none"
        }
    }

    @Test func classifierMirrorsInlineLadderAcrossFullBooleanCrossProduct() {
        for boundaryDrag in [false, true] {
            for activeFirstResponder in [false, true] {
                for retentionFirstResponder in [false, true] {
                    for hasRegistration in [false, true] {
                        let context = KeyboardHideContextClassifier.classify(
                            boundaryDragKeyboardPreservationActive: boundaryDrag,
                            activeTextViewIsFirstResponder: activeFirstResponder,
                            keyboardRetentionTextFieldIsFirstResponder: retentionFirstResponder,
                            hasAnyActiveTextInputRegistration: hasRegistration
                        )
                        #expect(
                            context.rawValue == expectedRawValue(
                                boundaryDrag: boundaryDrag,
                                activeFirstResponder: activeFirstResponder,
                                retentionFirstResponder: retentionFirstResponder,
                                hasRegistration: hasRegistration
                            )
                        )
                    }
                }
            }
        }
    }

    /// Precedence anchors: each higher-priority flag wins even when every
    /// lower-priority flag is also set. These pin the exact `if/else if` order
    /// of the ladder independently of the reference above.
    @Test func boundaryDragWinsOverEveryLowerPriorityFlag() {
        #expect(
            KeyboardHideContextClassifier.classify(
                boundaryDragKeyboardPreservationActive: true,
                activeTextViewIsFirstResponder: true,
                keyboardRetentionTextFieldIsFirstResponder: true,
                hasAnyActiveTextInputRegistration: true
            ) == .boundaryDragActive
        )
    }

    @Test func activeTextViewFirstResponderWinsOverRetentionAndRegistration() {
        #expect(
            KeyboardHideContextClassifier.classify(
                boundaryDragKeyboardPreservationActive: false,
                activeTextViewIsFirstResponder: true,
                keyboardRetentionTextFieldIsFirstResponder: true,
                hasAnyActiveTextInputRegistration: true
            ) == .activeTextViewFirstResponder
        )
    }

    @Test func retentionFirstResponderWinsOverRegistration() {
        #expect(
            KeyboardHideContextClassifier.classify(
                boundaryDragKeyboardPreservationActive: false,
                activeTextViewIsFirstResponder: false,
                keyboardRetentionTextFieldIsFirstResponder: true,
                hasAnyActiveTextInputRegistration: true
            ) == .keyboardRetentionTextFieldFirstResponder
        )
    }

    @Test func registrationIsUsedOnlyWhenNoFirstResponderOrBoundaryDrag() {
        #expect(
            KeyboardHideContextClassifier.classify(
                boundaryDragKeyboardPreservationActive: false,
                activeTextViewIsFirstResponder: false,
                keyboardRetentionTextFieldIsFirstResponder: false,
                hasAnyActiveTextInputRegistration: true
            ) == .activeTextViewRegisteredNotFirstResponder
        )
    }

    @Test func allFlagsClearProducesNoneContext() {
        #expect(
            KeyboardHideContextClassifier.classify(
                boundaryDragKeyboardPreservationActive: false,
                activeTextViewIsFirstResponder: false,
                keyboardRetentionTextFieldIsFirstResponder: false,
                hasAnyActiveTextInputRegistration: false
            ) == .none
        )
    }

    /// The raw string values are the load-bearing diagnostic contract shared
    /// with the hub's logging. Pin each verbatim.
    @Test func contextRawValuesMatchInlineLadderStringsVerbatim() {
        #expect(KeyboardHideContextClassifier.Context.boundaryDragActive.rawValue == "boundary_drag_active")
        #expect(
            KeyboardHideContextClassifier.Context.activeTextViewFirstResponder.rawValue
                == "active_text_view_first_responder"
        )
        #expect(
            KeyboardHideContextClassifier.Context.keyboardRetentionTextFieldFirstResponder.rawValue
                == "keyboard_retention_text_field_first_responder"
        )
        #expect(
            KeyboardHideContextClassifier.Context.activeTextViewRegisteredNotFirstResponder.rawValue
                == "active_text_view_registered_not_first_responder"
        )
        #expect(KeyboardHideContextClassifier.Context.none.rawValue == "none")
    }

    @Test func editorCanvasUsesContextClassifierForDiagnosticsOnly() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let body = try sourceSlice(
            in: source,
            from: "private func handleKeyboardWillHide()",
            to: "private func finalizeKeyboardDismissIfNeeded()"
        )

        #expect(body.contains("KeyboardHideContextClassifier.classify("))
        #expect(body.contains(").rawValue"))
        #expect(body.contains(#""hide_intent_inferred": .bool(false)"#))
        #expect(!body.contains("isUserInitiatedKeyboardHide("))
        #expect(!body.contains("beginExplicitKeyboardHideRequest("))
        #expect(!body.contains("commitSubtitleEditingDraftPreservingSession("))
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

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(source.range(of: endNeedle, range: start.upperBound..<source.endIndex))
        return source[start.lowerBound..<end.lowerBound]
    }
}
