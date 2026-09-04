import Foundation

/// Held-out validation of a fitted packaging policy against the user's own
/// captions — the fail-closed promotion gate. A custom policy may only go active
/// if it explains a held-out slice of the user's ground truth within tolerance;
/// otherwise the resolver keeps the built-in/generic. Pure and deterministic.
public nonisolated enum SubtitlePolicyValidation {
    public struct Report: Equatable, Sendable {
        public let heldOutCount: Int
        public let coveredCount: Int
        public let coverage: Double
        public let passed: Bool
    }

    public static let defaultCoverageThreshold = 0.85

    /// Deterministic split: every `holdoutStride`-th caption (by index) is held
    /// out for validation, the rest train the fit. Stride 5 ≈ 20% held out.
    public static func split(
        _ targets: [TimedText],
        holdoutStride: Int = 5
    ) -> (train: [TimedText], heldOut: [TimedText]) {
        guard holdoutStride > 1 else { return (targets, []) }
        var train: [TimedText] = []
        var heldOut: [TimedText] = []
        for (index, span) in targets.enumerated() {
            if index % holdoutStride == holdoutStride - 1 {
                heldOut.append(span)
            } else {
                train.append(span)
            }
        }
        return (train, heldOut)
    }

    /// A held-out caption is "covered" when its compact-char count is within the
    /// policy's target..hardMax band and its duration/CPS respect the caps.
    public static func isCovered(_ span: TimedText, by policy: FittedPackagingPolicy) -> Bool {
        let chars = LearnedSubtitleStatisticsAggregator.compactCharCount(span.text)
        guard chars >= 1 else { return true } // empty/whitespace: not a counterexample
        let withinChars = chars >= policy.targetCompactCharsMin && chars <= policy.hardMaxCompactChars
        let withinDuration = span.duration + 1e-9 >= policy.minDurationSec
            && span.duration <= policy.hardMaxDurationSec + 1e-9
        let cps = span.duration > 0 ? Double(chars) / span.duration : 0
        let withinCPS = cps <= policy.maxCPS + 1e-9
        return withinChars && withinDuration && withinCPS
    }

    public static func validate(
        _ policy: FittedPackagingPolicy,
        against heldOut: [TimedText],
        threshold: Double = defaultCoverageThreshold
    ) -> Report {
        let usable = heldOut.filter {
            !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.duration > 0
        }
        guard !usable.isEmpty else {
            // No held-out evidence — cannot prove the custom is safe (fail-closed).
            return Report(heldOutCount: 0, coveredCount: 0, coverage: 0, passed: false)
        }
        let covered = usable.filter { isCovered($0, by: policy) }.count
        let coverage = Double(covered) / Double(usable.count)
        return Report(
            heldOutCount: usable.count,
            coveredCount: covered,
            coverage: coverage,
            passed: coverage >= threshold
        )
    }

    /// Splits, fits on the training slice, validates on the held-out slice.
    /// Returns nil when the fit itself is not eligible (too few samples).
    public static func fitAndValidate(
        _ targets: [TimedText],
        tuning: SubtitlePackagingPolicyFitter.Tuning = .init(),
        holdoutStride: Int = 5,
        threshold: Double = defaultCoverageThreshold
    ) -> (policy: FittedPackagingPolicy, report: Report)? {
        let (train, heldOut) = split(targets, holdoutStride: holdoutStride)
        guard let policy = SubtitlePackagingPolicyFitter.fit(train, tuning: tuning) else { return nil }
        let report = validate(policy, against: heldOut, threshold: threshold)
        return (policy, report)
    }
}
