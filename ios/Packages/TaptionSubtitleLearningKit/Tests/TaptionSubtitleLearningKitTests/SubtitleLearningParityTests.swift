import Foundation
import Testing
@testable import TaptionSubtitleLearningKit

/// Python/Swift parity harness for the on-device fit. The shared fixture
/// (`Fixtures/SubtitleLearning/fit_parity_v1.json`) pins the compact-char
/// definition and the fitted packaging output; the Python side (AISS) must
/// reproduce the same fixture byte-for-byte before any custom policy promotes.
struct SubtitleLearningParityTests {
    private struct Fixture: Decodable {
        struct CompactCase: Decodable { let text: String; let expected: Int }
        struct Caption: Decodable { let text: String; let start: Double; let end: Double }
        struct Tuning: Decodable { let min_samples: Int }
        struct FitCase: Decodable {
            let name: String
            let tuning: Tuning
            let captions: [Caption]
            let expected_packaging: FittedPackagingPolicy
        }
        let compact_char_cases: [CompactCase]
        let fit_cases: [FitCase]
    }

    private func loadFixture() throws -> Fixture {
        let url = try #require(
            Bundle.module.url(forResource: "fit_parity_v1", withExtension: "json")
        )
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    @Test func compactCharCountMatchesFixture() throws {
        for c in try loadFixture().compact_char_cases {
            #expect(
                LearnedSubtitleStatisticsAggregator.compactCharCount(c.text) == c.expected,
                "compact chars for \(c.text)"
            )
        }
    }

    @Test func compactCharCountUsesNormalizedExtendedGraphemes() {
        #expect(LearnedSubtitleStatisticsAggregator.compactCharCount("e\u{301}") == 1)
        #expect(LearnedSubtitleStatisticsAggregator.compactCharCount("👨‍👩‍👧‍👦") == 1)
        #expect(LearnedSubtitleStatisticsAggregator.compactCharCount("🇰🇷🇺🇸") == 2)
    }

    @Test func fittedPackagingMatchesFixture() throws {
        for fitCase in try loadFixture().fit_cases {
            let targets = fitCase.captions.map { TimedText(text: $0.text, start: $0.start, end: $0.end) }
            var tuning = SubtitlePackagingPolicyFitter.Tuning()
            tuning.minSamples = fitCase.tuning.min_samples
            let fitted = SubtitlePackagingPolicyFitter.fit(targets, tuning: tuning)
            #expect(fitted == fitCase.expected_packaging, "fit case \(fitCase.name)")
        }
    }
}
