import Foundation

/// Aggregated statistics over the user's ground-truth captions — the on-device
/// inputs from which the statistical fit (P2) derives the `<lang>_lora` /
/// `<lang>_dl` policy parameters (target compact chars, duration, CPS, lines).
/// This is the extraction/aggregation stage; the parameter fit + Python/Swift
/// parity gate come next. Pure Foundation.
public nonisolated struct LearnedSubtitleStatistics: Equatable, Sendable {
    public let sampleCount: Int
    public let compactCharsMin: Int
    public let compactCharsMedian: Int
    public let compactCharsMax: Int
    public let durationMedianSec: Double
    public let cpsMedian: Double
    public let cpsMax: Double
    public let medianLineCount: Int

    public static let empty = LearnedSubtitleStatistics(
        sampleCount: 0,
        compactCharsMin: 0, compactCharsMedian: 0, compactCharsMax: 0,
        durationMedianSec: 0, cpsMedian: 0, cpsMax: 0, medianLineCount: 0
    )
}

public nonisolated enum LearnedSubtitleStatisticsAggregator {
    /// Compact character count — the pinned parity definition: count of extended
    /// grapheme clusters that are NOT Unicode whitespace, on NFC-normalized text.
    /// NFC keeps composed/decomposed Hangul (and combining marks) deterministic
    /// so the Swift and Python fits agree. See the parity fixture + spec.
    public static func compactCharCount(_ text: String) -> Int {
        text.precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace }.count
    }

    public static func lineCount(_ text: String) -> Int {
        max(1, text.split(whereSeparator: \.isNewline).count)
    }

    public static func aggregate(_ targets: [TimedText]) -> LearnedSubtitleStatistics {
        let usable = targets.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !usable.isEmpty else { return .empty }

        let chars = usable.map { compactCharCount($0.text) }
        let durations = usable.map(\.duration)
        let cps: [Double] = usable.map { span in
            let c = Double(compactCharCount(span.text))
            return span.duration > 0 ? c / span.duration : 0
        }
        let lines = usable.map { lineCount($0.text) }

        return LearnedSubtitleStatistics(
            sampleCount: usable.count,
            compactCharsMin: chars.min() ?? 0,
            compactCharsMedian: median(chars),
            compactCharsMax: chars.max() ?? 0,
            durationMedianSec: median(durations),
            cpsMedian: median(cps),
            cpsMax: cps.max() ?? 0,
            medianLineCount: median(lines)
        )
    }

    static func median(_ values: [Int]) -> Int {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[mid] }
        return (sorted[mid - 1] + sorted[mid]) / 2
    }
}
