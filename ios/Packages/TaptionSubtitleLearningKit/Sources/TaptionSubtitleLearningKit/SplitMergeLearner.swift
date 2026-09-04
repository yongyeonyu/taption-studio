import Foundation

/// Learns the user's split/merge behaviour from their captions + the raw STT
/// spans (idea B). Two signals:
///   • gaps the user BRIDGED (internal to a merged target, from raw spans) vs
///     gaps they BROKE at (between consecutive target captions) → the
///     `word_gap_break_sec` threshold that separates merge from split;
///   • the ending token of a target caption at each split boundary → the
///     preferred "break after" suffixes (a boundary lexicon).
/// Pure and deterministic.
public enum SplitMergeLearner {
    public struct Tuning: Sendable {
        public var minBoundaries: Int = 8
        public var maxSuffixes: Int = 20
        public var absoluteMinGapSec: Double = 0.1
        public var absoluteMaxGapSec: Double = 2.0
        public var defaultGapBreakSec: Double = 0.65
        public init() {}
    }

    public static func learn(
        raw: [TimedText],
        target: [TimedText],
        tuning: Tuning = Tuning()
    ) -> FittedSegmentationPolicy? {
        let orderedTarget = target
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.end > $0.start }
            .sorted { $0.start < $1.start }
        guard orderedTarget.count >= 2 else { return nil }
        let orderedRaw = raw.sorted { $0.start < $1.start }

        // Break gaps: between consecutive target captions (the user kept these apart).
        var breakGaps: [Double] = []
        for i in 0..<(orderedTarget.count - 1) {
            let gap = orderedTarget[i + 1].start - orderedTarget[i].end
            if gap >= 0 { breakGaps.append(gap) }
        }

        // Bridged gaps: internal to each target, between the raw spans it merged.
        var bridgedGaps: [Double] = []
        for targetSpan in orderedTarget {
            let inside = orderedRaw.filter {
                $0.start < targetSpan.end && $0.end > targetSpan.start
            }
            guard inside.count > 1 else { continue }
            for j in 0..<(inside.count - 1) {
                let gap = inside[j + 1].start - inside[j].end
                if gap > 0 { bridgedGaps.append(gap) }
            }
        }

        let gapBreak = wordGapBreak(bridged: bridgedGaps, break: breakGaps, tuning: tuning)

        // Preferred break suffixes: the last eojeol of each caption that is
        // followed by another (i.e. a real split boundary).
        var suffixCounts: [String: Int] = [:]
        var boundaryCount = 0
        for i in 0..<(orderedTarget.count - 1) {
            guard let suffix = lastEojeol(orderedTarget[i].text) else { continue }
            suffixCounts[suffix, default: 0] += 1
            boundaryCount += 1
        }
        guard boundaryCount >= tuning.minBoundaries else { return nil }

        var suffixes: [FittedSegmentationPolicy.SuffixCount] = suffixCounts.map { key, value in
            FittedSegmentationPolicy.SuffixCount(value: key, count: value)
        }
        suffixes.sort { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.value < rhs.value
        }
        if suffixes.count > tuning.maxSuffixes {
            suffixes = Array(suffixes.prefix(tuning.maxSuffixes))
        }

        return FittedSegmentationPolicy(
            wordGapBreakSec: gapBreak,
            preferredBreakSuffixes: suffixes,
            boundarySampleCount: boundaryCount
        )
    }

    static func wordGapBreak(bridged: [Double], break breakGaps: [Double], tuning: Tuning) -> Double {
        let clamp = { (v: Double) in min(tuning.absoluteMaxGapSec, max(tuning.absoluteMinGapSec, v)) }
        let value: Double
        if let maxBridged = bridged.max(), let minBreak = breakGaps.min() {
            value = maxBridged < minBreak ? (maxBridged + minBreak) / 2 : maxBridged + 0.05
        } else if let maxBridged = bridged.max() {
            value = maxBridged + 0.05
        } else if !breakGaps.isEmpty {
            value = percentile(breakGaps.sorted(), 0.10)
        } else {
            value = tuning.defaultGapBreakSec
        }
        return (clamp(value) * 100).rounded() / 100
    }

    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let idx = min(max(0, Int((Double(sorted.count - 1) * p).rounded())), sorted.count - 1)
        return sorted[idx]
    }

    /// Last whitespace-delimited token (punctuation-trimmed); falls back to the
    /// last non-whitespace grapheme for space-less scripts.
    static func lastEojeol(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let token = trimmed.split(whereSeparator: \.isWhitespace).last {
            let cleaned = String(token).trimmingCharacters(
                in: CharacterSet.punctuationCharacters.union(.symbols)
            )
            if !cleaned.isEmpty { return cleaned }
        }
        return trimmed.last.map(String.init)
    }
}
