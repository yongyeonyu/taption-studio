import Foundation

/// Closes the on-device learning loop: user captions → fit → held-out
/// validation → authored custom bundle. Fail-closed — a bundle is only marked
/// `validated` when it explains the user's own held-out captions; an unvalidated
/// bundle is never active in the resolver. Pure and deterministic.
public nonisolated enum CustomPolicyTrainer {
    /// Trains a `.lora` (packaging) custom from the user's ground-truth captions.
    /// Returns nil when the fit is ineligible (too few samples); otherwise a
    /// bundle whose `validated`/`coverage` reflect the held-out gate.
    public static func trainLora(
        from targets: [TimedText],
        language: String,
        tuning: SubtitlePackagingPolicyFitter.Tuning = .init(),
        holdoutStride: Int = 5,
        threshold: Double = SubtitlePolicyValidation.defaultCoverageThreshold
    ) -> CustomSubtitlePolicyBundle? {
        guard let result = SubtitlePolicyValidation.fitAndValidate(
            targets,
            tuning: tuning,
            holdoutStride: holdoutStride,
            threshold: threshold
        ) else {
            return nil
        }
        return CustomSubtitlePolicyBundle(
            language: language.lowercased(),
            kind: .lora,
            packaging: result.policy,
            validated: result.report.passed,
            coverage: result.report.coverage,
            sampleCount: result.policy.sampleCount,
            trainedOnDevice: true,
            enabled: true
        )
    }
}
