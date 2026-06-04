import Foundation
import Testing
@testable import Taption

struct SubtitleMultilineTextPolicyTests {
    @Test func shiftEnterCandidateKeepsSingleSubtitleAsTwoExplicitLines() {
        let text = "First line"
        let range = NSRange(location: (text as NSString).length, length: 0)

        let candidate = SubtitleMultilineTextPolicy.candidateText(
            replacing: range,
            in: text,
            with: "\nSecond line"
        )

        #expect(candidate == "First line\nSecond line")
        #expect(SubtitleMultilineTextPolicy.canReplace(range: range, in: text, with: "\nSecond line"))
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: candidate ?? "") == 2)
    }

    @Test func multilineTextIsClampedToMaxSubtitleLines() {
        let lines = (1...21).map { "line\($0)" }
        let pasted = lines.joined(separator: "\n")
        let expectedClampedLines = Array(lines.prefix(19)) + [lines[19...20].joined(separator: " ")]
        let expectedClampedText = expectedClampedLines.joined(separator: "\n")

        #expect(SubtitleMultilineTextPolicy.clampedToMaxLines(pasted) == expectedClampedText)
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: pasted) == 21)
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: SubtitleMultilineTextPolicy.clampedToMaxLines(pasted)) == 20)
    }

    @Test func desktopSoftBreakSeparatorNormalizesToNewline() {
        let desktopText = "left\u{2028}right"

        #expect(SubtitleMultilineTextPolicy.normalizedLineBreaks(desktopText) == "left\nright")
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: desktopText) == 2)
    }
}
