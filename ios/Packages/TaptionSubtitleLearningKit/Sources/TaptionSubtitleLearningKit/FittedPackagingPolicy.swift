import Foundation

/// The statistically-fittable subset of a `<lang>_lora` `packaging` block,
/// produced on-device from the user's captions (P2). Field names match
/// `aiss_taption.language_lora_policy.v1` `packaging` so this serializes
/// straight into a custom policy block. The exact "compact chars" definition
/// and the full schema are pinned by the Python/Swift parity gate before any
/// custom promotes.
public nonisolated struct FittedPackagingPolicy: Equatable, Sendable, Codable {
    public let targetCompactCharsMin: Int
    public let targetCompactCharsMax: Int
    public let hardMaxCompactChars: Int
    public let minDurationSec: Double
    public let hardMaxDurationSec: Double
    public let maxCPS: Double
    public let maxDisplayLines: Int
    // Carried policy constants (not statistically fit in P1/P2) — kept so the
    // emitted block is schema-complete; may be learned later.
    public let orphanLineMaxChars: Int
    public let wordGapBreakSec: Double
    /// How many captions the fit was derived from (provenance).
    public let sampleCount: Int

    public init(
        targetCompactCharsMin: Int,
        targetCompactCharsMax: Int,
        hardMaxCompactChars: Int,
        minDurationSec: Double,
        hardMaxDurationSec: Double,
        maxCPS: Double,
        maxDisplayLines: Int,
        orphanLineMaxChars: Int,
        wordGapBreakSec: Double,
        sampleCount: Int
    ) {
        self.targetCompactCharsMin = targetCompactCharsMin
        self.targetCompactCharsMax = targetCompactCharsMax
        self.hardMaxCompactChars = hardMaxCompactChars
        self.minDurationSec = minDurationSec
        self.hardMaxDurationSec = hardMaxDurationSec
        self.maxCPS = maxCPS
        self.maxDisplayLines = maxDisplayLines
        self.orphanLineMaxChars = orphanLineMaxChars
        self.wordGapBreakSec = wordGapBreakSec
        self.sampleCount = sampleCount
    }

    private enum CodingKeys: String, CodingKey {
        case targetCompactCharsMin = "target_compact_chars_min"
        case targetCompactCharsMax = "target_compact_chars_max"
        case hardMaxCompactChars = "hard_max_compact_chars"
        case minDurationSec = "min_duration_sec"
        case hardMaxDurationSec = "hard_max_duration_sec"
        case maxCPS = "max_cps"
        case maxDisplayLines = "max_display_lines"
        case orphanLineMaxChars = "orphan_line_max_chars"
        case wordGapBreakSec = "word_gap_break_sec"
        case sampleCount = "sample_count"
    }
}
