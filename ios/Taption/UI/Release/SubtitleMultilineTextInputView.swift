import SwiftUI
import UIKit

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
    var onTabPressed: (() -> Void)? = nil
    var isInputLocked = false
    var keepsKeyboardLocked = false

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SubtitleMultilineUITextView {
        let textView = SubtitleMultilineUITextView()
        textView.tintColor = UIColor(red: 1.0, green: 0.1, blue: 0.1, alpha: 1.0)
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
        textView.onTabPressed = {
            context.coordinator.parent.onTabPressed?()
        }
        return textView
    }

    func updateUIView(_ uiView: SubtitleMultilineUITextView, context: Context) {
        context.coordinator.parent = self
        uiView.tintColor = UIColor(red: 1.0, green: 0.1, blue: 0.1, alpha: 1.0)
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
        uiView.onTabPressed = {
            context.coordinator.parent.onTabPressed?()
        }
        uiView.shouldBlockResignFirstResponder = {
            let parent = context.coordinator.parent
            if parent.keepsKeyboardLocked {
                return true
            }
            guard let keyboardNavigationController = parent.keyboardNavigationController,
                  let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID else {
                return false
            }
            return keyboardNavigationController.shouldBlockKeyboardResignDuringNavigation(
                for: keyboardNavigationSegmentID
            )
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

    static func dismantleUIView(_ uiView: SubtitleMultilineUITextView, coordinator: Coordinator) {
        coordinator.isDismantled = true
        if let keyboardNavigationController = coordinator.parent.keyboardNavigationController,
           let segmentID = coordinator.parent.keyboardNavigationSegmentID {
            keyboardNavigationController.unregisterDismantledTextView(
                uiView,
                segmentID: segmentID
            )
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: SubtitleMultilineTextInputView
        var isDismantled = false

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
            if isDismantled {
                return
            }
            let shouldIgnoreFocusLossDuringAcquisition: Bool
            if let textView = textView as? SubtitleMultilineUITextView,
               let keyboardNavigationController = parent.keyboardNavigationController,
               let keyboardNavigationSegmentID = parent.keyboardNavigationSegmentID {
                shouldIgnoreFocusLossDuringAcquisition =
                    keyboardNavigationController.shouldIgnoreFocusLossDuringSubtitleEditorAcquisition(
                        for: keyboardNavigationSegmentID
                    )
                let endedActiveRegistration = keyboardNavigationController.unregister(
                    textView: textView,
                    segmentID: keyboardNavigationSegmentID
                )
                if !endedActiveRegistration {
                    return
                }
            } else {
                shouldIgnoreFocusLossDuringAcquisition = false
            }

            if shouldIgnoreFocusLossDuringAcquisition {
                return
            }
            parent.isFocused = false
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
            guard !parent.isInputLocked else {
                return false
            }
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
