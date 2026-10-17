import Testing
@testable import Taption

struct SubtitleTextHygienePolicyTests {
    private let allRules = Set(SubtitleTextHygieneRule.allCases)

    private func fix(_ text: String, _ rules: Set<SubtitleTextHygieneRule>) -> String {
        SubtitleTextHygienePolicy.fixed(text, rules: rules).text
    }

    // MARK: - Defaults

    @Test func whitespaceRulesShipOnAndPunctuationRulesShipOffForOwnerReview() {
        #expect(SubtitleTextHygieneRule.defaultEnabled == [.collapseRepeatedSpaces, .trimLineEnds])
        #expect(SubtitleTextHygieneRule.ellipsisAsThreePeriods.requiresOwnerStyleReview)
        #expect(SubtitleTextHygieneRule.trailingPeriodOrComma.requiresOwnerStyleReview)
        #expect(!SubtitleTextHygieneRule.collapseRepeatedSpaces.requiresOwnerStyleReview)
        #expect(!SubtitleTextHygieneRule.trimLineEnds.requiresOwnerStyleReview)
    }

    // MARK: - Rules

    @Test func collapseRepeatedSpacesHandlesKoreanLatinMixedText() {
        let rules: Set<SubtitleTextHygieneRule> = [.collapseRepeatedSpaces]
        #expect(fix("안녕   hello  세계", rules) == "안녕 hello 세계")
        #expect(fix("a \t b", rules) == "a b")
        #expect(fix("single space stays", rules) == "single space stays")
        // Line breaks are never touched and leading/trailing runs shrink to one.
        #expect(fix("  첫째  줄\n둘째    줄  ", rules) == " 첫째 줄\n둘째 줄 ")
    }

    @Test func trimLineEndsKeepsLineCountAndEmptiesWhitespaceOnlyCaptions() {
        let rules: Set<SubtitleTextHygieneRule> = [.trimLineEnds]
        #expect(fix("  안녕 \n hello  ", rules) == "안녕\nhello")
        #expect(fix("   ", rules) == "")
        #expect(fix(" \t ", rules) == "")
        // A whitespace-only two-line caption stays a two-line caption.
        #expect(fix("  \n  ", rules) == "\n")
        #expect(fix("inner  spaces stay", rules) == "inner  spaces stay")
    }

    @Test func ellipsisRuleNormalizesToThreePeriods() {
        let rules: Set<SubtitleTextHygieneRule> = [.ellipsisAsThreePeriods]
        #expect(fix("잠깐…", rules) == "잠깐...")
        #expect(fix("wait....", rules) == "wait...")
        #expect(fix("wait..........", rules) == "wait...")
        #expect(fix("…and then", rules) == "...and then")
        #expect(fix("wait...", rules) == "wait...")
        #expect(fix("wait..", rules) == "wait..")
        #expect(fix("version 1.2.3", rules) == "version 1.2.3")
    }

    @Test func trailingPeriodOrCommaRuleRemovesOnlyASingleLineEndingMark() {
        let rules: Set<SubtitleTextHygieneRule> = [.trailingPeriodOrComma]
        #expect(fix("안녕하세요.", rules) == "안녕하세요")
        #expect(fix("Hello,", rules) == "Hello")
        #expect(fix("첫째.\n둘째,", rules) == "첫째\n둘째")
        #expect(fix("Hello.  ", rules) == "Hello  ")
        // Kept: question/exclamation, ellipsis, abbreviations, bare marks, quotes.
        #expect(fix("정말요?", rules) == "정말요?")
        #expect(fix("Wow!", rules) == "Wow!")
        #expect(fix("Wait...", rules) == "Wait...")
        #expect(fix("Wait..", rules) == "Wait..")
        #expect(fix("잠깐…", rules) == "잠깐…")
        #expect(fix("Made in the U.S.", rules) == "Made in the U.S.")
        #expect(fix(".", rules) == ".")
        #expect(fix("He said \"hi.\"", rules) == "He said \"hi.\"")
        // Inner marks are not line endings.
        #expect(fix("a. b, c", rules) == "a. b, c")
    }

    @Test func trailingRuleAfterEllipsisRuleKeepsTheNormalizedEllipsis() {
        let rules: Set<SubtitleTextHygieneRule> = [.ellipsisAsThreePeriods, .trailingPeriodOrComma]
        #expect(fix("잠깐….", rules) == "잠깐...")
        #expect(fix("wait....,", rules) == "wait...")
    }

    // MARK: - Pipeline invariants

