import UIKit
import SwiftUI

enum SubtitleMultilineTextPolicy {
    nonisolated static let maxExplicitLineCount = 20

    nonisolated static func normalizedLineBreaks(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    nonisolated static func explicitLineCount(for text: String) -> Int {
        max(1, normalizedLineBreaks(text).components(separatedBy: "\n").count)
    }

    nonisolated static func clamped(_ text: String, maxLines: Int = maxExplicitLineCount) -> String {
        let resolvedMaxLines = max(1, maxLines)
        let normalized = normalizedLineBreaks(text)
        let parts = normalized.components(separatedBy: "\n")
        guard parts.count > resolvedMaxLines else {
            return normalized
        }
        guard resolvedMaxLines > 1 else {
            return parts.joined(separator: " ")
        }
        var resolved = Array(parts.prefix(resolvedMaxLines - 1))
        resolved.append(parts.dropFirst(resolvedMaxLines - 1).joined(separator: " "))
        return resolved.joined(separator: "\n")
    }

    nonisolated static func clampedToMaxLines(_ text: String) -> String {
        clamped(text, maxLines: maxExplicitLineCount)
    }

    nonisolated static func displayLines(for text: String, maxLines: Int = maxExplicitLineCount) -> [String] {
        let resolvedMaxLines = max(1, maxLines)
        let normalized = clamped(text, maxLines: resolvedMaxLines)
        let parts = normalized.components(separatedBy: "\n")
        guard !parts.isEmpty else { return [""] }
        return Array(parts.prefix(resolvedMaxLines))
    }

    nonisolated static func candidateText(
        replacing range: NSRange,
        in text: String,
        with replacement: String
    ) -> String? {
        let nsText = text as NSString
        guard range.location >= 0,
              range.length >= 0,
              range.location <= nsText.length,
              range.location + range.length <= nsText.length else {
            return nil
        }
        return normalizedLineBreaks(nsText.replacingCharacters(in: range, with: replacement))
    }

    nonisolated static func canReplace(
        range: NSRange,
        in text: String,
        with replacement: String
    ) -> Bool {
        guard let candidate = candidateText(replacing: range, in: text, with: replacement) else {
            return false
        }
        return explicitLineCount(for: candidate) <= maxExplicitLineCount
    }
}

enum SubtitleHardwareEditingExitKeyPolicy {
    static func shouldEndEditing(
        keyCode: UIKeyboardHIDUsage,
        modifierFlags: UIKeyModifierFlags = []
    ) -> Bool {
        switch keyCode {
        case .keyboardEscape:
            return true
        case .keyboardReturnOrEnter:
            return !modifierFlags.contains(.shift)
        default:
            return false
        }
    }
}

enum SubtitleHardwareTextCommand: Equatable, Sendable {
    case commitAndExit
    case commitAndInsertSoftBreak
    case undo
    case redo
}

nonisolated enum SubtitleHardwareTextCommandPolicy {
    static func command(
        keyCode: UIKeyboardHIDUsage,
        modifierFlags: UIKeyModifierFlags = []
    ) -> SubtitleHardwareTextCommand? {
        let hasCommand = modifierFlags.contains(.command)
        let hasUnsupportedCommandModifier =
            !modifierFlags.intersection([.control, .alternate]).isEmpty
        if hasCommand, !hasUnsupportedCommandModifier {
            if keyCode == .keyboardZ {
                return modifierFlags.contains(.shift) ? .redo : .undo
            }
            if keyCode == .keyboardY, !modifierFlags.contains(.shift) {
                return .redo
            }
            return nil
        }

        guard keyCode == .keyboardReturnOrEnter,
              modifierFlags.intersection([.command, .control, .alternate]).isEmpty else {
            return nil
        }
        return modifierFlags.contains(.shift) ? .commitAndInsertSoftBreak : .commitAndExit
    }
}

final class SubtitleMultilineUITextView: UITextView {
    var diagnosticLifecycleID: UUID?
    var diagnosticTextInputID: UUID?
    var onFirstResponderTransition: ((String, Bool) -> Void)?
    var onSoftwareKeyboardSuppressionChanged: ((Bool) -> Void)?
    var onUserRequestedKeyboardDismiss: (() -> Void)?
    var shouldTreatBlockedResignAsUserKeyboardDismiss: (() -> Bool)?
    var onReturnWithoutShift: (() -> Void)?
    var shouldBlockResignFirstResponder: (() -> Bool)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onEscapePressed: (() -> Void)?
    var onTabPressed: (() -> Void)?
    var mirroredCaretRange: NSRange? {
        didSet { setNeedsDisplay() }
    }
    var isShiftOnlyPressActive = false
    var shiftOnlyPressWasChorded = false
    var hardwareTextSelectionAnchorPosition: UITextPosition?
    private var isProgrammaticFocusStateResign = false
    private var isUserKeyboardDismissCallbackPending = false
    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        setupDefaultAttributes()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupDefaultAttributes()
    }

