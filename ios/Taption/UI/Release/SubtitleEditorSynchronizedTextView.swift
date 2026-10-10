import Combine
import SwiftUI
import UIKit

/// The editor's full-text row mirrors the timeline responder. It never acquires
/// focus or writes a draft back; the shared text store remains the sole owner.
struct SubtitleEditorSynchronizedTextView: UIViewRepresentable {
    let segmentID: UUID
    let text: String
    let store: EditorTextSynchronizationStore
    let font: UIFont
    let textColor: UIColor
    let lineHeight: CGFloat
    let lineSpacing: CGFloat

    func makeUIView(context: Context) -> SubtitleEditorSynchronizedTextDisplay {
        let view = SubtitleEditorSynchronizedTextDisplay()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: SubtitleEditorSynchronizedTextDisplay, context: Context) {
        view.configure(
            segmentID: segmentID, text: text, store: store,
            font: font, textColor: textColor,
            lineHeight: lineHeight, lineSpacing: lineSpacing
        )
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: SubtitleEditorSynchronizedTextDisplay,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        return CGSize(width: width, height: uiView.fittingHeight(for: width))
    }

    static func dismantleUIView(_ view: SubtitleEditorSynchronizedTextDisplay, coordinator: ()) {
        view.disconnect()
    }
}

@MainActor
final class SubtitleEditorSynchronizedTextDisplay: UITextView {
    private var subscription: AnyCancellable?
    private weak var store: EditorTextSynchronizationStore?
    private var segmentID: UUID?
    private var fallbackText = ""
    private var displayFont = UIFont.systemFont(ofSize: 16)
    private var displayTextColor = UIColor.label
    private var minimumLineHeight: CGFloat = 20
    private var lineSpacing: CGFloat = 0
    private var synchronizedState: EditorSynchronizedTextState?
    private let cursorLayer = CAShapeLayer()
    private(set) var mirroredSelection: NSRange?
    private(set) var mirroredCaretRect: CGRect?
    private(set) var mirroredHighlightRects: [CGRect] = []

    override var canBecomeFirstResponder: Bool { false }

    override init(frame: CGRect = .zero, textContainer: NSTextContainer? = nil) {
        super.init(frame: frame, textContainer: textContainer)
        isEditable = false
        isSelectable = false
        isUserInteractionEnabled = false
        isScrollEnabled = false
        isOpaque = false
        backgroundColor = .clear
        textContainerInset = .zero
        self.textContainer.lineFragmentPadding = 0
        self.textContainer.lineBreakMode = .byWordWrapping
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        layer.addSublayer(cursorLayer)
    }

    required init?(coder: NSCoder) { nil }

    func configure(
        segmentID: UUID, text: String, store: EditorTextSynchronizationStore?,
        font: UIFont, textColor: UIColor, lineHeight: CGFloat, lineSpacing: CGFloat,
        state: EditorSynchronizedTextState? = nil
    ) {
        self.segmentID = segmentID
        fallbackText = SubtitleLineDisplayPolicy.normalizedText(for: text)
        displayFont = font
        displayTextColor = textColor
        minimumLineHeight = lineHeight
        self.lineSpacing = lineSpacing
        guard let store else {
            subscription?.cancel()
            subscription = nil
            self.store = nil
            apply(state)
            return
        }
        if self.store !== store {
            subscription?.cancel()
            self.store = store
            // Published delivers synchronously. A caret movement therefore
            // reaches the mounted layer before the UIKit input callback ends.
            subscription = store.$state.sink { [weak self] state in
                self?.apply(state)
            }
        } else {
            apply(store.state)
        }
    }

    func disconnect() {
        subscription?.cancel()
        subscription = nil
        store = nil
        apply(nil)
    }

    private func apply(_ state: EditorSynchronizedTextState?) {
        synchronizedState = state?.segmentID == segmentID ? state : nil
        let renderedText = synchronizedState?.text ?? fallbackText
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = minimumLineHeight
        paragraph.paragraphSpacing = lineSpacing
        let attributed = NSAttributedString(string: renderedText, attributes: [
            .font: displayFont, .foregroundColor: displayTextColor,
            .paragraphStyle: paragraph
        ])
        if !attributedText.isEqual(to: attributed) {
            attributedText = attributed
            invalidateIntrinsicContentSize()
        }
        if let range = synchronizedState?.selectedRange,
           range.location != NSNotFound, range.location >= 0,
           range.location <= renderedText.utf16.count, range.length >= 0,
           range.length <= renderedText.utf16.count - range.location {
            mirroredSelection = range
        } else {
            mirroredSelection = nil
        }
        updateCursorLayer()
    }

    func fittingHeight(for width: CGFloat) -> CGFloat {
        max(minimumLineHeight, ceil(super.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude)
        ).height))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateCursorLayer()
    }

    private func updateCursorLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        cursorLayer.frame = bounds
        cursorLayer.path = nil
        mirroredCaretRect = nil
        mirroredHighlightRects = []
        guard bounds.width > 0, let range = mirroredSelection,
              let start = position(from: beginningOfDocument, offset: range.location)
        else { return }
        layoutManager.ensureLayout(for: textContainer)
        let color = UIColor(EditorAccentThemeRuntime.currentTheme.alertAccent)
        let path = UIBezierPath()
        if range.length == 0 {
            var caret = caretRect(for: start)
            guard !caret.isNull, caret.origin.x.isFinite, caret.origin.y.isFinite,
                  caret.height.isFinite else { return }
            caret.size.width = 2
            mirroredCaretRect = caret
            path.append(UIBezierPath(rect: caret))
            cursorLayer.fillColor = color.cgColor
        } else if let end = position(from: start, offset: range.length),
                  let textRange = textRange(from: start, to: end) {
            for selection in selectionRects(for: textRange) where !selection.rect.isEmpty {
                mirroredHighlightRects.append(selection.rect)
                path.append(UIBezierPath(rect: selection.rect))
            }
            cursorLayer.fillColor = color.withAlphaComponent(0.22).cgColor
        }
        cursorLayer.path = path.cgPath
    }
}
