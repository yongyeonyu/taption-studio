import Testing
@testable import Taption

/// SPKLAN1128: the subtitle editor row trims blank lines at either end of its
/// displayed text, so the speaker lane draws badges only for the lines that
/// stay visible. Before, "안녕하쇼\n" drew a second, clipped "--" badge.
struct SubtitleSpeakerLaneVisibleLinesTests {
    private func visibleAssignments(_ text: String, speaker: String? = nil) -> [String?] {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: text, speaker: speaker)
        let assignments = segment.resolvedSpeakerLineAssignments(
            lineCount: SubtitleMultilineTextPolicy.explicitLineCount(for: text)
        )
        let indexes = SubtitleEditorSpeakerLaneLayout.visibleAssignmentIndexes(
            for: text,
            assignmentCount: assignments.count
        )
        return Array(assignments[indexes])
    }

    @Test func trailingNewlineDrawsOneBadge() {
        #expect(visibleAssignments("안녕하쇼\n").count == 1)
        #expect(visibleAssignments("안녕하쇼\n  \n").count == 1)
        #expect(visibleAssignments("안녕하쇼\r\n").count == 1)
    }

    @Test func badgeCountMatchesDisplayedExplicitLines() {
        for text in ["안녕하쇼\n", "\n안녕\n하쇼\n", "하나\n\n셋", "\n \n", ""] {
            let displayed = SubtitleLineDisplayPolicy.displayLines(for: text, maxLines: Int.max)
            #expect(visibleAssignments(text).count == displayed.count, "text: \(text.debugDescription)")
        }
    }

    @Test func leadingBlankLineKeepsTheVisibleLinesOwnSpeakers() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "\n가\n나", speaker: nil)
            .updatingSpeakerLineAssignments(["00", "01", "02"])
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: 3)
        let indexes = SubtitleEditorSpeakerLaneLayout.visibleAssignmentIndexes(
            for: segment.text,
            assignmentCount: assignments.count
        )
        #expect(indexes == 1..<3)
        #expect(Array(assignments[indexes]) == ["01", "02"])
    }

    @Test func interiorBlankLineKeepsItsBadge() {
        #expect(visibleAssignments("하나\n\n셋").count == 3)
    }
}
