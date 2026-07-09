import Foundation
import Testing
@testable import Taption

/// item#15 — RNNoise shared-cache reuse gated by duration/sample drift bounds.
struct RNNoiseSharedCacheDriftPolicyTests {
    private let sampleRate = 48_000

    private func manifest(
        sourceDur: Double, sourceSamples: Int,
        processedDur: Double, processedSamples: Int
    ) -> RNNoiseSharedCacheDriftPolicy.Manifest {
        .init(
            sourceDurationSeconds: sourceDur, sourceSampleCount: sourceSamples,
            processedDurationSeconds: processedDur, processedSampleCount: processedSamples,
            sampleRate: sampleRate
        )
    }

    @Test func reusesWhenSourceMatchesAndProcessedWithinPadding() {
        // 10s source (480_000 samples); processed padded by ~120 samples (< 1%).
        let m = manifest(sourceDur: 10.0, sourceSamples: 480_000,
                         processedDur: 10.002, processedSamples: 480_120)
        let result = RNNoiseSharedCacheDriftPolicy.evaluate(
            manifest: m, currentSourceDurationSeconds: 10.0, currentSourceSampleCount: 480_000
        )
        #expect(result.decision == .reuse)
        #expect(result.reason == "within_bounds")
    }

    @Test func invalidatesWhenCurrentSourceDurationDrifted() {
        let m = manifest(sourceDur: 10.0, sourceSamples: 480_000,
                         processedDur: 10.0, processedSamples: 480_000)
        // A different (longer) source now → stale cache.
        let result = RNNoiseSharedCacheDriftPolicy.evaluate(
            manifest: m, currentSourceDurationSeconds: 12.0, currentSourceSampleCount: 576_000
        )
        #expect(result.decision == .invalidate)
        #expect(result.reason == "source_duration_drift")
    }

    @Test func invalidatesWhenCurrentSourceSampleCountDrifted() {
        let m = manifest(sourceDur: 10.0, sourceSamples: 480_000,
                         processedDur: 10.0, processedSamples: 480_000)
        // Same duration but far more samples than the 1% budget (4_800) allows.
        let result = RNNoiseSharedCacheDriftPolicy.evaluate(
            manifest: m, currentSourceDurationSeconds: 10.0, currentSourceSampleCount: 500_000
        )
        #expect(result.decision == .invalidate)
        #expect(result.reason == "source_sample_drift")
    }

    @Test func invalidatesTruncatedProcessedArtifact() {
        // Processed output is far shorter than its own source → corrupt/truncated.
        let m = manifest(sourceDur: 10.0, sourceSamples: 480_000,
                         processedDur: 7.5, processedSamples: 360_000)
        let result = RNNoiseSharedCacheDriftPolicy.evaluate(
            manifest: m, currentSourceDurationSeconds: 10.0, currentSourceSampleCount: 480_000
        )
        #expect(result.decision == .invalidate)
        #expect(result.reason == "processed_duration_drift")
    }
}
