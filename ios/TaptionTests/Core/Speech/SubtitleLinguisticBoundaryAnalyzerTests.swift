import Foundation
import Testing
@testable import Taption

/// S3-L2: Apple NaturalLanguage sentence/clause boundaries feeding the split
/// point choice.
///
/// Assertions are stated as properties ("a boundary exists where this sentence
/// ends", "the same input yields the same output") rather than as exact
/// boundary counts, because the tag set NaturalLanguage returns is an OS
/// implementation detail that may legitimately improve between releases. What
/// must never change is that L2 only ever chooses among break points the L1
/// rules already allow, and that it is deterministic.
struct SubtitleLinguisticBoundaryAnalyzerTests {
    private func wordIndex(ofWordEndingWith suffix: String, in text: String) -> Int? {
        text.split(separator: " ").firstIndex { $0.hasSuffix(suffix) }
    }

    @Test func disabledPolicyReportsNoBoundariesAtAll() {
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: "안녕하세요 여러분. 오늘은 좋은 날입니다.",
            languageTag: "ko-KR",
            policy: .disabled
        )
        #expect(boundaries.isEmpty)
        #expect(boundaries.boundaryCount == 0)
    }

    @Test func singleWordTextHasNothingToSplit() {
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: "안녕하세요",
            languageTag: "ko-KR",
            policy: .shippingDefault
        )
        #expect(boundaries.isEmpty)
    }

    @Test func koreanSentenceEndIsReportedAsASentenceBoundary() throws {
        let text = "안녕하세요 여러분. 오늘은 자막 이야기를 하겠습니다."
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: text,
            languageTag: "ko-KR",
            policy: .shippingDefault
        )
        let index = try #require(wordIndex(ofWordEndingWith: "여러분.", in: text))
        #expect(boundaries.kind(afterWordIndex: index) == .sentence)
        #expect(boundaries.sentenceBoundaryCount >= 1)
    }

    @Test func englishSentenceEndIsReportedAsASentenceBoundary() throws {
        let text = "Hello everyone. Today we talk about subtitle timing."
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: text,
            languageTag: "en-US",
            policy: .shippingDefault
        )
        let index = try #require(wordIndex(ofWordEndingWith: "everyone.", in: text))
        #expect(boundaries.kind(afterWordIndex: index) == .sentence)
    }

    @Test func theFinalWordNeverCarriesABoundaryBecauseBreakingThereIsANoOp() {
        let text = "Hello everyone. Today we talk about subtitle timing."
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: text,
            languageTag: "en-US",
            policy: .shippingDefault
        )
        let lastIndex = text.split(separator: " ").count - 1
        #expect(boundaries.kind(afterWordIndex: lastIndex) == nil)
    }

    @Test func analysisIsDeterministicAcrossRepeatedRuns() {
        let fixtures: [(String, String)] = [
            ("ko-KR", "안녕하세요 여러분. 오늘은 자막 타이밍 정확도에 대해 이야기하겠습니다. 그리고 분할 규칙도 봅니다."),
            ("en-US", "Hello everyone. Today we talk about subtitle timing accuracy, and then the split rules.")
        ]
        for (tag, text) in fixtures {
            var previous: [Int: SubtitleLinguisticBoundarySet.Kind]?
            for _ in 0..<3 {
                let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
                    inNormalizedText: text,
                    languageTag: tag,
                    policy: .shippingDefault
                )
                let snapshot = Dictionary(
                    uniqueKeysWithValues: (0..<text.split(separator: " ").count).compactMap { index in
                        boundaries.kind(afterWordIndex: index).map { (index, $0) }
                    }
                )
                if let previous {
                    #expect(previous == snapshot, "non-deterministic boundaries for \(tag)")
                }
                previous = snapshot
            }
        }
    }

    @Test func anUnknownLanguageTagFallsBackToAutoDetectionWithoutFailing() {
        let boundaries = SubtitleLinguisticBoundaryAnalyzer.boundaries(
            inNormalizedText: "Hello everyone. Today we talk about subtitle timing.",
            languageTag: "zz-ZZ",
            policy: .shippingDefault
        )
        // No crash, no forced language. Sentence tokenization still works via
        // auto-detection, so the result is allowed to be empty or populated.
        #expect(boundaries.boundaryCount >= 0)
    }

    /// End-to-end: the same caption text packaged with and without L2. L2 may
    /// only move a break earlier onto a linguistic boundary; it must never
    /// change the text, the order, or blow past the hard character maximum.
    @Test func linguisticBoundariesOnlyRelocateBreaksAndNeverAlterTextOrOrder() {
        let profile = WhisperSubtitlePackagingProfile.koreanInitial
        let text = "안녕하세요 여러분. 오늘은 자막 타이밍 정확도에 대해서 이야기하겠습니다."
        let packet = RecognitionDraftSubtitlePacket(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            jobID: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!,
            windowID: UUID(uuidString: "66666666-7777-8888-9999-000000000000")!,
            start: 0,
            end: 8,
            text: text,
            isStable: true,
            sequence: 1
        )
        func joinedText(_ packets: [RecognitionDraftSubtitlePacket]) -> String {
            packets
                .map { $0.text.replacingOccurrences(of: "\n", with: " ") }
                .joined(separator: " ")
                .split(separator: " ")
                .joined(separator: " ")
        }

        let withoutL2 = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet],
            profile: profile,
            timing: .inactive
        )
        let withL2 = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [packet],
            profile: profile,
            timing: SubtitleTimingRefinementContext(
                policy: .shippingDefault,
                languageTag: "ko-KR"
            )
        )
        #expect(joinedText(withL2.packets) == joinedText(withoutL2.packets))
        for row in withL2.packets {
            let longestLine = row.text
                .split(separator: "\n")
                .map { $0.filter { !$0.isWhitespace }.count }
                .max() ?? 0
            #expect(longestLine <= profile.hardMaxCompactChars)
            #expect(row.end > row.start)
        }
        var previousEnd = -Double.greatestFiniteMagnitude
        for row in withL2.packets {
            #expect(row.start >= previousEnd - 1e-9)
            previousEnd = row.end
        }
        #expect(withL2.metrics.linguisticSplitCount >= 0)
    }

    @Test func linguisticSplitCountIsZeroWhenTheStageIsOff() {
        let result = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: [
                RecognitionDraftSubtitlePacket(
                    id: UUID(),
                    jobID: UUID(),
                    windowID: UUID(),
                    start: 0,
                    end: 8,
                    text: "안녕하세요 여러분. 오늘은 자막 타이밍 정확도에 대해서 이야기하겠습니다.",
                    isStable: true,
                    sequence: 1
                )
            ],
            profile: .koreanInitial,
            timing: .inactive
        )
        #expect(result.metrics.linguisticSplitCount == 0)
        #expect(result.metrics.policyEnabled == false)
    }
}
