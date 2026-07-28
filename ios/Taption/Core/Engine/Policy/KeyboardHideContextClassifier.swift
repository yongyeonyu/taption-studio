import Foundation

/// ipad-keyboard-spurious-popup-stuck-dismissal
///
/// Pure, `nonisolated` classifier for the `keyboardWillHideContext` diagnostic
/// emitted from `EditorCanvasView.handleKeyboardWillHide()`. Because this
/// replaced an inline characterization ladder, the branch precedence AND the
/// emitted string values MUST stay byte-stable unless the hub logging contract
/// changes in lockstep.
///
/// Inline ladder being mirrored (precedence top-to-bottom):
///   1. willHideBoundaryDragKeyboardPreservationActive       -> "boundary_drag_active"
///   2. activeTextViewIsFirstResponderForDiagnostics         -> "active_text_view_first_responder"
///   3. keyboardRetentionTextFieldIsFirstResponderForDiagnostics
///                                                            -> "keyboard_retention_text_field_first_responder"
///   4. hasAnyActiveTextInputRegistration                    -> "active_text_view_registered_not_first_responder"
///   5. else                                                 -> "none"
nonisolated enum KeyboardHideContextClassifier {
    /// The classified keyboard-hide context. Raw values mirror the diagnostic
    /// strings the inline ladder logs verbatim.
    nonisolated enum Context: String, Equatable, Sendable, CaseIterable {
        case boundaryDragActive = "boundary_drag_active"
        case activeTextViewFirstResponder = "active_text_view_first_responder"
        case keyboardRetentionTextFieldFirstResponder = "keyboard_retention_text_field_first_responder"
        case activeTextViewRegisteredNotFirstResponder = "active_text_view_registered_not_first_responder"
        case none = "none"
    }

    /// Classifies the keyboard-hide context from the same four booleans the
    /// inline ladder branches over, in the same precedence order.
    ///
    /// - Parameters:
    ///   - boundaryDragKeyboardPreservationActive: mirrors
    ///     `willHideBoundaryDragKeyboardPreservationActive`.
    ///   - activeTextViewIsFirstResponder: mirrors
    ///     `activeTextViewIsFirstResponderForDiagnostics`.
    ///   - keyboardRetentionTextFieldIsFirstResponder: mirrors
    ///     `keyboardRetentionTextFieldIsFirstResponderForDiagnostics`.
    ///   - hasAnyActiveTextInputRegistration: mirrors
    ///     `hasAnyActiveTextInputRegistration`.
    static func classify(
        boundaryDragKeyboardPreservationActive: Bool,
        activeTextViewIsFirstResponder: Bool,
        keyboardRetentionTextFieldIsFirstResponder: Bool,
        hasAnyActiveTextInputRegistration: Bool
    ) -> Context {
        let _ = logKeyboardLifecycleFunction()
        if boundaryDragKeyboardPreservationActive {
            return .boundaryDragActive
        } else if activeTextViewIsFirstResponder {
            return .activeTextViewFirstResponder
        } else if keyboardRetentionTextFieldIsFirstResponder {
            return .keyboardRetentionTextFieldFirstResponder
        } else if hasAnyActiveTextInputRegistration {
            return .activeTextViewRegisteredNotFirstResponder
        } else {
            return .none
        }
    }
}
