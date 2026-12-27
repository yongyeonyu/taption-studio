import TaptionSubtitleLearningKit
import Testing
@testable import Taption

struct SubtitleLintEngineTests {
    private let policy = FittedPackagingPolicy(
        targetCompactCharsMin: 16,
        targetCompactCharsMax: 20,
        hardMaxCompactChars: 24,
        minDurationSec: 0.5,
        hardMaxDurationSec: 3.2,
        maxCPS: 10,
        maxDisplayLines: 1,
        orphanLineMaxChars: 4,
        wordGapBreakSec: 0.65,
        sampleCount: 40
    )

    @Test func cleanCaptionHasNoFindings() {
        #expect(SubtitleLintEngine.lint(text: String(repeating: "가", count: 18), duration: 2.0, policy: policy).isEmpty)
    }

    @Test func tooLongIsFlagged() {
        let f = SubtitleLintEngine.lint(text: String(repeating: "가", count: 30), duration: 4.0, policy: policy)
        #expect(f.contains { $0.kind == .tooLong && $0.limit == 24 })
    }

    @Test func tooFastIsFlagged() {
        // 20 chars in 1s -> 20 CPS > 10
        let f = SubtitleLintEngine.lint(text: String(repeating: "가", count: 20), duration: 1.0, policy: policy)
        #expect(f.contains { $0.kind == .tooFast && $0.observed == 20.0 })
    }

    @Test func tooShortDurationIsFlagged() {
        let f = SubtitleLintEngine.lint(text: String(repeating: "가", count: 4), duration: 0.2, policy: policy)
        #expect(f.contains { $0.kind == .tooShortDuration })
    }

    @Test func zeroDurationIsFlaggedAsTooShort() {
        let f = SubtitleLintEngine.lint(text: "text", duration: 0, policy: policy)
        #expect(f.contains { $0.kind == .tooShortDuration && $0.observed == 0 })
    }

    @Test func tooManyLinesIsFlagged() {
        let f = SubtitleLintEngine.lint(text: "line one\nline two", duration: 2.0, policy: policy)
        #expect(f.contains { $0.kind == .tooManyLines && $0.limit == 1 })
    }

    @Test func documentLintReturnsOnlyOffendingNonGapSegments() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: String(repeating: "가", count: 18)), // clean
            SubtitleSegment(index: 2, start: 2, end: 3, text: "", isGap: true),                    // gap
            SubtitleSegment(index: 3, start: 3, end: 4, text: String(repeating: "나", count: 30))   // too long+fast, distinct from row 1
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: policy)
        #expect(report.count == 1)
        #expect(report[segments[2].id]?.contains { $0.kind == .tooLong } == true)
    }

    @Test func repeatedPhraseInsideOneCaptionIsFlagged() {
        let findings = SubtitleLintEngine.lint(
            text: "기존 BMW에도 있었던 기능이고요 기존 BMW에도 있었던 기능이고요",
            duration: 8,
            policy: policy
        )
        #expect(findings.contains { $0.kind == .repeatedPhrase })
    }

    @Test func adjacentOverlapUsesEachCaptionAsDenominatorAndSkipsSilence() {
        let rows = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "오늘은 B-M 시승"),
            SubtitleSegment(index: 2, start: 2, end: 3, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 3, end: 5, text: "bm 시승기"),
            SubtitleSegment(index: 4, start: 5, end: 7, text: "시승 후기입니다")
        ]
        let findings = SubtitleLintEngine.lintDocument(rows, policy: policy)
        let flagged = rows.filter { row in
            findings[row.id]?.contains { $0.kind == .adjacentDuplicate } == true
        }
        #expect(flagged.map(\.index) == [3])
        #expect(findings[rows[2].id]?.filter { $0.kind == .adjacentDuplicate }.count == 1)
    }

    @Test func orderedMatchesDoNotReuseLettersOrCombineNeighbours() {
        let rows = ["갑을병정", "갑가병나", "나나나나", "...."].enumerated().map {
            SubtitleSegment(index: $0.offset, start: 0, end: 3, text: $0.element)
        }
        let findings = SubtitleLintEngine.lintDocument(rows, policy: policy)
        #expect(rows.map { row in
            findings[row.id]?.contains { $0.kind == .adjacentDuplicate } == true
        } == [false, false, false, false])
    }

    @Test func editingAwayOverlapClearsWarningsAndSeparateSidesDoNotAddUp() {
        var rows = ["가사아자", "가나다라", "라바차카"].enumerated().map {
            SubtitleSegment(index: $0.offset, start: 0, end: 3, text: $0.element)
        }
        func warnings() -> [Int] {
            let findings = SubtitleLintEngine.lintDocument(rows, policy: policy)
            return rows.filter { row in
                findings[row.id]?.contains { $0.kind == .adjacentDuplicate } == true
            }.map(\.index)
        }
        #expect(warnings().isEmpty)
        rows[1] = SubtitleSegment(index: 1, start: 0, end: 3, text: "라바차카")
        #expect(warnings() == [1, 2])
        rows[1] = SubtitleSegment(index: 1, start: 0, end: 3, text: "마파타하")
        #expect(warnings().isEmpty)
    }

    @Test func onlyContiguousEightyPercentCountsAndHalfSecondWarns() {
        let captions = ["abcde", "abcdX", "aXbYcZd", "abcd", "xy"]
        func flagged(_ a: Int, _ b: Int) -> Bool {
            let rows = [a, b].map { SubtitleSegment(index: $0, start: 0, end: 2, text: captions[$0]) }
            return SubtitleLintEngine.adjacentDuplicates(in: SubtitleLintEngine.inputs(for: rows))[rows[0].id] != nil
        }
        #expect(flagged(0, 1))
        #expect(!flagged(3, 2))
        #expect(!flagged(4, 0))
        let exact = SubtitleLintEngine.lint(text: "한글", duration: 0.5, policy: policy)
        #expect(exact.contains { $0.kind == .tooShortDuration })
    }

    @Test func adjacentDuplicateCaptionsAreBothFlagged() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "같은 자막입니다"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "같은 자막입니다")
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: policy)
        #expect(report[segments[0].id]?.contains { $0.kind == .adjacentDuplicate } == true)
        #expect(report[segments[1].id]?.contains { $0.kind == .adjacentDuplicate } == true)
    }

    @Test func anyBracketIsFlagged() {
        let findings = SubtitleLintEngine.lint(
            text: "지금 조수석만 내려가거든요(운전석은 아님)",
            duration: 5,
            policy: policy
        )
        #expect(findings.contains { $0.kind == .bracketUsage })
    }

    @Test func twoSpeakerDashesOnOneLineAreFlagged() {
        let findings = SubtitleLintEngine.lint(
            text: "- 안녕하세요 - 안녕하십니까",
            duration: 4,
            policy: policy
        )
        #expect(findings.contains { $0.kind == .speakerDashFormat })
    }

    @Test func mixedMultilineSpeakerDashFormatIsFlagged() {
        let findings = SubtitleLintEngine.lint(
            text: "- 첫 번째 화자\n두 번째 화자",
            duration: 4,
            policy: policy
        )
        #expect(findings.contains { $0.kind == .speakerDashFormat })
    }
}
