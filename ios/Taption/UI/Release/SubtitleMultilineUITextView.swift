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

/// Owner 2026-07-29 (edit-mode overlay). Whether a `deleteBackward()` is the
/// "join with the line above" gesture rather than an ordinary character delete.
///
/// Pulled out of the text view so the boundary condition is testable without
/// UIKit: only a **collapsed** caret at offset 0 qualifies. `(0, 1)` — deleting
/// the first character — must stay an ordinary delete, and a non-empty
/// selection anchored at 0 is a replace.
nonisolated enum SubtitleTextDocumentStartDeletePolicy {
    static func consumesDeleteBackward(
        selectedRange: NSRange,
        hasHandler: Bool
    ) -> Bool {
        hasHandler && selectedRange.location == 0 && selectedRange.length == 0
    }
}

enum SubtitleHardwareTextCommand: Equatable, Sendable {
    case commitAndExitEditing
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

        guard keyCode == .keyboardReturnOrEnter || keyCode == .keypadEnter,
              modifierFlags.intersection([.command, .control, .alternate]).isEmpty else {
            return nil
        }
        return modifierFlags.contains(.shift)
            ? .commitAndInsertSoftBreak
            : .commitAndExitEditing
    }
}

final class SubtitleMultilineUITextView: UITextView {
    // Keep focus/selectability while the parent temporarily blocks text edits.
    // Direct hardware mutations must obey the same lock as the delegate path.
    var isInputLocked = false
    var onEditingDiagnostic: ((String, [String: AutomationLogValue]) -> Void)?
    var onFirstResponderTransition: ((String, Bool) -> Void)?
    var onSoftwareKeyboardSuppressionChanged: ((Bool) -> Void)?
    /// Returns true when the typed Hide intent was accepted synchronously and
    /// this responder must immediately forward the UIKit resignation itself.
    var onUserRequestedKeyboardDismiss: (() -> Bool)?
    var shouldTreatBlockedResignAsUserKeyboardDismiss: (() -> Bool)?
    var onReturnWithoutShift: (() -> Void)?
    /// Owner 2026-07-29 (edit-mode overlay, vscode contract): a Backspace with a
    /// collapsed caret at offset 0 merges the subtitle into its predecessor
    /// instead of deleting nothing. Returning `true` means the host consumed it.
    ///
    /// `deleteBackward()` is the override rather than
    /// `textView(_:shouldChangeTextIn:replacementText:)` because UIKit does not
    /// reliably consult the delegate when the deletion range is empty — the very
    /// case this contract is about. `deleteBackward()` is called for both the
    /// software and the hardware keyboard.
    var onDeleteBackwardAtDocumentStart: (() -> Bool)?
    var shouldBlockResignFirstResponder: (() -> Bool)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onEscapePressed: (() -> Void)?
    var onTabPressed: (() -> Void)?
    var mirroredCaretRange: NSRange? {
        didSet { setNeedsDisplay() }
    }
    var proofreadingRanges: [NSRange] = [] {
        didSet {
            if proofreadingRanges != oldValue { setNeedsDisplay() }
        }
    }
    var proofreadingUnderlineColor: UIColor = .clear {
        didSet {
            if !proofreadingUnderlineColor.isEqual(oldValue) { setNeedsDisplay() }
        }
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

    /// Binding id → the `@objc` handler on this text view.
    ///
    /// Chords are declared once in `KeyboardShortcutCatalog`; this table only
    /// routes them. `SubtitleTextInputCatalogWiringTests` asserts these keys equal
    /// `KeyboardShortcutCatalog.bindingIDs(host: .subtitleTextInput)`.
    static func selector(forBindingID id: String) -> Selector? {
        if id.hasPrefix("override.subtitleTextInput.") {
            return #selector(handleRemappedShortcutKeyCommand(_:))
        }
        switch id {
        case "text.escape": return #selector(handleEscapeKeyCommand)
        case "text.return_key": return #selector(handleReturnKeyCommand)
        case "text.shift_return": return #selector(handleShiftReturnKeyCommand)
        case "text.undo": return #selector(handleUndoSubtitleKeyCommand)
        case "text.redo": return #selector(handleRedoSubtitleKeyCommand)
        case "text.redo_alias": return #selector(handleRedoSubtitleKeyCommand)
        case "text.split_clip": return #selector(handleSplitNLEClipKeyCommand)
        case "text.trim_clip_leading": return #selector(handleTrimNLEClipLeadingKeyCommand)
        case "text.trim_clip_trailing": return #selector(handleTrimNLEClipTrailingKeyCommand)
        case "text.move_clip_previous": return #selector(handleMoveNLEClipPreviousKeyCommand)
        case "text.move_clip_next": return #selector(handleMoveNLEClipNextKeyCommand)
        case "text.shift_up": return #selector(handleShiftUpSelectionKeyCommand)
        case "text.shift_down": return #selector(handleShiftDownSelectionKeyCommand)
        case "text.merge_previous": return #selector(handleMergePreviousSubtitleKeyCommand)
        case "text.merge_next": return #selector(handleMergeNextSubtitleKeyCommand)
        case "text.document_start": return #selector(handleDocumentStartKeyCommand)
        case "text.document_end": return #selector(handleDocumentEndKeyCommand)
        default: return nil
        }
    }

    /// Language for the ⌘-HUD `discoverabilityTitle`s.
    var shortcutLocalization: AppUILocalization = .english
    var keyboardShortcutOverrides: [KeyboardShortcutCatalog.Override] = []

    override var keyCommands: [UIKeyCommand]? {
        // A connected iPad keyboard can route Return to the system completion
        // candidate bar before `pressesBegan`. The editor contract is stronger:
        // unmodified Return confirms the current subtitle, while Shift+Return
        // inserts a soft line break inside the current subtitle text. That is
        // `wantsPriorityOverSystemBehavior` on the catalog binding, not here.
        let catalogCommands = KeyboardShortcutCatalog
            .effectiveKeyCommandSpecs(
                host: .subtitleTextInput,
                availability: .always,
                overrides: keyboardShortcutOverrides
            )
            .compactMap { spec -> UIKeyCommand? in
                guard let action = Self.selector(forBindingID: spec.id) else { return nil }
                return KeyboardShortcutCommandFactory.makeCommand(
                    spec: spec,
                    action: action,
                    localization: shortcutLocalization
                )
            }
        // One command owns each chord. Inherited text-system Return/Shift+Return
        // and selection commands must not precede the catalog's explicit route.
        let inheritedCommands = (super.keyCommands ?? []).filter { inherited in
            !catalogCommands.contains {
                $0.input == inherited.input && $0.modifierFlags == inherited.modifierFlags
            }
        }
        return inheritedCommands + catalogCommands
    }

    @objc private func handleRemappedShortcutKeyCommand(_ command: UIKeyCommand) {
        guard let actionID = KeyboardShortcutCatalog.actionID(
            forInput: command.input,
            modifiers: command.modifierFlags,
            in: keyboardShortcutOverrides
        ), KeyboardShortcutCatalog.isOverrideAvailable(
            actionID: actionID,
            host: .subtitleTextInput,
            availability: .always
        ) else { return }
        if actionID == "move_subtitle_start" {
            handleDocumentStartKeyCommand()
            return
        }
        if actionID == "move_subtitle_end" {
            handleDocumentEndKeyCommand()
            return
        }
        NotificationCenter.default.post(
            name: .taptionRemappableKeyboardShortcutRequested,
            object: self,
            userInfo: ["actionID": actionID]
        )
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

    /// Clears every custom responder view so a pointer-only connection always
    /// returns to UIKit's full system keyboard route. This deliberately lives
    /// on the UITextView because `inputView`'s backing storage is not exposed
    /// to the controller.
    func restoreSystemSoftwareKeyboardInputView() {
        suppressesSoftwareKeyboard = false
        super.inputView = nil
        super.inputAccessoryView = nil
        inputAssistantItem.allowsHidingShortcuts = false
        if isFirstResponder {
            reloadInputViews()
        }
    }

    @objc func handleEscapeKeyCommand() {
        handleEscapePress()
    }

    @objc func handleReturnKeyCommand() {
        handleHardwareTextCommand(
            isShiftOnlyPressActive ? .commitAndInsertSoftBreak : .commitAndExitEditing
        )
    }

    @objc func handleShiftReturnKeyCommand() {
        handleHardwareTextCommand(.commitAndInsertSoftBreak)
    }

    @objc func handleDocumentStartKeyCommand() {
        _ = handleHardwareVerticalArrow(keyCode: .keyboardUpArrow)
    }

    @objc func handleDocumentEndKeyCommand() {
        _ = handleHardwareVerticalArrow(keyCode: .keyboardDownArrow)
    }

    /// Both UIKit key-command and raw-press routes own the caret in this text
    /// view. First press commits IME marked text or moves to the start/end edge;
    /// pressing again while already collapsed at that edge requests adjacent
    /// segment navigation when `allowsAdjacentRowNavigation` is enabled.
    @discardableResult
    func handleHardwareVerticalArrow(
        keyCode: UIKeyboardHIDUsage,
        modifierFlags: UIKeyModifierFlags = [],
        allowsAdjacentRowNavigation: Bool = true
    ) -> Bool {
        guard keyCode == .keyboardUpArrow || keyCode == .keyboardDownArrow,
              modifierFlags.intersection([.shift, .control, .alternate, .command]).isEmpty else {
            return false
        }
        guard isEditable, isSelectable else { return true }
        resetHardwareTextSelectionAnchor()
        let hadMarkedText = markedTextRange != nil
        if hadMarkedText {
            unmarkText()
            delegate?.textViewDidChange?(self)
        }
        let towardEnd = keyCode == .keyboardDownArrow
        let moved = towardEnd ? moveCursorToDocumentEnd() : moveCursorToDocumentStart()
        scrollRangeToVisible(selectedRange)
        publishHardwareKeyboardActivity(
            source: towardEnd ? "subtitle_text_down_document_end" : "subtitle_text_up_document_start"
        )
        if !hadMarkedText && !moved && allowsAdjacentRowNavigation {
            if towardEnd {
                onMoveDown?()
            } else {
                onMoveUp?()
            }
        }
        return true
    }

    override func insertText(_ text: String) {
        if consumeTextSystemShiftReturn(replacing: selectedRange, with: text) {
            return
        }
        // IME/text-system input need not pass through pressesBegan. A character
        // typed with Shift held must also cancel the Shift-only slice shortcut.
        if isShiftOnlyPressActive, !text.isEmpty {
            shiftOnlyPressWasChorded = true
        }
        super.insertText(text)
    }

    /// Covers UIKit replacement callbacks that bypass the key-command route.
    /// Consume even a rejected (20-line limit/locked) break so it cannot split
    /// a subtitle or trigger the Shift-only shortcut on key release.
    func consumeTextSystemShiftReturn(replacing range: NSRange, with replacement: String) -> Bool {
        guard isShiftOnlyPressActive,
              SubtitleMultilineTextPolicy.normalizedLineBreaks(replacement) == "\n" else {
            return false
        }
        shiftOnlyPressWasChorded = true
        publishHardwareKeyboardActivity(source: "subtitle_text_shift_return_soft_break")
        _ = insertSoftBreak(replacing: range)
        return true
    }

    @objc func handleUndoSubtitleKeyCommand() {
        handleHardwareTextCommand(.undo)
    }

    @objc func handleRedoSubtitleKeyCommand() {
        handleHardwareTextCommand(.redo)
    }

    @discardableResult
    func moveCursorLeft() -> Bool {
        let currentText = (text ?? "") as NSString
        let currentSelection = selectedRange
        guard currentSelection.location <= currentText.length else { return false }
        if currentSelection.length > 0 {
            selectedRange = NSRange(location: currentSelection.location, length: 0)
            return true
        }
        guard currentSelection.location > 0 else {
            return false
        }
        let character = currentText.rangeOfComposedCharacterSequence(at: currentSelection.location - 1)
        selectedRange = NSRange(location: character.location, length: 0)
        return true
    }

    @discardableResult
    func moveCursorRight() -> Bool {
        let currentText = (text ?? "") as NSString
        let currentTextLength = currentText.length
        let currentSelection = selectedRange
        guard currentSelection.location <= currentTextLength else { return false }
        if currentSelection.length > 0 {
            let collapsedLocation = currentSelection.location
                + min(currentSelection.length, currentTextLength - currentSelection.location)
            selectedRange = NSRange(location: collapsedLocation, length: 0)
            return true
        }
        guard currentSelection.location < currentTextLength else {
            return false
        }
        let character = currentText.rangeOfComposedCharacterSequence(at: currentSelection.location)
        selectedRange = NSRange(location: NSMaxRange(character), length: 0)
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

    override func deleteBackward() {
        if SubtitleTextDocumentStartDeletePolicy.consumesDeleteBackward(
            selectedRange: selectedRange,
            hasHandler: onDeleteBackwardAtDocumentStart != nil
        ), onDeleteBackwardAtDocumentStart?() == true {
            publishHardwareKeyboardActivity(source: "subtitle_text_merge_with_previous")
            return
        }
        super.deleteBackward()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        recenterVisibleTextIfNeeded()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        drawExplicitLineBreakMarkers()
        drawProofreadingUnderlines()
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

    func proofreadingRect(for characterRange: NSRange) -> CGRect? {
        let rects = proofreadingRects(for: characterRange)
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }

    func proofreadingRects(for characterRange: NSRange) -> [CGRect] {
        let sourceLength = ((text ?? "") as NSString).length
        guard characterRange.location != NSNotFound,
              characterRange.length > 0,
              characterRange.location >= 0,
              NSMaxRange(characterRange) <= sourceLength else {
            return []
        }
        layoutManager.ensureLayout(for: textContainer)
        let glyphRange = layoutManager.glyphRange(
            forCharacterRange: characterRange,
            actualCharacterRange: nil
        )
        guard glyphRange.length > 0 else { return [] }
        var rects: [CGRect] = []
        layoutManager.enumerateLineFragments(
            forGlyphRange: glyphRange
        ) { [weak self] _, _, _, lineGlyphRange, _ in
            guard let self else { return }
            let visibleGlyphRange = NSIntersectionRange(glyphRange, lineGlyphRange)
            guard visibleGlyphRange.length > 0 else { return }
            let rect = self.layoutManager.boundingRect(
                forGlyphRange: visibleGlyphRange,
                in: self.textContainer
            ).offsetBy(
                dx: self.textContainerInset.left - self.contentOffset.x,
                dy: self.textContainerInset.top - self.contentOffset.y
            )
            guard rect.width > 0, rect.height > 0, rect.intersects(self.bounds) else {
                return
            }
            rects.append(rect)
        }
        return rects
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

    private func drawProofreadingUnderlines() {
        guard !proofreadingRanges.isEmpty,
              proofreadingUnderlineColor.cgColor.alpha > 0,
              let context = UIGraphicsGetCurrentContext() else {
            return
        }
        context.saveGState()
        context.setStrokeColor(proofreadingUnderlineColor.cgColor)
        context.setLineWidth(SubtitleProofreadingUnderlineGeometry.lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for range in proofreadingRanges {
            for rect in proofreadingRects(for: range) {
                context.addPath(
                    SubtitleProofreadingUnderlineGeometry.path(under: rect)
                )
                context.strokePath()
            }
        }
        context.restoreGState()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let _ = logKeyboardLifecycleFunction()
        recordControlKeyDiagnostics(presses, phase: "hardware_began")
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        if key.keyCode == .keyboardEscape {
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

        // F2 enters editing only; repeating it preserves the current session.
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

        if let targetPrevious = SubtitleHardwareMergeShortcutPolicy.targetPrevious(
            keyCode: key.keyCode, modifierFlags: key.modifierFlags
        ), !keyboardShortcutOverrides.contains(where: {
            $0.actionID == (targetPrevious ? "merge_previous" : "merge_next")
        }) {
            requestNeighborMergeFromHardwareKeyboard(targetPrevious: targetPrevious)
            return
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

        if handleHardwareVerticalArrow(keyCode: key.keyCode, modifierFlags: key.modifierFlags) {
            return
        }

        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        recordControlKeyDiagnostics(presses, phase: "hardware_ended")
        var forwards: Set<UIPress> = []
        for press in presses {
            guard let key = press.key else {
                forwards.insert(press)
                continue
            }
            if key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
                let shouldSlice = isShiftOnlyPressActive
                    && !shiftOnlyPressWasChorded
                    && !keyboardShortcutOverrides.contains(where: { $0.actionID == "slice_subtitle" })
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
        recordControlKeyDiagnostics(presses, phase: "hardware_cancelled")
        isShiftOnlyPressActive = false
        shiftOnlyPressWasChorded = false
        resetHardwareTextSelectionAnchor()
        super.pressesCancelled(presses, with: event)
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
                defer { isUserKeyboardDismissCallbackPending = false }
                guard onUserRequestedKeyboardDismiss() else {
                    return false
                }
                // The terminal mode transition was published by the typed Hide
                // route above. Forward UIKit's original request in this same
                // responder call rather than waiting for another run-loop turn.
                let result = super.resignFirstResponder()
                if result {
                    isShiftOnlyPressActive = false
                    shiftOnlyPressWasChorded = false
                }
                onFirstResponderTransition?(
                    "resign_first_responder_user_keyboard_hide_forwarded",
                    result
                )
                return result
            }
            onFirstResponderTransition?("resign_first_responder_blocked", false)
            return false
        }
        let result = super.resignFirstResponder()
        if result {
            // A popup can receive the Shift release after taking focus. The
            // outgoing editor must not carry that held key into its next visit.
            isShiftOnlyPressActive = false
            shiftOnlyPressWasChorded = false
        }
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
        HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.escapeActionID)
        publishHardwareKeyboardActivity(source: "subtitle_text_escape")
        onEscapePressed?()
    }

    private func handleHardwareTextCommand(_ command: SubtitleHardwareTextCommand) {
        switch command {
        case .commitAndExitEditing:
            HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.commitTextActionID)
            publishHardwareKeyboardActivity(source: "subtitle_text_return_key_command")
            if markedTextRange != nil {
                unmarkText()
                delegate?.textViewDidChange?(self)
            }
            onReturnWithoutShift?()
        case .commitAndInsertSoftBreak:
            shiftOnlyPressWasChorded = true
            HelpPracticeSignalLedger.shared.recordShortcut(HelpShortcutPractice.softBreakActionID)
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
        onEditingDiagnostic?("hardware_action", ["action": .string(source)])
        NotificationCenter.default.post(
            name: .taptionHardwareKeyboardActivity,
            object: nil,
            userInfo: ["source": source]
        )
    }

    func clearKeyboardCallbacks() {
        resetHardwareTextSelectionAnchor()
        onEditingDiagnostic = nil
        onReturnWithoutShift = nil
        onDeleteBackwardAtDocumentStart = nil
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
        insertSoftBreak(replacing: selectedRange)
    }

    private func insertSoftBreak(replacing range: NSRange) -> Bool {
        guard !isInputLocked else {
            onEditingDiagnostic?("soft_break_result", ["outcome": .string("input_locked")])
            return false
        }
        guard isEditable else {
            onEditingDiagnostic?("soft_break_result", ["outcome": .string("not_editable")])
            return false
        }
        let currentText = text ?? ""
        guard SubtitleMultilineTextPolicy.canReplace(range: range, in: currentText, with: "\n"),
              let candidate = SubtitleMultilineTextPolicy.candidateText(
                replacing: range,
                in: currentText,
                with: "\n"
              ) else {
            onEditingDiagnostic?("soft_break_result", ["outcome": .string("invalid_range_or_line_limit")])
            return false
        }
        if markedTextRange != nil { unmarkText() }
        resetHardwareTextSelectionAnchor()
        text = candidate
        selectedRange = NSRange(location: range.location + 1, length: 0)
        setNeedsDisplay()
        delegate?.textViewDidChange?(self)
        delegate?.textViewDidChangeSelection?(self)
        onEditingDiagnostic?("soft_break_result", ["outcome": .string("applied")])
        return true
    }

    private func recordControlKeyDiagnostics(_ presses: Set<UIPress>, phase: String) {
        guard let onEditingDiagnostic else { return }
        for press in presses {
            guard let key = press.key else { continue }
            // Never record printable key values, character strings or their
            // HID codes: successive records must not reconstruct typed text.
            switch key.keyCode {
            case .keyboardReturnOrEnter, .keypadEnter, .keyboardEscape,
                 .keyboardF2, .keyboardTab, .keyboardDeleteOrBackspace,
                 .keyboardDeleteForward, .keyboardLeftArrow, .keyboardRightArrow,
                 .keyboardUpArrow, .keyboardDownArrow,
                 .keyboardLeftShift, .keyboardRightShift:
                onEditingDiagnostic(phase, [
                    "key_code": .int(Int(key.keyCode.rawValue)),
                    "modifier_flags": .int(Int(key.modifierFlags.rawValue))
                ])
            default:
                break
            }
        }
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
