import Testing
import UIKit
@testable import Taption

struct SubtitleMultilineTextInputViewTests {
    @Test func displayLinesClampToMaxRowsAndMergeOverflowIntoLastRow() {
        let inputLines = (1...21).map { "line\($0)" }
        let text = inputLines.joined(separator: "\n")
        let lines = SubtitleMultilineTextPolicy.displayLines(for: text)

        #expect(lines.count == 20)
        #expect(lines[0] == "line1")
        #expect(lines[18] == "line19")
        #expect(lines[19] == "line20 line21")
    }

    @Test func displayLinesCanResolveThreeRowsForSubtitleEditorDisplay() {
        let lines = SubtitleMultilineTextPolicy.displayLines(
            for: "first\nsecond\nthird\nfourth",
            maxLines: 3
        )

        #expect(lines.count == 3)
        #expect(lines[0] == "first")
        #expect(lines[1] == "second")
        #expect(lines[2] == "third fourth")
    }

    @Test func displayLinesKeepSingleLineUnchanged() {
        let lines = SubtitleMultilineTextPolicy.displayLines(for: "single line")

        #expect(lines == ["single line"])
    }

    @MainActor
    @Test func inlineEditorCentersSingleLineTextWithinEditRow() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        textView.font = .systemFont(ofSize: 16, weight: .regular)
        textView.text = "Centered text"

        textView.layoutIfNeeded()

        #expect(textView.textContainerInset.top > 0)
        #expect(abs(textView.textContainerInset.top - textView.textContainerInset.bottom) <= 1)
    }

    @MainActor
    @Test func cursorNavigationMovesAndCollapsesSelection() {
        let textView = SubtitleMultilineUITextView(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        textView.text = "Cursor"
        textView.selectedRange = NSRange(location: 3, length: 2)

        #expect(textView.moveCursorLeft())
        #expect(textView.selectedRange == NSRange(location: 3, length: 0))

        #expect(textView.moveCursorRight())
        #expect(textView.selectedRange == NSRange(location: 4, length: 0))
    }
}