    override var keyCommands: [UIKeyCommand]? {
        let escapeCommand = UIKeyCommand(
            input: UIKeyCommand.inputEscape,
            modifierFlags: [],
            action: #selector(handleEscapeKeyCommand)
        )
        let returnCommand = UIKeyCommand(
            input: "\r",
            modifierFlags: [],
            action: #selector(handleReturnKeyCommand)
        )
        let shiftReturnCommand = UIKeyCommand(
            input: "\r",
            modifierFlags: [.shift],
            action: #selector(handleShiftReturnKeyCommand)
        )
        let undoCommand = UIKeyCommand(
            input: "z",
            modifierFlags: [.command],
            action: #selector(handleUndoSubtitleKeyCommand)
        )
        let standardRedoCommand = UIKeyCommand(
            input: "z",
            modifierFlags: [.command, .shift],
            action: #selector(handleRedoSubtitleKeyCommand)
        )
        let redoAliasCommand = UIKeyCommand(
            input: "y",
            modifierFlags: [.command],
            action: #selector(handleRedoSubtitleKeyCommand)
        )
        let splitNLEClipCommand = UIKeyCommand(
            input: "b",
            modifierFlags: [.command],
            action: #selector(handleSplitNLEClipKeyCommand)
        )
        let trimNLEClipLeadingCommand = UIKeyCommand(
            input: "[",
            modifierFlags: [.alternate],
            action: #selector(handleTrimNLEClipLeadingKeyCommand)
        )
        let trimNLEClipTrailingCommand = UIKeyCommand(
            input: "]",
            modifierFlags: [.alternate],
            action: #selector(handleTrimNLEClipTrailingKeyCommand)
        )
        let moveNLEClipPreviousCommand = UIKeyCommand(
            input: UIKeyCommand.inputLeftArrow,
            modifierFlags: [.command, .alternate],
            action: #selector(handleMoveNLEClipPreviousKeyCommand)
        )
        let moveNLEClipNextCommand = UIKeyCommand(
            input: UIKeyCommand.inputRightArrow,
            modifierFlags: [.command, .alternate],
            action: #selector(handleMoveNLEClipNextKeyCommand)
        )
        let shiftLeftSelectionCommand = UIKeyCommand(
            input: UIKeyCommand.inputLeftArrow,
            modifierFlags: [.shift],
            action: #selector(handleShiftLeftSelectionKeyCommand)
        )
        let shiftRightSelectionCommand = UIKeyCommand(
            input: UIKeyCommand.inputRightArrow,
            modifierFlags: [.shift],
            action: #selector(handleShiftRightSelectionKeyCommand)
        )
        let shiftUpSelectionCommand = UIKeyCommand(
            input: UIKeyCommand.inputUpArrow,
            modifierFlags: [.shift],
            action: #selector(handleShiftUpSelectionKeyCommand)
        )
        let shiftDownSelectionCommand = UIKeyCommand(
            input: UIKeyCommand.inputDownArrow,
            modifierFlags: [.shift],
            action: #selector(handleShiftDownSelectionKeyCommand)
        )
        // A connected iPad keyboard can route Return to the system completion
        // candidate bar before `pressesBegan`. The editor contract is stronger:
        // unmodified Return confirms the current subtitle, while Shift+Return
        // inserts a soft line break inside the current subtitle text.
        returnCommand.wantsPriorityOverSystemBehavior = true
        shiftReturnCommand.wantsPriorityOverSystemBehavior = true
        undoCommand.wantsPriorityOverSystemBehavior = true
        standardRedoCommand.wantsPriorityOverSystemBehavior = true
        redoAliasCommand.wantsPriorityOverSystemBehavior = true
        splitNLEClipCommand.wantsPriorityOverSystemBehavior = true
        trimNLEClipLeadingCommand.wantsPriorityOverSystemBehavior = true
        trimNLEClipTrailingCommand.wantsPriorityOverSystemBehavior = true
        moveNLEClipPreviousCommand.wantsPriorityOverSystemBehavior = true
        moveNLEClipNextCommand.wantsPriorityOverSystemBehavior = true
        shiftLeftSelectionCommand.wantsPriorityOverSystemBehavior = true
        shiftRightSelectionCommand.wantsPriorityOverSystemBehavior = true
        shiftUpSelectionCommand.wantsPriorityOverSystemBehavior = true
        shiftDownSelectionCommand.wantsPriorityOverSystemBehavior = true
        let shiftArrowInputs: Set<String> = [
            UIKeyCommand.inputLeftArrow,
            UIKeyCommand.inputRightArrow,
            UIKeyCommand.inputUpArrow,
            UIKeyCommand.inputDownArrow
        ]
        let inheritedCommands = (super.keyCommands ?? []).filter {
            guard let input = $0.input else { return true }
            return !shiftArrowInputs.contains(input) || $0.modifierFlags != [.shift]
        }
        return inheritedCommands + [
            escapeCommand,
            returnCommand,
            shiftReturnCommand,
            undoCommand,
            standardRedoCommand,
            redoAliasCommand,
            splitNLEClipCommand,
            trimNLEClipLeadingCommand,
            trimNLEClipTrailingCommand,
            moveNLEClipPreviousCommand,
            moveNLEClipNextCommand,
            shiftLeftSelectionCommand,
            shiftRightSelectionCommand,
            shiftUpSelectionCommand,
            shiftDownSelectionCommand
        ]
    }

