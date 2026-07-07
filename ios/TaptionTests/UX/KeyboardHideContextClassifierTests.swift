import Foundation
import Testing
@testable import Taption

/// ipad-keyboard-spurious-popup-stuck-dismissal
///
/// Characterization coverage for `KeyboardHideContextClassifier`, the additive
/// pure mirror of the inline `keyboardWillHideContext` string ladder in
/// `EditorCanvasView.handleKeyboardWillHide()`. These tests assert the
/// classifier reproduces the ladder's precedence and string outputs EXACTLY
/// across the full boolean cross-product, so that when Dex swaps the classifier
/// into the hub the emitted diagnostics do not drift.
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
}
