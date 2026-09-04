import Foundation

/// The learned split/merge behaviour (idea B) — the "deeper" part of the fit,
/// beyond packaging sizes. Maps onto the `<lang>_lora` split/merge/
/// boundary_lexicon shape: the gap the user tends to bridge vs break, and the
/// caption-ending tokens they prefer to break after.
public nonisolated struct FittedSegmentationPolicy: Equatable, Sendable, Codable {
    public struct SuffixCount: Equatable, Sendable, Codable {
        public let value: String
        public let count: Int

        public init(value: String, count: Int) {
            self.value = value
            self.count = count
        }
    }

    public let wordGapBreakSec: Double
    public let preferredBreakSuffixes: [SuffixCount]
    public let boundarySampleCount: Int

    public init(
        wordGapBreakSec: Double,
        preferredBreakSuffixes: [SuffixCount],
        boundarySampleCount: Int
    ) {
        self.wordGapBreakSec = wordGapBreakSec
        self.preferredBreakSuffixes = preferredBreakSuffixes
        self.boundarySampleCount = boundarySampleCount
    }

    private enum CodingKeys: String, CodingKey {
        case wordGapBreakSec = "word_gap_break_sec"
        case preferredBreakSuffixes = "preferred_break_suffixes"
        case boundarySampleCount = "boundary_sample_count"
    }
}
