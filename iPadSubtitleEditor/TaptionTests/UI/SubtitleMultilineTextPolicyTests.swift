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
        let pasted = "one\ntwo\nthree\nfour"

        #expect(SubtitleMultilineTextPolicy.clampedToMaxLines(pasted) == "one\ntwo\nthree four")
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: pasted) == 4)
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: SubtitleMultilineTextPolicy.clampedToMaxLines(pasted)) == 3)
    }

    @Test func desktopSoftBreakSeparatorNormalizesToNewline() {
        let desktopText = "left\u{2028}right"

        #expect(SubtitleMultilineTextPolicy.normalizedLineBreaks(desktopText) == "left\nright")
        #expect(SubtitleMultilineTextPolicy.explicitLineCount(for: desktopText) == 2)
    }
}
