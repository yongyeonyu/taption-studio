import Foundation

/// ipad-keyboard-spurious-popup-stuck-dismissal
///
/// Pure, `nonisolated` mirror of the inline `keyboardWillHideContext` string
/// ladder in `EditorCanvasView.handleKeyboardWillHide()`. This is an additive
/// seam: the runtime hub still owns the branching today, and Dex swaps this
/// classifier in later. Because it is a characterization mirror, the branch
/// precedence AND the emitted string values MUST match the inline ladder
/// exactly — do not "improve" the ordering or rename the outputs here without
/// changing the hub in lockstep.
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
