import SwiftUI
import UIKit

struct KeyboardRetentionResponderView: UIViewRepresentable {
    @ObservedObject var controller: EditorTextInputNavigationController
    @Environment(\.suppressesSoftwareKeyboardForHardwareKeyboard)
    private var suppressesSoftwareKeyboard

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> KeyboardRetentionUITextField {
        let _ = logKeyboardLifecycleFunction()
        let textField = KeyboardRetentionUITextField()
        configureDiagnostics(on: textField)
        textField.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        controller.registerKeyboardRetentionTextField(textField)
        controller.logKeyboardResponderLifecycle(
            phase: "keyboard_retention_field_created",
            fields: retentionFields(textField),
            flush: true
        )
        return textField
    }

    func updateUIView(_ uiView: KeyboardRetentionUITextField, context: Context) {
        let _ = logKeyboardLifecycleFunction()
        configureDiagnostics(on: uiView)
        uiView.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        controller.registerKeyboardRetentionTextField(uiView)
        uiView.onInsertedText = { [weak controller] text in
            controller?.handleKeyboardRetentionTextInput(text)
        }

        let updateState = [
            controller.isKeyboardRetentionActive,
            controller.hasFocusedTextInputRegistration,
            uiView.isFirstResponder,
            uiView.window != nil,
            suppressesSoftwareKeyboard
        ]
        if context.coordinator.lastUpdateState != updateState {
            context.coordinator.lastUpdateState = updateState
            controller.logKeyboardResponderLifecycle(
                phase: "keyboard_retention_field_update",
                fields: retentionFields(uiView)
            )
        }

        if controller.isKeyboardRetentionActive {
            DispatchQueue.main.async {
                // Keyboard-flicker fix: this async claim is now only a
                // reconciliation fallback (synchronous claims happen in
                // prepareKeyboardRetentionForViewReplacement). Key it on
                // FOCUSED registration (not merely registered) so it can still
                // bridge the window where the new row has registered but not yet
                // focused — the exact one-turn gap that caused the flicker.
                guard controller.isKeyboardRetentionActive,
                      !controller.hasFocusedTextInputRegistration,
                      !uiView.isFirstResponder,
                      uiView.window != nil else { return }
                let claimed = uiView.becomeFirstResponder()
                controller.logKeyboardResponderLifecycle(
                    phase: "keyboard_retention_field_async_claim_completed",
                    fields: self.retentionFields(uiView).merging(
                        ["first_responder_claimed": .bool(claimed)],
                        uniquingKeysWith: { _, new in new }
                    ),
                    flush: true
                )
            }
        } else if uiView.isFirstResponder {
            DispatchQueue.main.async {
                guard !controller.isKeyboardRetentionActive,
                      uiView.isFirstResponder else { return }
                let resigned = uiView.resignFirstResponder()
                controller.logKeyboardResponderLifecycle(
                    phase: "keyboard_retention_field_async_resign_completed",
                    fields: self.retentionFields(uiView).merging(
                        ["resign_result": .bool(resigned)],
                        uniquingKeysWith: { _, new in new }
                    ),
                    flush: true
                )
            }
        }
    }

    static func dismantleUIView(_ uiView: KeyboardRetentionUITextField, coordinator: Coordinator) {
        let _ = logKeyboardLifecycleFunction()
        let resigned = uiView.resignFirstResponder()
        uiView.onResponderTransition = nil
        uiView.onSoftwareKeyboardSuppressionChanged = nil
        InteractionDiagnosticsLogger.shared.log(
            "input_text_navigation_lifecycle",
            fields: [
                "trace_schema_version": .int(1),
                "input_kind": .string("text_input_navigation_lifecycle"),
                "screen": .string("editor"),
                "phase": .string("keyboard_retention_field_dismantled"),
                "keyboard_lifecycle_id": .string(
                    uiView.diagnosticLifecycleID?.uuidString ?? ""
                ),
                "retention_field_identity": .string(
                    String(ObjectIdentifier(uiView).hashValue)
                ),
                "resign_result": .bool(resigned)
            ],
            flush: true
        )
    }

