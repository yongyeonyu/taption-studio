import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleLineDisplayPolicyTests {
    @Test func segmentDisplayUsesTextOnly() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line", source: "detail")

        #expect(SubtitleLineDisplayPolicy.activeSubtitleText(for: segment) == "Line")
        #expect(SubtitleLineDisplayPolicy.displayLines(for: segment) == ["Line"])
    }

    @Test func policyNormalizesCrossPlatformLineBreaks() {
        let raw = "first\r\nsecond\u{2028}third"
        let lines = SubtitleLineDisplayPolicy.displayLines(for: raw)

        #expect(lines.count == 2)
        #expect(lines[0] == "first")
        #expect(lines[1] == "second third")
    }

    @Test func policyMatchesSegmentTextForEditorAndTimeline() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "first\nsecond\nthird")

        #expect(SubtitleLineDisplayPolicy.displayLines(for: segment) == SubtitleMultilineTextPolicy.displayLines(for: segment.text))
    }
}
