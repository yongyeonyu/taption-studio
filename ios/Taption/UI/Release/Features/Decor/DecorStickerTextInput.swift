import FinalierDecorKit
import SwiftUI
import UIKit

/// The keyboard owns the selection and marked range. Forward its actual text
/// to the canvas without round-tripping composition through a SwiftUI binding.
struct DecorStickerTextInput: UIViewRepresentable {
    let decor: DecorCoordinator
    let itemID: String
    let storedText: String
    let placeholder: String
    let onFinish: () -> Void
    @Environment(\.editorInterfaceSettings) private var settings

    func makeUIView(context: Context) -> Input {
        let view = Input()
        view.delegate = view
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 7, left: 8, bottom: 7, right: 8)
        view.textContainer.lineFragmentPadding = 0
        view.layer.cornerRadius = 6
        view.layer.borderWidth = 1
        view.accessibilityIdentifier = "field.decor.text"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.addSubview(view.prompt)
        return view
    }

    func updateUIView(_ view: Input, context: Context) {
        let palette = settings.palette
        view.textColor = UIColor(palette.primaryText)
        view.tintColor = UIColor(palette.menuSelectionAccent)
        view.backgroundColor = UIColor(palette.surfaceRecessed)
        view.layer.borderColor = UIColor(palette.border).cgColor
        view.accessibilityLabel = placeholder
        view.prompt.text = placeholder
        view.prompt.textColor = UIColor(palette.secondaryText)
        view.prompt.font = view.font
        view.prompt.isAccessibilityElement = false
        view.changed = { [weak decor] in decor?.previewStickerText($0, for: itemID) }
        view.finished = { [weak view, weak decor] in
            onFinish()
            // An empty draft restores the existing text, including when no
            // document change would cause SwiftUI to update the field.
            if let item = decor?.document.items.first(where: { $0.id == itemID }),
               case .text(let sticker) = item.content {
                view?.synchronize(sticker.text)
            }
        }
        let draft = decor.textDraft
        let current = draft?.itemID == itemID ? draft?.text : nil
        view.synchronize(current ?? storedText)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Input, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, let font = uiView.font else { return nil }
        let insets = uiView.textContainerInset.top + uiView.textContainerInset.bottom
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: min(ceil(3 * font.lineHeight + insets), fitting.height))
    }

    final class Input: UITextView, UITextViewDelegate {
        let prompt = UILabel()
        var changed: ((String) -> Void)?
        var finished: (() -> Void)?

        override func layoutSubviews() {
            super.layoutSubviews()
            prompt.frame = bounds.inset(by: textContainerInset)
        }

        func synchronize(_ value: String) {
            guard markedTextRange == nil else { return }
            if !text.utf8.elementsEqual(value.utf8) { text = value }
            prompt.isHidden = !text.isEmpty
        }

        override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
            super.setMarkedText(markedText, selectedRange: selectedRange)
            publish()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            publish()
        }

        func textViewDidChange(_ textView: UITextView) {
            publish()
        }

        private func publish() {
            prompt.isHidden = !text.isEmpty
            invalidateIntrinsicContentSize()
            changed?(text)
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            finished?()
        }
    }
}
