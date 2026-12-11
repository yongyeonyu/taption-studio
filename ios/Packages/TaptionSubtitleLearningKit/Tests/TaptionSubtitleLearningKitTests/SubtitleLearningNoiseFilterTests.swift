import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

/// The verdict fixture is shared with the Mac trainer
/// (`tools/subtitle_learning_trainer/tests/test_noise_filter.py`). Both sides
/// must give the same reason for every row.
struct SubtitleLearningNoiseFilterTests {
    private struct Fixture: Decodable {
        struct Row: Decodable {
            let name: String
            let pairID: UUID
            let rawText: String
            let targetText: String
            let editCount: Int
            let undoCount: Int
            let reverted: Bool
            let reviewState: SubtitleLearningNoiseFilter.ReviewState
            let sttEngine: String?
            let avgLogprob: Double?
            let editSessionSeconds: Double?
            let rejectReason: String?
            let expected: String?

            var evidence: SubtitleLearningNoiseFilter.Evidence {
                .init(
                    pairID: pairID, rawText: rawText, targetText: targetText,
                    editCount: editCount, undoCount: undoCount, reverted: reverted,
                    reviewState: reviewState, sttEngine: sttEngine,
                    averageLogProbability: avgLogprob,
                    editSessionSeconds: editSessionSeconds, rejectReason: rejectReason
                )
            }
        }
        struct MetricCase: Decodable { let raw: String; let target: String; let distance: Int }
        let language: String
        let rows: [Row]
        let metric_cases: [MetricCase]
    }

    private func fixture() throws -> Fixture {
        let url = try #require(Bundle.module.url(forResource: "noise_filter_parity_v1", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    @Test func verdictsMatchTheSharedFixture() throws {
        let fixture = try fixture()
        let verdicts = SubtitleLearningNoiseFilter.verdicts(
            language: fixture.language, pairs: fixture.rows.map(\.evidence)
        )
        #expect(verdicts.count == fixture.rows.count)
        for (row, verdict) in zip(fixture.rows, verdicts) {
            #expect(verdict?.rawValue == row.expected, "\(row.name)")
        }
        let covered = Set(fixture.rows.compactMap(\.expected))
        for reason: SubtitleLearningNoiseFilter.Reason in [
            .reverted, .noEdit, .rewrite, .mixedSession, .lowConfidence, .languageMismatch,
            .duplicatePair, .weakGroundTruth, .reviewRejected, .invalidEditMetadata, .numericSymbolOneOff
        ] {
            #expect(covered.contains(reason.rawValue), "fixture covers \(reason.rawValue)")
        }
        #expect(fixture.rows.contains { $0.expected == nil })
    }

    @Test func editDistanceMatchesTheSharedFixture() throws {
        for item in try fixture().metric_cases {
            let metrics = SubtitleLearningNoiseFilter.editMetrics(rawText: item.raw, targetText: item.target)
            #expect(metrics.distance == item.distance, "\(item.raw) -> \(item.target)")
            let longest = max(
                SubtitleLearningNoiseFilter.normalizedText(item.raw).unicodeScalars.count,
                SubtitleLearningNoiseFilter.normalizedText(item.target).unicodeScalars.count
            )
            #expect(metrics.ratio == (longest == 0 ? 0 : Double(item.distance) / Double(longest)))
        }
    }

    @Test func onlyTheDigitsOnlyReasonIsADictionaryCandidate() {
        #expect(SubtitleLearningNoiseFilter.Reason.numericSymbolOneOff.isDictionaryCandidate)
        #expect(!SubtitleLearningNoiseFilter.Reason.rewrite.isDictionaryCandidate)
    }

    @Test func aRepeatedDigitsOnlyChangeIsAPatternAndStays() {
        let once = SubtitleLearningNoiseFilter.Evidence(rawText: "값은 2,500원", targetText: "값은 2500원", editCount: 1)
        #expect(SubtitleLearningNoiseFilter.verdicts(language: "ko", pairs: [once]) == [.numericSymbolOneOff])
        #expect(SubtitleLearningNoiseFilter.verdicts(language: "ko", pairs: [once, once]) == [nil, nil])
    }

    @Test func aSpacingOnlyCorrectionIsNotADigitsOrSymbolsChange() {
        #expect(SubtitleLearningNoiseFilter.numericSymbolKey(language: "ko", rawText: "안녕 하세요", targetText: "안녕하세요") == nil)
        #expect(SubtitleLearningNoiseFilter.numericSymbolKey(language: "ko", rawText: "값은 2,500원", targetText: "값은 2,500 원") == nil)
        let spacing = SubtitleLearningNoiseFilter.Evidence(rawText: "안녕 하세요", targetText: "안녕하세요", editCount: 1)
        #expect(SubtitleLearningNoiseFilter.verdicts(language: "ko", pairs: [spacing]) == [nil])
    }

    @Test func unknownLanguagesAreNotJudgedByScript() {
        #expect(!SubtitleLearningNoiseFilter.languageMismatch(language: "vi", text: "Hello world today"))
        #expect(SubtitleLearningNoiseFilter.languageMismatch(language: "en-US", text: "안녕하세요 반갑습니다"))
        #expect(!SubtitleLearningNoiseFilter.languageMismatch(language: "ko", text: "12 34"))
    }

    @Test func invalidNumbersAreExcludedNotTrusted() {
        let pair = SubtitleLearningNoiseFilter.Evidence(
            rawText: "물을 주세요", targetText: "물 주세요", editCount: 1, averageLogProbability: .nan
        )
        #expect(SubtitleLearningNoiseFilter.verdicts(language: "ko", pairs: [pair]) == [.invalidEditMetadata])
    }
}
