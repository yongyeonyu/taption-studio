import Foundation
import Testing
@testable import iPadSubtitleEditor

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

    @Test func multilineTextIsClampedToTwoSubtitleLines() {
        let pasted = "one\ntwo\nthree"

        #expect(SubtitleMultilineTextPolicy.clampedToTwoLines(pasted) == "one\ntwo three")
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: pasted) == 3)
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: SubtitleMultilineTextPolicy.clampedToTwoLines(pasted)) == 2)
    }

    @Test func desktopSoftBreakSeparatorNormalizesToNewline() {
        let desktopText = "left\u{2028}right"

        #expect(SubtitleMultilineTextPolicy.normalizedLineBreaks(desktopText) == "left\nright")
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: desktopText) == 2)
    }
}
