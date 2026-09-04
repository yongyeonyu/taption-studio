import Foundation

/// Fits the deterministic subtitle-style policy from user-reviewed captions.
/// This is not LoRA training and does not update a neural model. Fail-closed —
/// a bundle is only marked `validated` when it explains the user's own held-out
/// captions; an unvalidated bundle is never active in the resolver.
public nonisolated enum CustomPolicyTrainer {
    /// Fits the user's subtitle style policy from reviewed captions.
    /// Returns nil when the fit is ineligible (too few samples); otherwise a
    /// bundle whose `validated`/`coverage` reflect the held-out gate.
    public static func fitStylePolicy(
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

    /// Compatibility entry point for existing persisted policy tests. New UI
    /// and runtime code must use `fitStylePolicy`; the resulting bundle remains
    /// in the existing `.lora` storage slot only for schema compatibility.
    @available(*, deprecated, renamed: "fitStylePolicy")
    public static func trainLora(
        from targets: [TimedText],
        language: String,
        tuning: SubtitlePackagingPolicyFitter.Tuning = .init(),
        holdoutStride: Int = 5,
        threshold: Double = SubtitlePolicyValidation.defaultCoverageThreshold
    ) -> CustomSubtitlePolicyBundle? {
        fitStylePolicy(
            from: targets,
            language: language,
            tuning: tuning,
            holdoutStride: holdoutStride,
            threshold: threshold
        )
    }
}
