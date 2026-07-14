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
            SubtitleSegment(index: 3, start: 3, end: 4, text: String(repeating: "가", count: 30))   // too long+fast
        ]
        let report = SubtitleLintEngine.lintDocument(segments, policy: policy)
        #expect(report.count == 1)
        #expect(report[segments[2].id]?.contains { $0.kind == .tooLong } == true)
    }
}