    private func configureDiagnostics(on textField: KeyboardRetentionUITextField) {
        textField.diagnosticLifecycleID = controller.diagnosticLifecycleID
        textField.onResponderTransition = { [weak controller, weak textField] phase, result in
            guard let controller, let textField else { return }
            controller.logKeyboardResponderLifecycle(
                phase: phase,
                fields: self.retentionFields(textField).merging(
                    ["responder_transition_result": .bool(result)],
                    uniquingKeysWith: { _, new in new }
                ),
                flush: true
            )
        }
        textField.onSoftwareKeyboardSuppressionChanged = { [weak controller, weak textField] suppressed in
            guard let controller, let textField else { return }
            controller.logKeyboardResponderLifecycle(
                phase: "keyboard_retention_software_keyboard_suppression_changed",
                fields: self.retentionFields(textField).merging(
                    ["suppresses_software_keyboard": .bool(suppressed)],
                    uniquingKeysWith: { _, new in new }
                ),
                flush: true
            )
        }
    }

    private func retentionFields(
        _ textField: KeyboardRetentionUITextField
    ) -> [String: AutomationLogValue] {
        [
            "retention_field_identity": .string(
                String(ObjectIdentifier(textField).hashValue)
            ),
            "retention_field_window_attached": .bool(textField.window != nil),
            "retention_field_first_responder": .bool(textField.isFirstResponder),
            "retention_active": .bool(controller.isKeyboardRetentionActive),
            "focused_text_input_registration": .bool(
                controller.hasFocusedTextInputRegistration
            ),
            "suppresses_software_keyboard": .bool(suppressesSoftwareKeyboard)
        ]
    }

    final class Coordinator {
        var lastUpdateState: [Bool]?
    }
}

final class KeyboardRetentionUITextField: UITextField {
    var onInsertedText: ((String) -> Void)?
    var diagnosticLifecycleID: UUID?
    var onResponderTransition: ((String, Bool) -> Void)?
    var onSoftwareKeyboardSuppressionChanged: ((Bool) -> Void)?

    /// Mirrors `SubtitleMultilineUITextView.suppressesSoftwareKeyboard` —
    /// with a hardware keyboard attached, retention transfers must not flash
    /// the software keyboard either (KEYBOARD_INPUT_SCENES.md).
    var suppressesSoftwareKeyboard = false {
        didSet {
            let _ = logKeyboardLifecycleFunction()
            guard suppressesSoftwareKeyboard != oldValue else { return }
            onSoftwareKeyboardSuppressionChanged?(suppressesSoftwareKeyboard)
            if isFirstResponder {
                reloadInputViews()
            }
        }
    }

    private let softwareKeyboardSuppressionView = UIView(frame: .zero)

    override var inputView: UIView? {
        get {
            let _ = logKeyboardLifecycleFunction()
            return suppressesSoftwareKeyboard ? softwareKeyboardSuppressionView : super.inputView
        }
        set {
            let _ = logKeyboardLifecycleFunction("set")
            super.inputView = newValue
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        autocorrectionType = .no
        autocapitalizationType = .none
        spellCheckingType = .no
        smartInsertDeleteType = .no
        keyboardType = .default
        returnKeyType = .default
        textColor = .clear
        tintColor = .clear
        backgroundColor = .clear
        borderStyle = .none
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        alpha = 0.01
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func becomeFirstResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let result = super.becomeFirstResponder()
        onResponderTransition?("keyboard_retention_field_become_forwarded", result)
        return result
    }

    override func resignFirstResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let result = super.resignFirstResponder()
        onResponderTransition?("keyboard_retention_field_resign_forwarded", result)
        return result
    }

    override func insertText(_ text: String) {
        onInsertedText?(text)
    }

    override func deleteBackward() {
        text = nil
    }
}
