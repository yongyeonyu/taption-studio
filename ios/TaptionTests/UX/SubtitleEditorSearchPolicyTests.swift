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

    // MARK: - CMP-001 options

    private func cues(_ texts: [String]) -> [SubtitleSegment] {
        texts.enumerated().map { offset, text in
            SubtitleSegment(
                index: offset + 1,
                start: TimeInterval(offset) * 2,
                end: TimeInterval(offset) * 2 + 1.5,
                text: text
            )
        }
    }

    @Test func defaultOptionsKeepCaseInsensitiveSubstringBehavior() {
        let subtitles = cues(["Hello World", "worldwide"])
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "world", in: subtitles).map(\.displayNumber)
                == [1, 2]
        )
        #expect(
            SubtitleEditorSearchPolicy.matches(
                query: "world",
                options: .standard,
                in: subtitles
            ).map(\.displayNumber) == [1, 2]
        )
    }

    @Test func caseSensitiveOptionDistinguishesUpperAndLowerCase() {
        let subtitles = cues(["Hello World", "hello world", "HELLO"])
        let options = SubtitleEditorSearchOptions(isCaseSensitive: true)
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "hello", options: options, in: subtitles)
                .map(\.displayNumber) == [2]
        )
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "Hello", options: options, in: subtitles)
                .map(\.displayNumber) == [1]
        )
    }

    @Test func wholeWordOptionSkipsMatchesInsideLongerWords() {
        let subtitles = cues(["cat", "concatenate", "the cat, sat", "cat's toy", "a-cat", "cats"])
        let options = SubtitleEditorSearchOptions(isWholeWord: true)
        let numbers = SubtitleEditorSearchPolicy.matches(
            query: "cat",
            options: options,
            in: subtitles
        ).map(\.displayNumber)
        // "cat's" and "a-cat" continue the word through an apostrophe/hyphen.
        #expect(numbers == [1, 3])
    }

    @Test func wholeWordKoreanParticleAttachedToStemIsNotAWholeWord() {
        let subtitles = cues(["학교에서 만나요", "학교 에서 만나요", "학교, 그리고 집", "중학교"])
        let options = SubtitleEditorSearchOptions(isWholeWord: true)
        let numbers = SubtitleEditorSearchPolicy.matches(
            query: "학교",
            options: options,
            in: subtitles
        ).map(\.displayNumber)
        #expect(numbers == [2, 3])
        // Without the option the particle form and the compound still match.
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "학교", in: subtitles).map(\.displayNumber)
                == [1, 2, 3, 4]
        )
    }

    @Test func composedAndDecomposedHangulMatchEachOther() {
        let composed = "각자 도착했다"
        let decomposed = composed.decomposedStringWithCanonicalMapping
        #expect(composed.unicodeScalars.count != decomposed.unicodeScalars.count)
        let subtitles = cues([composed, decomposed])
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "각자", in: subtitles).map(\.displayNumber)
                == [1, 2]
        )
        #expect(
            SubtitleEditorSearchPolicy.matches(
                query: decomposed.prefix(2).description,
                in: subtitles
            ).map(\.displayNumber) == [1, 2]
        )
        // A query never matches half of a composed character.
        #expect(
            SubtitleEditorSearchPolicy.matches(
                query: "e",
                options: SubtitleEditorSearchOptions(isCaseSensitive: true),
                in: cues(["cafe\u{301}"])
            ).isEmpty
        )
    }

    // MARK: - CMP-001 replacement plan

    private func plan(
        _ query: String,
        _ replacement: String,
        options: SubtitleEditorSearchOptions = .standard,
        in subtitles: [SubtitleSegment],
        only: Set<UUID>? = nil
    ) -> Result<SubtitleTextReplacementPlan, SubtitleTextReplacementRejection> {
        SubtitleEditorSearchPolicy.replacementPlan(
            query: query,
            replacement: replacement,
            options: options,
            in: subtitles,
            onlyCueIDs: only
        )
    }

    @Test func replacementPlanReplacesEveryOccurrenceAndKeepsDocumentOrder() throws {
        let subtitles = cues(["red red blue", "green", "Red sky"])
        let result = try plan("red", "pink", in: subtitles).get()
        #expect(result.entries.map(\.displayNumber) == [1, 3])
        #expect(result.entries.map(\.afterText) == ["pink pink blue", "pink sky"])
        #expect(result.entries.map(\.occurrenceCount) == [2, 1])
        #expect(result.occurrenceCount == 3)
        #expect(result.edits.map(\.id) == [subtitles[0].id, subtitles[2].id])
    }

    @Test func replaceOneKeepsOtherMatchesUntouched() throws {
        let subtitles = cues(["red one", "red two", "red three"])
        let result = try plan("red", "blue", in: subtitles, only: [subtitles[1].id]).get()
        #expect(result.entries.count == 1)
        #expect(result.entries[0].id == subtitles[1].id)
        #expect(result.entries[0].afterText == "blue two")
        // The other cues still match afterwards because nothing was planned for them.
        #expect(
            SubtitleEditorSearchPolicy.matches(query: "red", in: subtitles).count == 3
        )
    }

    @Test func replacementPlanRejectsEmptyQueryNoMatchesAndNoChange() {
        let subtitles = cues(["Hello"])
        #expect(plan("", "x", in: subtitles) == .failure(.emptyQuery))
        #expect(plan("   ", "x", in: subtitles) == .failure(.emptyQuery))
        #expect(plan("zzz", "x", in: subtitles) == .failure(.noMatches))
        // Case-sensitive identical replacement changes nothing.
        let sensitive = SubtitleEditorSearchOptions(isCaseSensitive: true)
        #expect(plan("Hello", "Hello", options: sensitive, in: subtitles) == .failure(.noChange))
    }

    @Test func caseOnlyReplacementUnderCaseInsensitiveSearchIsARealChange() throws {
        let result = try plan("hello", "hello", in: cues(["HELLO there"])).get()
        #expect(result.entries.map(\.afterText) == ["hello there"])
    }

    @Test func replacementPlanSkipsGapAndBlankRows() throws {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "gap target", isGap: true),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "   "),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "real target")
        ]
        let result = try plan("target", "done", in: subtitles).get()
        #expect(result.entries.map(\.id) == [subtitles[2].id])
        #expect(plan("   ", "x", in: subtitles) == .failure(.emptyQuery))
    }

    @Test func replacementIsSinglePassAndMayBeEmpty() throws {
        let doubled = try plan("a", "aa", in: cues(["banana"])).get()
        #expect(doubled.entries.map(\.afterText) == ["baanaanaa"])
        let deleted = try plan("na", "", in: cues(["banana"])).get()
        #expect(deleted.entries.map(\.afterText) == ["ba"])
        let spaced = try plan("x", " ", in: cues(["axb"])).get()
        #expect(spaced.entries.map(\.afterText) == ["a b"])
    }

    @Test func wholeWordReplacementLeavesLongerWordsAlone() throws {
        let options = SubtitleEditorSearchOptions(isWholeWord: true)
        let result = try plan("cat", "dog", options: options, in: cues(["cat concat cat."])).get()
        #expect(result.entries.map(\.afterText) == ["dog concat dog."])
        #expect(plan("cat", "dog", options: options, in: cues(["concatenate"])) == .failure(.noMatches))
    }

    @Test func replacementPlanCoversAThousandCuesInDocumentOrder() throws {
        let subtitles = (0..<1000).map { offset in
            SubtitleSegment(
                index: offset + 1,
                start: TimeInterval(offset),
                end: TimeInterval(offset) + 0.9,
                text: "Line \(offset) hello",
                speaker: offset.isMultiple(of: 2) ? "S1" : "S2"
            )
        }
        let result = try plan("hello", "bye", in: subtitles).get()
        #expect(result.entries.count == 1000)
        #expect(result.entries.map(\.id) == subtitles.map(\.id))
        #expect(result.entries.allSatisfy { $0.afterText.hasSuffix("bye") })
    }
}
