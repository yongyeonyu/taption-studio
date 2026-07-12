import Foundation

/// Test-target-only shared-cache reuse decision for a possible future
/// RNNoise-processed audio artifact.
///
/// The policy stays outside the Taption app target until RNNoise source, model,
/// license, and device-performance acceptance is complete. A future cache may
/// be reused only when the source still matches the manifest and the processed
/// artifact remains within duration and sample-count drift bounds.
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
        let maxSampleDriftRatio: Double

        static let `default` = DriftBounds(
            maxDurationDriftSeconds: 0.05,
            maxSampleDriftRatio: 0.01
        )
    }

    nonisolated enum Decision: String, Sendable {
        case reuse
        case invalidate
    }

    nonisolated struct Result: Equatable, Sendable {
        let decision: Decision
        let reason: String
    }

    nonisolated static func evaluate(
        manifest: Manifest,
        currentSourceDurationSeconds: Double,
        currentSourceSampleCount: Int,
        bounds: DriftBounds = .default
    ) -> Result {
        let sourceSampleBudget = sampleBudget(
            for: currentSourceSampleCount,
            bounds: bounds
        )

        if abs(manifest.sourceDurationSeconds - currentSourceDurationSeconds)
            > bounds.maxDurationDriftSeconds {
            return Result(decision: .invalidate, reason: "source_duration_drift")
        }
        if abs(manifest.sourceSampleCount - currentSourceSampleCount)
            > sourceSampleBudget {
            return Result(decision: .invalidate, reason: "source_sample_drift")
        }

        let processedSampleBudget = sampleBudget(
            for: manifest.sourceSampleCount,
            bounds: bounds
        )
        if abs(manifest.processedDurationSeconds - manifest.sourceDurationSeconds)
            > bounds.maxDurationDriftSeconds {
            return Result(decision: .invalidate, reason: "processed_duration_drift")
        }
        if abs(manifest.processedSampleCount - manifest.sourceSampleCount)
            > processedSampleBudget {
            return Result(decision: .invalidate, reason: "processed_sample_drift")
        }

        return Result(decision: .reuse, reason: "within_bounds")
    }

    private nonisolated static func sampleBudget(
        for sampleCount: Int,
        bounds: DriftBounds
    ) -> Int {
        max(
            0,
            Int(
                (Double(max(0, sampleCount)) * bounds.maxSampleDriftRatio)
                    .rounded()
            )
        )
    }
}