    @objc private func handleSplitNLEClipKeyCommand() {
        publishNLEClipKeyboardCommand(.splitAtPlayhead)
    }

    @objc private func handleTrimNLEClipLeadingKeyCommand() {
        publishNLEClipKeyboardCommand(.trimLeadingToPlayhead)
    }

    @objc private func handleTrimNLEClipTrailingKeyCommand() {
        publishNLEClipKeyboardCommand(.trimTrailingToPlayhead)
    }

    @objc private func handleMoveNLEClipPreviousKeyCommand() {
        publishNLEClipKeyboardCommand(.movePrevious)
    }

    @objc private func handleMoveNLEClipNextKeyCommand() {
        publishNLEClipKeyboardCommand(.moveNext)
    }

    private func publishNLEClipKeyboardCommand(_ command: NLEClipKeyboardCommand) {
        publishHardwareKeyboardActivity(source: "subtitle_text_nle_clip_\(command.rawValue)")
        NotificationCenter.default.post(
            name: .taptionNLEClipKeyboardCommandRequested,
            object: nil,
            userInfo: ["command": command.rawValue]
        )
    }

    func triggerNLEClipKeyboardCommandForTesting(_ command: NLEClipKeyboardCommand) {
        publishNLEClipKeyboardCommand(command)
    }

