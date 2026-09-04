import Foundation

/// Fits a `FittedPackagingPolicy` from the user's ground-truth captions using
/// robust percentiles of their own distributions (P2 statistical fit — the
/// on-device stand-in for AISS's neural distillation, producing the same policy
/// contract). Pure and deterministic. Fail-closed: too few samples returns nil.
public nonisolated enum SubtitlePackagingPolicyFitter {
    public struct Tuning: Sendable {
        public var minSamples: Int = 20
        public var targetLowPercentile: Double = 0.25
        public var targetHighPercentile: Double = 0.75
        public var hardCharsPercentile: Double = 0.95
        public var minDurationPercentile: Double = 0.05
        public var hardDurationPercentile: Double = 0.90
        public var maxCPSPercentile: Double = 0.90
        // Safety clamps so a noisy fit cannot produce degenerate policy.
        public var absoluteMinDurationSec: Double = 0.3
        public var absoluteMaxDurationSec: Double = 10.0
        public var absoluteMaxCPSCeiling: Double = 25.0
        public var absoluteMaxCPSFloor: Double = 5.0
        public var absoluteHardCharsCeiling: Int = 60
        public init() {}
    }

    public static func fit(_ targets: [TimedText], tuning: Tuning = Tuning()) -> FittedPackagingPolicy? {
        let usable = targets.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.duration > 0
        }
        guard usable.count >= tuning.minSamples else { return nil }

        let chars = usable.map { LearnedSubtitleStatisticsAggregator.compactCharCount($0.text) }.sorted()
        let durations = usable.map(\.duration).sorted()
        let cps = usable.map { span -> Double in
            Double(LearnedSubtitleStatisticsAggregator.compactCharCount(span.text)) / span.duration
        }.sorted()
        let lines = usable.map { LearnedSubtitleStatisticsAggregator.lineCount($0.text) }

        let targetMin = percentile(chars, tuning.targetLowPercentile)
        var targetMax = percentile(chars, tuning.targetHighPercentile)
        targetMax = max(targetMax, targetMin)
        let hardChars = min(
            tuning.absoluteHardCharsCeiling,
            max(percentile(chars, tuning.hardCharsPercentile), targetMax + 2)
        )

        let minDuration = max(tuning.absoluteMinDurationSec, percentile(durations, tuning.minDurationPercentile))
        let hardDuration = min(
            tuning.absoluteMaxDurationSec,
            max(minDuration + 0.1, percentile(durations, tuning.hardDurationPercentile))
        )

        let maxCPS = min(
            tuning.absoluteMaxCPSCeiling,
            max(tuning.absoluteMaxCPSFloor, percentile(cps, tuning.maxCPSPercentile))
        )

        return FittedPackagingPolicy(
            targetCompactCharsMin: targetMin,
            targetCompactCharsMax: targetMax,
            hardMaxCompactChars: hardChars,
            minDurationSec: round2(minDuration),
            hardMaxDurationSec: round2(hardDuration),
            maxCPS: round2(maxCPS),
            maxDisplayLines: max(1, LearnedSubtitleStatisticsAggregator.median(lines)),
            orphanLineMaxChars: 4,
            wordGapBreakSec: 0.65,
            sampleCount: usable.count
        )
    }

    /// Nearest-rank percentile of a pre-sorted array.
    static func percentile(_ sorted: [Int], _ p: Double) -> Int {
        guard !sorted.isEmpty else { return 0 }
        let idx = clampedIndex(p, count: sorted.count)
        return sorted[idx]
    }

    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let idx = clampedIndex(p, count: sorted.count)
        return sorted[idx]
    }

    private static func clampedIndex(_ p: Double, count: Int) -> Int {
        let raw = Int((Double(count - 1) * min(max(0, p), 1)).rounded())
        return min(max(0, raw), count - 1)
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
