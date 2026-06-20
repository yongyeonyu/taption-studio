import SwiftUI
import UIKit

struct KeyboardRetentionResponderView: UIViewRepresentable {
    @ObservedObject var controller: EditorTextInputNavigationController

    func makeUIView(context: Context) -> KeyboardRetentionUITextField {
        let textField = KeyboardRetentionUITextField()
        controller.registerKeyboardRetentionTextField(textField)
        return textField
    }

    func updateUIView(_ uiView: KeyboardRetentionUITextField, context: Context) {
        controller.registerKeyboardRetentionTextField(uiView)
        uiView.onInsertedText = { [weak controller] text in
            controller?.handleKeyboardRetentionTextInput(text)
        }

        if controller.isKeyboardRetentionActive {
            DispatchQueue.main.async {
                guard controller.isKeyboardRetentionActive,
                      controller.shouldClaimKeyboardRetentionFirstResponder,
                      !controller.hasAnyActiveTextInputRegistration,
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
