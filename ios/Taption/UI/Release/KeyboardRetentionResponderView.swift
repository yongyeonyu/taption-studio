import SwiftUI
import UIKit

struct KeyboardRetentionResponderView: UIViewRepresentable {
    @ObservedObject var controller: EditorTextInputNavigationController
    @Environment(\.suppressesSoftwareKeyboardForHardwareKeyboard)
    private var suppressesSoftwareKeyboard
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var softwareKeyboardAppearance: UIKeyboardAppearance {
        editorInterfaceSettings.palette.usesDarkSoftwareKeyboardAppearance
            ? .dark
            : .light
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> KeyboardRetentionUITextField {
        let _ = logKeyboardLifecycleFunction()
        let textField = KeyboardRetentionUITextField()
        configureDiagnostics(on: textField)
        textField.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        textField.keyboardAppearance = softwareKeyboardAppearance
        controller.registerKeyboardRetentionTextField(textField)
        textField.onInsertedText = { [weak controller] text in
            controller?.handleKeyboardRetentionTextInput(text)
        }
        textField.onHardwareTextCommand = { [weak controller] command in
            controller?.handleKeyboardRetentionHardwareCommand(command)
        }
        textField.onVerticalArrow = { [weak controller] towardEnd in
            controller?.handleKeyboardRetentionVerticalArrow(towardEnd: towardEnd)
        }
        textField.shortcutLocalization = appUILocalization
        textField.onUserRequestedKeyboardDismiss = { [weak controller] in
            controller?.requestSoftwareKeyboardDismissFromResponder(
                source: "keyboard_retention_text_field"
            ) ?? false
        }
        textField.shouldTreatResignAsUserKeyboardDismiss = {
            [weak textField, weak controller] in
            guard let textField, let controller else { return false }
            return UIApplication.shared.applicationState == .active
                && textField.window != nil
                && textField.isFirstResponder
                && controller.isKeyboardRetentionActive
                && controller.classifySoftwareKeyboardDismissFromResponder(
                    source: "keyboard_retention_text_field"
                )
        }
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
        uiView.shortcutLocalization = appUILocalization
        uiView.suppressesSoftwareKeyboard = suppressesSoftwareKeyboard
        if uiView.keyboardAppearance != softwareKeyboardAppearance {
            uiView.keyboardAppearance = softwareKeyboardAppearance
            if uiView.isFirstResponder && !suppressesSoftwareKeyboard {
                uiView.reloadInputViews()
            }
        }
        controller.registerKeyboardRetentionTextField(uiView)
        uiView.onInsertedText = { [weak controller] text in
            controller?.handleKeyboardRetentionTextInput(text)
        }
        uiView.onHardwareTextCommand = { [weak controller] command in
            controller?.handleKeyboardRetentionHardwareCommand(command)
        }
        uiView.onVerticalArrow = { [weak controller] towardEnd in
            controller?.handleKeyboardRetentionVerticalArrow(towardEnd: towardEnd)
        }
        uiView.onUserRequestedKeyboardDismiss = { [weak controller] in
            controller?.requestSoftwareKeyboardDismissFromResponder(
                source: "keyboard_retention_text_field"
            ) ?? false
        }
        uiView.shouldTreatResignAsUserKeyboardDismiss = {
            [weak uiView, weak controller] in
            guard let uiView, let controller else { return false }
            return UIApplication.shared.applicationState == .active
                && uiView.window != nil
                && uiView.isFirstResponder
                && controller.isKeyboardRetentionActive
                && controller.classifySoftwareKeyboardDismissFromResponder(
                    source: "keyboard_retention_text_field"
                )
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

        // The representable only registers the stable field. Responder
        // ownership is changed synchronously by
        // EditorTextInputNavigationController at an explicit edit/transfer
        // boundary. A second async claim/resign loop here used to race the
        // visible UITextView and recreate the software keyboard.
    }

    static func dismantleUIView(_ uiView: KeyboardRetentionUITextField, coordinator: Coordinator) {
        let _ = logKeyboardLifecycleFunction()
        let wasFirstResponder = uiView.isFirstResponder
        uiView.onHardwareTextCommand = nil
        uiView.onVerticalArrow = nil
        uiView.onInsertedText = nil
        uiView.onUserRequestedKeyboardDismiss = nil
        uiView.shouldTreatResignAsUserKeyboardDismiss = nil
        let resigned = !wasFirstResponder
            || uiView.resignFirstResponderForControllerTransition()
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
                "resign_attempted": .bool(wasFirstResponder),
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

/// Weak registration slot; SwiftUI owns the field's lifetime.
struct WeakKeyboardRetentionTextField {
    weak var field: KeyboardRetentionUITextField?
}

final class KeyboardRetentionUITextField: UITextField {
    var onInsertedText: ((String) -> Void)?
    var onHardwareTextCommand: ((SubtitleHardwareTextCommand) -> Void)?
    var onVerticalArrow: ((Bool) -> Void)?
    var shortcutLocalization: AppUILocalization = .english
    var diagnosticLifecycleID: UUID?
    var onResponderTransition: ((String, Bool) -> Void)?
    var onSoftwareKeyboardSuppressionChanged: ((Bool) -> Void)?
    var onUserRequestedKeyboardDismiss: (() -> Bool)?
    var shouldTreatResignAsUserKeyboardDismiss: (() -> Bool)?
    private var isControllerResponderTransition = false
    private var isUserKeyboardDismissCallbackPending = false

    /// Mirrors `SubtitleMultilineUITextView.suppressesSoftwareKeyboard` —
    /// with a hardware keyboard attached, retention transfers must not flash
    /// the software keyboard either (KEYBOARD_INPUT_SCENES.md).
    var suppressesSoftwareKeyboard = false {
        didSet {
            let _ = logKeyboardLifecycleFunction()
            guard suppressesSoftwareKeyboard != oldValue else { return }
            onSoftwareKeyboardSuppressionChanged?(suppressesSoftwareKeyboard)
            updateHardwareKeyboardInputAssistant()
            if isFirstResponder {
                reloadInputViews()
            }
        }
    }

    private let softwareKeyboardSuppressionView = UIView(frame: .zero)
    private let softwareKeyboardSuppressionAccessoryView = UIView(frame: .zero)
    private var savedLeadingAssistantGroups: [UIBarButtonItemGroup]?
    private var savedTrailingAssistantGroups: [UIBarButtonItemGroup]?
    private var savedAllowsHidingShortcuts: Bool?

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

    override var inputAccessoryView: UIView? {
        get {
            suppressesSoftwareKeyboard
                ? softwareKeyboardSuppressionAccessoryView
                : super.inputAccessoryView
        }
        set {
            super.inputAccessoryView = newValue
        }
    }

    private func updateHardwareKeyboardInputAssistant() {
        if suppressesSoftwareKeyboard {
            if savedLeadingAssistantGroups == nil {
                savedLeadingAssistantGroups = inputAssistantItem.leadingBarButtonGroups
                savedTrailingAssistantGroups = inputAssistantItem.trailingBarButtonGroups
                savedAllowsHidingShortcuts = inputAssistantItem.allowsHidingShortcuts
            }
            inputAssistantItem.leadingBarButtonGroups = []
            inputAssistantItem.trailingBarButtonGroups = []
            inputAssistantItem.allowsHidingShortcuts = true
        } else {
            if let savedLeadingAssistantGroups {
                inputAssistantItem.leadingBarButtonGroups = savedLeadingAssistantGroups
            }
            if let savedTrailingAssistantGroups {
                inputAssistantItem.trailingBarButtonGroups = savedTrailingAssistantGroups
            }
            if let savedAllowsHidingShortcuts {
                inputAssistantItem.allowsHidingShortcuts = savedAllowsHidingShortcuts
            }
            savedLeadingAssistantGroups = nil
            savedTrailingAssistantGroups = nil
            savedAllowsHidingShortcuts = nil
        }
    }

    /// See `SubtitleMultilineUITextView`: a non-typing input-device
    /// connection must restore UIKit's normal full software keyboard in the
    /// same main-actor callback, not wait for a later SwiftUI remount.
    func restoreSystemSoftwareKeyboardInputView() {
        suppressesSoftwareKeyboard = false
        super.inputView = nil
        super.inputAccessoryView = nil
        inputAssistantItem.allowsHidingShortcuts = false
        if isFirstResponder {
            reloadInputViews()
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
        if !isControllerResponderTransition,
           shouldTreatResignAsUserKeyboardDismiss?() == true,
           !isUserKeyboardDismissCallbackPending,
           let onUserRequestedKeyboardDismiss {
            isUserKeyboardDismissCallbackPending = true
            onResponderTransition?(
                "keyboard_retention_field_user_keyboard_hide_requested",
                false
            )
            defer { isUserKeyboardDismissCallbackPending = false }
            guard onUserRequestedKeyboardDismiss() else {
                return false
            }
            let result = super.resignFirstResponder()
            onResponderTransition?(
                "keyboard_retention_field_user_keyboard_hide_forwarded",
                result
            )
            return result
        }
        let result = super.resignFirstResponder()
        onResponderTransition?("keyboard_retention_field_resign_forwarded", result)
        return result
    }

    @discardableResult
    func resignFirstResponderForControllerTransition() -> Bool {
        isControllerResponderTransition = true
        defer { isControllerResponderTransition = false }
        return resignFirstResponder()
    }

    override var keyCommands: [UIKeyCommand]? {
        let returnCommands = KeyboardShortcutCatalog.keyCommandSpecs(host: .subtitleTextInput, availability: .always)
            .compactMap { spec -> UIKeyCommand? in
                let action: Selector
                switch spec.id {
                case "text.return_key": action = #selector(handleReturnKeyCommand)
                case "text.shift_return": action = #selector(handleShiftReturnKeyCommand)
                case "text.document_start": action = #selector(handleDocumentStartKeyCommand)
                case "text.document_end": action = #selector(handleDocumentEndKeyCommand)
                default: return nil
                }
                return KeyboardShortcutCommandFactory.makeCommand(
                    spec: spec, action: action, localization: shortcutLocalization
                )
            }
        let inheritedCommands = (super.keyCommands ?? []).filter { inherited in
            !returnCommands.contains {
                $0.input == inherited.input && $0.modifierFlags == inherited.modifierFlags
            }
        }
        return inheritedCommands + returnCommands
    }

    @objc func handleReturnKeyCommand() {
        onHardwareTextCommand?(.commitAndExitEditing)
    }

    @objc func handleShiftReturnKeyCommand() {
        onHardwareTextCommand?(.commitAndInsertSoftBreak)
    }

    @objc func handleDocumentStartKeyCommand() {
        onVerticalArrow?(false)
    }

    @objc func handleDocumentEndKeyCommand() {
        onVerticalArrow?(true)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        if let key = presses.first?.key {
            if (key.keyCode == .keyboardUpArrow || key.keyCode == .keyboardDownArrow),
               key.modifierFlags.intersection([.shift, .control, .alternate, .command]).isEmpty {
                onVerticalArrow?(key.keyCode == .keyboardDownArrow)
                return
            }
            if let command = SubtitleHardwareTextCommandPolicy.command(
                keyCode: key.keyCode, modifierFlags: key.modifierFlags
            ) {
                switch command {
                case .commitAndExitEditing, .commitAndInsertSoftBreak:
                    onHardwareTextCommand?(command)
                    return
                case .undo, .redo:
                    break
                }
            }
        }
        super.pressesBegan(presses, with: event)
    }

    override func insertText(_ text: String) {
        onInsertedText?(text)
    }

    override func deleteBackward() {
        text = nil
    }
}
