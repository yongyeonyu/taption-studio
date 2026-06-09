import SwiftUI
import UIKit

enum SubtitleMultilineTextPolicy {
    static let maxExplicitLineCount = 20

    static func normalizedLineBreaks(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    static func explicitLineCount(for text: String) -> Int {
        max(1, normalizedLineBreaks(text).components(separatedBy: "\n").count)
    }

    static func clamped(_ text: String, maxLines: Int = maxExplicitLineCount) -> String {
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

    static func clampedToMaxLines(_ text: String) -> String {
        clamped(text, maxLines: maxExplicitLineCount)
    }

    static func displayLines(for text: String, maxLines: Int = maxExplicitLineCount) -> [String] {
        let resolvedMaxLines = max(1, maxLines)
        let normalized = clamped(text, maxLines: resolvedMaxLines)
        let parts = normalized.components(separatedBy: "\n")
        guard !parts.isEmpty else { return [""] }
        return Array(parts.prefix(resolvedMaxLines))
    }

    static func candidateText(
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

    static func canReplace(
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

struct SubtitleMultilineTextInputView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool

    let font: UIFont
    let textColor: Color
    var textAlignment: NSTextAlignment = .left
    let accessibilityIdentifier: String
    var keyboardNavigationController: EditorTextInputNavigationController?
    var keyboardNavigationMode: KeyboardNavigationOverlayMode?
    var keyboardNavigationSegmentID: UUID?
    var onReturnWithoutShift: () -> Void = {}
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onEscape: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SubtitleMultilineUITextView {
        let textView = SubtitleMultilineUITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.isOpaque = false
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.maximumNumberOfLines = SubtitleMultilineTextPolicy.maxExplicitLineCount
        textView.textContainer.lineBreakMode = .byTruncatingTail
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.smartDashesType = .no
        textView.smartQuotesType = .no
        textView.keyboardDismissMode = .none
        textView.returnKeyType = .default
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        textView.accessibilityIdentifier = accessibilityIdentifier
        textView.onReturnWithoutShift = {
            context.coordinator.parent.onReturnWithoutShift()
        }
        textView.onMoveUp = {
            context.coordinator.parent.onMoveUp?()
        }
        textView.onMoveDown = {
            context.coordinator.parent.onMoveDown?()
        }
        textView.onEscape = {
            context.coordinator.parent.onEscape?()
        }
        return textView
    }

    func updateUIView(_ uiView: SubtitleMultilineUITextView, context: Context) {
        context.coordinator.parent = self
        uiView.font = font
        uiView.textColor = UIColor(textColor)
        uiView.textAlignment = textAlignment
        uiView.accessibilityIdentifier = accessibilityIdentifier
        uiView.onReturnWithoutShift = {
            context.coordinator.parent.onReturnWithoutShift()
        }
        uiView.onMoveUp = {
            context.coordinator.parent.onMoveUp?()
        }
        uiView.onMoveDown = {
            context.coordinator.parent.onMoveDown?()
        }
        uiView.onEscape = {
            context.coordinator.parent.onEscape?()
        }
        if let keyboardNavigationController = keyboardNavigationController,
           let keyboardNavigationSegmentID = keyboardNavigationSegmentID {
            uiView.shouldBlockResignFirstResponder = {
                keyboardNavigationController.shouldBlockKeyboardResignDuringNavigation(
                    for: keyboardNavigationSegmentID
                )
            }
        } else {
            uiView.shouldBlockResignFirstResponder = nil
        }

        let clampedText = SubtitleMultilineTextPolicy.clampedToMaxLines(text)
        if uiView.text != clampedText {
            uiView.text = clampedText
        }
        if text != clampedText {
            DispatchQueue.main.async {
                text = clampedText
            }
        }

        if isFocused, !uiView.isFirstResponder {
            DispatchQueue.main.async {
                guard context.coordinator.parent.isFocused else { return }
                if uiView.window != nil, uiView.becomeFirstResponder() {
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    guard context.coordinator.parent.isFocused,
                          !uiView.isFirstResponder,
                          uiView.window != nil else { return }
                    uiView.becomeFirstResponder()
                }
            }
        } else if !isFocused, uiView.isFirstResponder {
            _ = uiView.resignFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SubtitleMultilineTextInputView

        init(parent: SubtitleMultilineTextInputView) {
            self.parent = parent
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused = true
            if let textView = textView as? SubtitleMultilineUITextView,
               let keyboardNavigationController = parent.keyboardNavigationController,
               let keyboardNavigationMode = parent.keyboardNavigationMode,
               let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID {
                keyboardNavigationController.register(
                    textView: textView,
                    mode: keyboardNavigationMode,
                    segmentID: keyboardNavigationSegmentID
                )
                keyboardNavigationController.completeSubtitleEditorTransferIfNeeded(
                    focusedSegmentID: keyboardNavigationSegmentID
                )
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.isFocused = false
            if let textView = textView as? SubtitleMultilineUITextView,
               let keyboardNavigationController = parent.keyboardNavigationController,
               let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID {
                keyboardNavigationController.unregister(
                    textView: textView,
                    segmentID: keyboardNavigationSegmentID
                )
            }
        }

        func textViewDidChange(_ textView: UITextView) {
            let clamped = SubtitleMultilineTextPolicy.clampedToMaxLines(textView.text)
            if clamped != textView.text {
                let oldSelection = textView.selectedRange
                textView.text = clamped
                textView.selectedRange = NSRange(
                    location: min(oldSelection.location, (clamped as NSString).length),
                    length: 0
                )
            }
            parent.text = clamped
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText replacement: String
        ) -> Bool {
            if textView.text == AppUIStrings.newSubtitleText {
                textView.text = replacement
                textView.selectedRange = NSRange(location: (replacement as NSString).length, length: 0)
                textViewDidChange(textView)
                return false
            }
            guard replacement.contains("\n") || replacement.contains("\r") || replacement.contains("\u{2028}") else {
                return true
            }
            let existing = textView.text ?? ""
            if SubtitleMultilineTextPolicy.canReplace(range: range, in: existing, with: replacement) {
                return true
            }
            if let candidate = SubtitleMultilineTextPolicy.candidateText(
                replacing: range,
                in: existing,
                with: replacement
            ) {
                textView.text = SubtitleMultilineTextPolicy.clampedToMaxLines(candidate)
                textViewDidChange(textView)
            }
            return false
        }

    }
}

final class SubtitleMultilineUITextView: UITextView {
    var onReturnWithoutShift: (() -> Void)?
    var shouldBlockResignFirstResponder: (() -> Bool)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?
    var onEscape: (() -> Void)?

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

    override func layoutSubviews() {
        super.layoutSubviews()
        recenterVisibleTextIfNeeded()
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let press = presses.first,
              let key = press.key else {
            super.pressesBegan(presses, with: event)
            return
        }

        let keyCode = key.keyCode

        if keyCode == .keyboardEscape {
            onEscape?()
            return
        }

        if key.keyCode == .keyboardReturnOrEnter {
            if key.modifierFlags.contains(.shift) {
                super.pressesBegan(presses, with: event)
            } else {
                onReturnWithoutShift?()
            }
            return
        }

        if key.keyCode == .keyboardUpArrow {
            onMoveUp?()
            return
        }

        if key.keyCode == .keyboardDownArrow {
            onMoveDown?()
            return
        }

        super.pressesBegan(presses, with: event)
    }

    override func resignFirstResponder() -> Bool {
        if shouldBlockResignFirstResponder?() == true {
            return false
        }
        return super.resignFirstResponder()
    }

    private func insertSoftBreakAtSelection() {
        let currentText = text ?? ""
        let range = selectedRange
        guard SubtitleMultilineTextPolicy.canReplace(range: range, in: currentText, with: "\n"),
              let candidate = SubtitleMultilineTextPolicy.candidateText(
                replacing: range,
                in: currentText,
                with: "\n"
              ) else {
            return
        }
        text = candidate
        selectedRange = NSRange(location: range.location + 1, length: 0)
        delegate?.textViewDidChange?(self)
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
