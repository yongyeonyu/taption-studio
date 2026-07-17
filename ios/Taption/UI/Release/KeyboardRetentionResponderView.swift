import SwiftUI
import UIKit

struct KeyboardRetentionResponderView: UIViewRepresentable {
    @ObservedObject var controller: EditorTextInputNavigationController
    @Environment(\.suppressesSoftwareKeyboardForHardwareKeyboard)
    private var suppressesSoftwareKeyboard

    func makeUIView(context: Context) -> KeyboardRetentionUITextField {
        let textField = KeyboardRetentionUITextField()
        textField.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        controller.registerKeyboardRetentionTextField(textField)
        return textField
    }

    func updateUIView(_ uiView: KeyboardRetentionUITextField, context: Context) {
        uiView.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        controller.registerKeyboardRetentionTextField(uiView)
        uiView.onInsertedText = { [weak controller] text in
            controller?.handleKeyboardRetentionTextInput(text)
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
                uiView.becomeFirstResponder()
            }
        } else if uiView.isFirstResponder {
            DispatchQueue.main.async {
                guard !controller.isKeyboardRetentionActive,
                      uiView.isFirstResponder else { return }
                _ = uiView.resignFirstResponder()
            }
        }
    }

    static func dismantleUIView(_ uiView: KeyboardRetentionUITextField, coordinator: ()) {
        _ = uiView.resignFirstResponder()
    }
}

final class KeyboardRetentionUITextField: UITextField {
    var onInsertedText: ((String) -> Void)?

    /// Mirrors `SubtitleMultilineUITextView.suppressesSoftwareKeyboard` —
    /// with a hardware keyboard attached, retention transfers must not flash
    /// the software keyboard either (KEYBOARD_INPUT_SCENES.md).
    var suppressesSoftwareKeyboard = false {
        didSet {
            guard suppressesSoftwareKeyboard != oldValue else { return }
            if isFirstResponder {
                reloadInputViews()
            }
        }
    }

    private let softwareKeyboardSuppressionView = UIView(frame: .zero)

    override var inputView: UIView? {
        get { suppressesSoftwareKeyboard ? softwareKeyboardSuppressionView : super.inputView }
        set { super.inputView = newValue }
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

    override func insertText(_ text: String) {
        onInsertedText?(text)
    }

    override func deleteBackward() {
        text = nil
    }
}