    private let corpus = [
        "  안녕   hello  세계.  ",
        "wait….",
        "첫째.  \n  둘째,\n  ",
        "  \n  ",
        "   ",
        "Hello ,",
        "Hello,.",
        "a  b  c...",
        "U.S. and  U.K.",
        "정말요?  ",
        "…",
        "\t\tTabbed\t\ttext\t",
        "라인1.\r\n라인2,  \r\n  라인3",
        "wait.......  ",
        ", leading comma",
        "one.two. three,"
    ]

    @Test func secondRunProposesNothingForEveryRuleCombination() {
        let ruleSets: [Set<SubtitleTextHygieneRule>] = [
            SubtitleTextHygieneRule.defaultEnabled,
            allRules,
            [.trailingPeriodOrComma],
            [.ellipsisAsThreePeriods, .trailingPeriodOrComma]
        ]
        for rules in ruleSets {
            for text in corpus {
                let once = fix(text, rules)
                #expect(fix(once, rules) == once, "not idempotent for \(text.debugDescription)")
            }
            let segments = corpus.enumerated().map {
                SubtitleSegment(index: $0.offset + 1, start: Double($0.offset), end: Double($0.offset) + 0.9, text: $0.element)
            }
            let first = SubtitleTextHygienePolicy.propose(in: segments, rules: rules)
            let fixedSegments = segments.map { segment in
                first.first(where: { $0.id == segment.id }).map { segment.updatingText($0.afterText) } ?? segment
            }
            #expect(SubtitleTextHygienePolicy.propose(in: fixedSegments, rules: rules).isEmpty)
        }
    }

    @Test func fixesNeverChangeTheLineCountOrSeparators() {
        for text in corpus {
            let result = fix(text, allRules)
            let beforeBreaks = text.filter { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
            let afterBreaks = result.filter { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
            #expect(beforeBreaks == afterBreaks, "line structure changed for \(text.debugDescription)")
        }
    }

    @Test func disabledRulesLeaveTextAloneAndCleanTextProposesNothing() {
        // Negative controls: the harness must be able to disagree.
        let dirty = SubtitleSegment(index: 1, start: 0, end: 1, text: "a  b.")
        #expect(SubtitleTextHygienePolicy.propose(in: [dirty], rules: []).isEmpty)
        #expect(SubtitleTextHygienePolicy.propose(in: [dirty], rules: [.trimLineEnds]).isEmpty)
        #expect(SubtitleTextHygienePolicy.propose(in: [dirty], rules: [.collapseRepeatedSpaces]).count == 1)
        let clean = SubtitleSegment(index: 1, start: 0, end: 1, text: "깨끗한 자막 hello")
        #expect(SubtitleTextHygienePolicy.propose(in: [clean], rules: allRules).isEmpty)
    }

    // MARK: - Proposals

    @Test func proposalsListExactCueNumberTimeBeforeAfterAndRules() throws {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "clean"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "gap  row", isGap: true),
            SubtitleSegment(index: 3, start: 65, end: 67, text: " 안녕   세계. ")
        ]
        let proposals = SubtitleTextHygienePolicy.propose(in: subtitles, rules: allRules)
        let proposal = try #require(proposals.first)
        #expect(proposals.count == 1)
        #expect(proposal.id == subtitles[2].id)
        #expect(proposal.displayNumber == 3)
        #expect(proposal.timeLabel == "01:05")
        #expect(proposal.beforeText == " 안녕   세계. ")
        #expect(proposal.afterText == "안녕 세계")
        #expect(proposal.rules == [.collapseRepeatedSpaces, .trimLineEnds, .trailingPeriodOrComma])
        #expect(proposal.edit == SubtitleBulkTextEdit(
            id: subtitles[2].id,
            beforeText: proposal.beforeText,
            afterText: proposal.afterText
        ))
    }

    @Test func gapRowsAreNeverProposed() {
        let gap = SubtitleSegment(index: 1, start: 0, end: 1, text: "  spaced  ", isGap: true)
        #expect(SubtitleTextHygienePolicy.propose(in: [gap], rules: allRules).isEmpty)
    }

    @Test func visibleWhitespaceMarksOnlyInvisibleRuns() {
        #expect(SubtitleTextHygienePolicy.visibleWhitespace("a b") == "a b")
        #expect(SubtitleTextHygienePolicy.visibleWhitespace("a  b") == "a··b")
        #expect(SubtitleTextHygienePolicy.visibleWhitespace(" a ") == "·a·")
        #expect(SubtitleTextHygienePolicy.visibleWhitespace("a \n b") == "a·\n·b")
        #expect(SubtitleTextHygienePolicy.visibleWhitespace("") == "")
    }
}
