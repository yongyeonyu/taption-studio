import Foundation

/// Shared-cache reuse decision for RNNoise-processed audio
/// (`rnnoise-audio-noise-reduction`, item #15, next-impl item 2).
///
/// RNNoise processes a source track once and caches the denoised output plus a
/// manifest of the source's and processed output's duration / sample count. On a
/// later request the cache may be reused only when (1) the current source still
/// matches the manifest's source within drift bounds — otherwise the source
/// changed and the cache is stale — and (2) the processed artifact stays within
/// the same bounds of its source, since RNNoise's fixed 10 ms frame padding can
/// shift the tail by a few samples but never by a large amount (a large gap means
/// a truncated/corrupt artifact). Pure and testable with no audio engine.
nonisolated enum RNNoiseSharedCacheDriftPolicy {
    nonisolated struct Manifest: Equatable, Codable, Sendable {
        let sourceDurationSeconds: Double
        let sourceSampleCount: Int
        let processedDurationSeconds: Double
        let processedSampleCount: Int
        let sampleRate: Int
    }

    nonisolated struct DriftBounds: Equatable, Sendable {
        let maxDurationDriftSeconds: Double
        /// Allowed sample drift as a fraction of the source sample count.
        let maxSampleDriftRatio: Double

        /// RNNoise frames are 10 ms; a couple of frames of tail padding is normal.
        static let `default` = DriftBounds(maxDurationDriftSeconds: 0.05, maxSampleDriftRatio: 0.01)
    }

    nonisolated enum Decision: String, Sendable {
        case reuse
        case invalidate
    }

    nonisolated struct Result: Equatable, Sendable {
        let decision: Decision
        let reason: String
    }

    /// Decide whether the cached processed audio described by `manifest` can be
    /// reused for a source of `currentSourceDurationSeconds` /
    /// `currentSourceSampleCount`.
    nonisolated static func evaluate(
        manifest: Manifest,
        currentSourceDurationSeconds: Double,
        currentSourceSampleCount: Int,
        bounds: DriftBounds = .default
    ) -> Result {
        let sourceSampleBudget = sampleBudget(for: currentSourceSampleCount, bounds: bounds)

        // (1) The manifest's source must still match the current source.
        if abs(manifest.sourceDurationSeconds - currentSourceDurationSeconds) > bounds.maxDurationDriftSeconds {
            return Result(decision: .invalidate, reason: "source_duration_drift")
        }
        if abs(manifest.sourceSampleCount - currentSourceSampleCount) > sourceSampleBudget {
            return Result(decision: .invalidate, reason: "source_sample_drift")
        }

        // (2) The processed artifact must stay within bounds of its own source.
        let processedSampleBudget = sampleBudget(for: manifest.sourceSampleCount, bounds: bounds)
        if abs(manifest.processedDurationSeconds - manifest.sourceDurationSeconds) > bounds.maxDurationDriftSeconds {
            return Result(decision: .invalidate, reason: "processed_duration_drift")
        }
        if abs(manifest.processedSampleCount - manifest.sourceSampleCount) > processedSampleBudget {
            return Result(decision: .invalidate, reason: "processed_sample_drift")
        }

        return Result(decision: .reuse, reason: "within_bounds")
    }

    private nonisolated static func sampleBudget(for sampleCount: Int, bounds: DriftBounds) -> Int {
        max(0, Int((Double(max(0, sampleCount)) * bounds.maxSampleDriftRatio).rounded()))
    }
}
