import Testing
@testable import Taption

struct SubtitleEditorSearchPolicyTests {
    private func makeSubtitles() -> [SubtitleSegment] {
        [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "Hello world"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "A quiet gap", isGap: true),
            SubtitleSegment(index: 3, start: 65, end: 67, text: "WORLD peace now"),
            SubtitleSegment(index: 4, start: 70, end: 72, text: "   "),
            SubtitleSegment(index: 5, start: 80, end: 82, text: "Multi\nline text")
        ]
    }

    @Test func emptyQueryReturnsNoMatches() {
        #expect(SubtitleEditorSearchPolicy.matches(query: "", in: makeSubtitles()).isEmpty)
        #expect(SubtitleEditorSearchPolicy.matches(query: "   ", in: makeSubtitles()).isEmpty)
    }

    @Test func matchesAreCaseInsensitive() {
        let matches = SubtitleEditorSearchPolicy.matches(query: "world", in: makeSubtitles())
        #expect(matches.map(\.displayNumber) == [1, 3])
    }

    @Test func gapsAndBlankRowsAreSkipped() {
        // "gap" only appears in the gap row (index 2), which must be skipped.
        #expect(SubtitleEditorSearchPolicy.matches(query: "gap", in: makeSubtitles()).isEmpty)
    }

    @Test func displayNumberIsOneBasedRowPosition() {
        let matches = SubtitleEditorSearchPolicy.matches(query: "peace", in: makeSubtitles())
        #expect(matches.count == 1)
        #expect(matches.first?.displayNumber == 3)
    }

    @Test func timeLabelIsMinutesAndSeconds() {
        let matches = SubtitleEditorSearchPolicy.matches(query: "peace", in: makeSubtitles())
        // start 65s -> 01:05
        #expect(matches.first?.timeLabel == "01:05")
    }

    @Test func snippetCollapsesNewlinesToSingleLine() {
        let matches = SubtitleEditorSearchPolicy.matches(query: "line", in: makeSubtitles())
        #expect(matches.first?.snippet == "Multi line text")
    }

    @Test func matchIDPointsAtSubtitleSegment() {
        let subtitles = makeSubtitles()
        let matches = SubtitleEditorSearchPolicy.matches(query: "Hello", in: subtitles)
        #expect(matches.first?.id == subtitles[0].id)
    }
}