    private func setupDefaultAttributes() {
        isEditable = true
        isSelectable = true
        isUserInteractionEnabled = true
    }

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): with a hardware keyboard
    /// attached the on-screen keyboard must never appear. Swapping in a
    /// zero-frame input view keeps first responder, the caret, and hardware
    /// key input while removing only the software keyboard; toggling reloads
    /// the input views so mid-session connect/disconnect switches instantly.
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

    @objc func handleEscapeKeyCommand() {
        handleEscapePress()
    }

    @objc func handleReturnKeyCommand() {
        handleHardwareTextCommand(.commitAndExit)
    }

    @objc func handleShiftReturnKeyCommand() {
        handleHardwareTextCommand(.commitAndInsertSoftBreak)
    }

    @objc func handleUndoSubtitleKeyCommand() {
        handleHardwareTextCommand(.undo)
    }

    @objc func handleRedoSubtitleKeyCommand() {
        handleHardwareTextCommand(.redo)
    }

    @discardableResult
    func moveCursorLeft() -> Bool {
        let currentTextLength = ((text ?? "") as NSString).length
        guard currentTextLength >= 0 else { return false }
        let currentSelection = selectedRange
        if currentSelection.length > 0 {
            selectedRange = NSRange(location: currentSelection.location, length: 0)
            return true
        }
        guard currentSelection.location > 0 else {
            return false
        }
        selectedRange = NSRange(location: currentSelection.location - 1, length: 0)
        return true
    }

    @discardableResult
    func moveCursorRight() -> Bool {
        let currentTextLength = ((text ?? "") as NSString).length
        let currentSelection = selectedRange
        if currentSelection.length > 0 {
            let collapsedLocation = min(currentSelection.location + currentSelection.length, currentTextLength)
            selectedRange = NSRange(location: collapsedLocation, length: 0)
            return true
        }
        guard currentSelection.location < currentTextLength else {
            return false
        }
        selectedRange = NSRange(location: currentSelection.location + 1, length: 0)
        return true
    }

    @discardableResult
    func moveCursorToDocumentStart() -> Bool {
        guard selectedRange != NSRange(location: 0, length: 0) else { return false }
        selectedRange = NSRange(location: 0, length: 0)
        delegate?.textViewDidChangeSelection?(self)
        return true
    }

    @discardableResult
    func moveCursorToDocumentEnd() -> Bool {
        let end = ((text ?? "") as NSString).length
        guard selectedRange != NSRange(location: end, length: 0) else { return false }
        selectedRange = NSRange(location: end, length: 0)
        delegate?.textViewDidChangeSelection?(self)
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        recenterVisibleTextIfNeeded()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        drawExplicitLineBreakMarkers()
        guard !isFirstResponder,
              let mirroredCaretRange,
              let position = position(
                from: beginningOfDocument,
                offset: max(0, mirroredCaretRange.location)
              ) else { return }
        var caret = caretRect(for: position)
        guard caret.origin.x.isFinite,
              caret.origin.y.isFinite,
              caret.size.width.isFinite,
              caret.size.height.isFinite,
              !caret.isNull else { return }
        caret.size.width = max(2, caret.width)
        UIColor(EditorAccentThemeRuntime.currentTheme.alertAccent)
            .withAlphaComponent(0.95)
            .setFill()
        UIRectFill(caret)
    }

    func explicitLineBreakMarkerRects() -> [CGRect] {
        guard let font,
              !(text ?? "").isEmpty,
              bounds.width > 0,
              bounds.height > 0 else {
            return []
        }
        layoutManager.ensureLayout(for: textContainer)
        let source = (text ?? "") as NSString
        let markerFont = UIFont.systemFont(
            ofSize: max(10, font.pointSize * 0.76),
            weight: .medium
        )
        let markerSize = (SubtitleEditorLineWrappingPolicy.explicitLineBreakMarker as NSString)
            .size(withAttributes: [.font: markerFont])
        let maximumMarkerX =
            textContainerInset.left
            + max(0, textContainer.size.width - markerSize.width)
            - contentOffset.x
        var rects: [CGRect] = []

        for characterIndex in 0..<source.length
        where source.character(at: characterIndex) == 10 {
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: characterIndex)
            let usedRect = layoutManager.lineFragmentUsedRect(
                forGlyphAt: glyphIndex,
                effectiveRange: nil
            )
            let originX = min(
                maximumMarkerX,
                textContainerInset.left + usedRect.maxX + 2 - contentOffset.x
            )
            let originY =
                textContainerInset.top
                + usedRect.midY
                - markerSize.height / 2
                - contentOffset.y
            let markerRect = CGRect(
                origin: CGPoint(x: max(0, originX), y: originY),
                size: markerSize
            )
            if markerRect.intersects(bounds) {
                rects.append(markerRect)
            }
        }
        return rects
    }

    private func drawExplicitLineBreakMarkers() {
        guard let font else { return }
        let marker = SubtitleEditorLineWrappingPolicy.explicitLineBreakMarker as NSString
        let markerFont = UIFont.systemFont(
            ofSize: max(10, font.pointSize * 0.76),
            weight: .medium
        )
        let markerColor = (textColor ?? .label).withAlphaComponent(0.58)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: markerFont,
            .foregroundColor: markerColor
        ]
        for markerRect in explicitLineBreakMarkerRects() {
            marker.draw(at: markerRect.origin, withAttributes: attributes)
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let _ = logKeyboardLifecycleFunction()
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        if key.keyCode == .keyboardEscape,
           SubtitleHardwareEditingExitKeyPolicy.shouldEndEditing(
               keyCode: key.keyCode,
               modifierFlags: key.modifierFlags
           ) {
            handleEscapePress()
            return
        }

        if let command = SubtitleHardwareTextCommandPolicy.command(
            keyCode: key.keyCode,
            modifierFlags: key.modifierFlags
        ) {
            if isShiftOnlyPressActive {
                shiftOnlyPressWasChorded = true
            }
            handleHardwareTextCommand(command)
            return
        }

        // Owner (07-19): F2 enters subtitle editing only. Once a text view owns
        // the hardware keyboard, editing can end only through Enter or Escape.
        if key.keyCode == .keyboardF2 {
            publishHardwareKeyboardActivity(source: "subtitle_text_f2_ignored_while_editing")
            return
        }

        if key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
            guard !isShiftOnlyPressActive else { return }
            isShiftOnlyPressActive = true
            shiftOnlyPressWasChorded = false
            publishHardwareKeyboardActivity(source: "subtitle_text_shift_slice_candidate")
            return
        }
        if isShiftOnlyPressActive {
            shiftOnlyPressWasChorded = true
        }

        if let selectionDirection = SubtitleHardwareTextSelectionPolicy.direction(
            keyCode: key.keyCode,
            modifierFlags: key.modifierFlags
        ) {
            let source: String
            switch selectionDirection {
            case .characterBackward:
                source = "subtitle_text_shift_left_selection"
            case .characterForward:
                source = "subtitle_text_shift_right_selection"
            case .documentStart:
                source = "subtitle_text_shift_up_select_start"
            case .documentEnd:
                source = "subtitle_text_shift_down_select_end"
            }
            handleHardwareTextSelection(selectionDirection, source: source)
            return
        }

        resetHardwareTextSelectionAnchor()
        publishHardwareKeyboardActivity(source: "subtitle_text_press")

        if key.keyCode == .keyboardTab {
            onTabPressed?()
            return
        }

        if key.keyCode == .keyboardUpArrow {
            moveCursorToDocumentStart()
            return
        }

        if key.keyCode == .keyboardDownArrow {
            moveCursorToDocumentEnd()
            return
        }

        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var forwards: Set<UIPress> = []
        for press in presses {
            guard let key = press.key else {
                forwards.insert(press)
                continue
            }
            if key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
                let shouldSlice = isShiftOnlyPressActive && !shiftOnlyPressWasChorded
                isShiftOnlyPressActive = false
                shiftOnlyPressWasChorded = false
                resetHardwareTextSelectionAnchor()
                if shouldSlice {
                    NotificationCenter.default.post(
                        name: .taptionSubtitleSliceShortcutRequested,
                        object: nil
                    )
                }
            } else {
                forwards.insert(press)
            }
        }
        if !forwards.isEmpty {
            super.pressesEnded(forwards, with: event)
        }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        isShiftOnlyPressActive = false
        shiftOnlyPressWasChorded = false
        resetHardwareTextSelectionAnchor()
        super.pressesCancelled(presses, with: event)
    }

    func isCursorOnFirstLine() -> Bool {
        let range = self.selectedRange
        guard range.location != NSNotFound else { return true }
        let index = range.location
        let totalLength = ((self.text ?? "") as NSString).length
        guard totalLength > 0 else { return true }
        guard index > 0 else { return true }
        
        let safeIndex = min(index, totalLength - 1)
        let glyphIndex = self.layoutManager.glyphIndexForCharacter(at: safeIndex)
        var lineRange = NSRange()
        _ = self.layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: &lineRange)
        
        return lineRange.location == 0
    }

    func isCursorOnLastLine() -> Bool {
        let range = self.selectedRange
        guard range.location != NSNotFound else { return true }
        let index = range.location
        let totalLength = ((self.text ?? "") as NSString).length
        guard totalLength > 0 else { return true }
        guard index < totalLength else { return true }
        
        let safeIndex = min(index, totalLength - 1)
        let glyphIndex = self.layoutManager.glyphIndexForCharacter(at: safeIndex)
        var lineRange = NSRange()
        _ = self.layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: &lineRange)
        
        return (lineRange.location + lineRange.length) >= totalLength
    }

    override func becomeFirstResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        let result = super.becomeFirstResponder()
        onFirstResponderTransition?("become_first_responder_forwarded", result)
        return result
    }

    override func resignFirstResponder() -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if shouldBlockResignFirstResponder?() == true {
            if !isProgrammaticFocusStateResign,
               shouldTreatBlockedResignAsUserKeyboardDismiss?() == true,
               !isUserKeyboardDismissCallbackPending,
               let onUserRequestedKeyboardDismiss {
                isUserKeyboardDismissCallbackPending = true
                onFirstResponderTransition?(
                    "resign_first_responder_user_keyboard_hide_requested",
                    false
                )
                DispatchQueue.main.async { [weak self] in
                    self?.isUserKeyboardDismissCallbackPending = false
                    onUserRequestedKeyboardDismiss()
                }
                return false
            }
            onFirstResponderTransition?("resign_first_responder_blocked", false)
            return false
        }
        let result = super.resignFirstResponder()
        onFirstResponderTransition?("resign_first_responder_forwarded", result)
        return result
    }

    /// SwiftUI focus synchronization is app-owned and must not be mistaken for
    /// the iPad keyboard's user hide key. The normal override remains the
    /// system/user entry point; this wrapper marks the one programmatic call.
    @discardableResult
    func resignFirstResponderForFocusStateUpdate() -> Bool {
        isProgrammaticFocusStateResign = true
        defer { isProgrammaticFocusStateResign = false }
        return resignFirstResponder()
    }

    private func handleEscapePress() {
        let _ = logKeyboardLifecycleFunction()
        publishHardwareKeyboardActivity(source: "subtitle_text_escape")
        onEscapePressed?()
    }

    private func handleHardwareTextCommand(_ command: SubtitleHardwareTextCommand) {
        switch command {
        case .commitAndExit:
            publishHardwareKeyboardActivity(source: "subtitle_text_return_key_command")
            onReturnWithoutShift?()
        case .commitAndInsertSoftBreak:
            shiftOnlyPressWasChorded = true
            publishHardwareKeyboardActivity(source: "subtitle_text_shift_return_soft_break")
            _ = insertSoftBreakAtSelection()
        case .undo:
            publishHardwareKeyboardActivity(source: "subtitle_text_undo")
            NotificationCenter.default.post(
                name: .taptionSubtitleUndoRequested,
                object: nil
            )
        case .redo:
            publishHardwareKeyboardActivity(source: "subtitle_text_redo")
            NotificationCenter.default.post(
                name: .taptionSubtitleRedoRequested,
                object: nil
            )
        }
    }

    func publishHardwareKeyboardActivity(source: String) {
        let _ = logKeyboardLifecycleFunction()
        NotificationCenter.default.post(
            name: .taptionHardwareKeyboardActivity,
            object: nil,
            userInfo: ["source": source]
        )
    }

    func clearKeyboardCallbacks() {
        resetHardwareTextSelectionAnchor()
        onReturnWithoutShift = nil
        shouldBlockResignFirstResponder = nil
        onUserRequestedKeyboardDismiss = nil
        shouldTreatBlockedResignAsUserKeyboardDismiss = nil
        onMoveUp = nil
        onMoveDown = nil
        onEscapePressed = nil
        onTabPressed = nil
        onFirstResponderTransition = nil
        onSoftwareKeyboardSuppressionChanged = nil
    }

    @discardableResult
    func insertSoftBreakAtSelection() -> Bool {
        let currentText = text ?? ""
        let range = selectedRange
        guard SubtitleMultilineTextPolicy.canReplace(range: range, in: currentText, with: "\n"),
              let candidate = SubtitleMultilineTextPolicy.candidateText(
                replacing: range,
                in: currentText,
                with: "\n"
              ) else {
            return false
        }
        text = candidate
        selectedRange = NSRange(location: range.location + 1, length: 0)
        setNeedsDisplay()
        delegate?.textViewDidChange?(self)
        delegate?.textViewDidChangeSelection?(self)
        return true
    }

    private func recenterVisibleTextIfNeeded() {
        guard bounds.width > 0, bounds.height > 0 else { return }

        let fittedHeight = max(
            font?.lineHeight ?? 0,
            sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
                - textContainerInset.top
                - textContainerInset.bottom
        )
        let verticalInset = max(0, floor((bounds.height - fittedHeight) / 2))
        let centeredInset = UIEdgeInsets(top: verticalInset, left: 0, bottom: verticalInset, right: 0)

        guard textContainerInset != centeredInset else {
            return
        }
        textContainerInset = centeredInset
    }
}
