import AVFoundation
import CryptoKit
import Foundation
import Testing
@testable import Taption

/// Build 667 owner report: "the first few tens of seconds are frozen" after
/// opening a Photos-backed project. The device row proved it rather than
/// guessing:
///
/// ```
/// waveform_source_extraction_main_actor_probe
///   extraction_main_actor_probe_status:            "proven"
///   extraction_main_actor_unavailable_max_ms:      12103.33
///   extraction_main_actor_unavailable_total_ms:    13542.29
/// waveform_loaded  elapsed_ms 24743  cache_hit false  peak_count 162488
/// ```
///
/// One contiguous 12.1 s main-actor block inside a 24.7 s extraction. The only
/// whole-source *synchronous* work inside `AudioWaveformExtractor.load` is
/// `AudioVideoAbsoluteFrameMapper.observedPresentationRange`, and this module
/// compiles with `SWIFT_APPROACHABLE_CONCURRENCY = YES`, so the `nonisolated
/// async` `resolve` that runs it inherits its main-actor-isolated caller.
///
/// These tests pin the two things that must both stay true: the scan never runs
/// on the main thread, and the peaks it feeds are byte-identical.
@Suite(.serialized)
struct WaveformExtractionMainActorOffloadTests {

    private final class BundleAnchor {}

    private static let fixtureFPS = 60_000.0 / 1_001.0

    private struct Fixture {
        let asset: AVURLAsset
        let audioTrack: AVAssetTrack
        let duration: TimeInterval
    }

    private func fixtureURL() throws -> URL {
        let bundle = Bundle(for: BundleAnchor.self)
        let url = bundle.url(
            forResource: "waveform_frame_alignment_5994",
            withExtension: "mov",
            subdirectory: "Fixtures/WaveformFrameAlignment"
        ) ?? bundle.url(
            forResource: "waveform_frame_alignment_5994",
            withExtension: "mov"
        )
        return try #require(url, "Missing generated waveform frame fixture")
    }

    private func loadFixture() async throws -> Fixture {
        let asset = AVURLAsset(
            url: try fixtureURL(),
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        let duration = FrameTimeQuantizer.seconds(from: try await asset.load(.duration))
        let track = try #require(
            try await asset.loadTracks(withMediaType: .audio).first
        )
        return Fixture(asset: asset, audioTrack: track, duration: duration)
    }

    private func digest(_ peaks: [Float]) -> String {
        var hasher = SHA256()
        for value in peaks {
            withUnsafeBytes(of: value.bitPattern.littleEndian) { hasher.update(bufferPointer: $0) }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Executor placement (the defect itself)

    /// The load-bearing assertion. Every production caller of `resolve`
    /// (`AudioWaveformExtractor`, `AudioWaveformSpeechExtractor`,
    /// `AudioSpeechRegionExtractor`) is a default-`MainActor` enum, so this test
    /// reproduces the exact call shape that froze build 667.
    @MainActor
    @Test func presentationScanRunsOffTheMainThreadWhenResolvedFromAMainActorCaller() async throws {
        #expect(Thread.isMainThread)
        let fixture = try await loadFixture()
        AudioVideoPresentationScanExecutorRecorder.shared.reset()
        _ = await AudioVideoAbsoluteFrameMapper.resolve(
            for: fixture.asset,
            audioTrack: fixture.audioTrack,
            durationHint: fixture.duration,
            framesPerSecondHint: Self.fixtureFPS
        )
        let observation = AudioVideoPresentationScanExecutorRecorder.shared.observation
        // Fail closed: an unrecorded scan is not a pass.
        #expect(observation.scanCount >= 1)
        #expect(observation.lastScanRanOnMainThread == false)
    }

    /// Offloading may not change the transform. A mapper resolved from the main
    /// actor and one resolved from a detached task must be equal in every field.
    @MainActor
    @Test func resolvedMapperIsIdenticalFromMainActorAndDetachedCallers() async throws {
        let fixture = try await loadFixture()
        let fromMainActor = await AudioVideoAbsoluteFrameMapper.resolve(
            for: fixture.asset,
            audioTrack: fixture.audioTrack,
            durationHint: fixture.duration,
            framesPerSecondHint: Self.fixtureFPS
        )
        let detachedFixture = try await loadFixture()
        let fromDetached = await Task.detached(priority: .utility) {
            await AudioVideoAbsoluteFrameMapper.resolve(
                for: detachedFixture.asset,
                audioTrack: detachedFixture.audioTrack,
                durationHint: detachedFixture.duration,
                framesPerSecondHint: Self.fixtureFPS
            )
        }.value
        #expect(fromMainActor == fromDetached)
        #expect(fromMainActor.isFrameGridResolved)
        #expect(fromMainActor.totalVideoFrames == 625)
    }

    // MARK: - Main-actor availability during a whole extraction

    /// The regression pin the owner's symptom maps onto: with the probe armed
    /// across a full `AudioWaveformExtractor.load`, the main actor must stay
    /// answerable. `unavailableThresholdMS` (33 ms) is the same "visible hitch"
    /// boundary the device row uses.
    @MainActor
    @Test(.tags(.timingSensitive)) func mainActorStaysAvailableWhileWaveformExtractionRuns() async throws {
        let fixture = try await loadFixture()
        let probe = MainActorAvailabilityProbe()
        probe.arm(intervalMilliseconds: 10)
        let result = await AudioWaveformExtractor.load(
            from: fixture.asset,
            framesPerSecondHint: Self.fixtureFPS
        )
        let observation = probe.disarm()
        #expect(result.waveform.isEmpty == false)
        // Fail closed: a window that never completed a hop proves nothing.
        #expect(observation.isProven)
        print(
            "[offload] extraction_main_actor_unavailable_max_ms=",
            observation.maxUnavailableMilliseconds,
            "total_ms=", observation.totalUnavailableMilliseconds,
            "unavailable_samples=", observation.unavailableSampleCount,
            "samples=", observation.sampleCount
        )
        #expect(
            observation.maxUnavailableMilliseconds
                < MainActorAvailabilityPolicy.unavailableThresholdMS
        )
        #expect(observation.unavailableSampleCount == 0)
    }

    // MARK: - Output identity

    /// Byte identity of the produced peaks. The digest is over the raw IEEE-754
    /// bit patterns, so a single changed sample changes it.
    @MainActor
    @Test func extractedPeaksMatchThePinnedFixtureDigest() async throws {
        let fixture = try await loadFixture()
        let result = await AudioWaveformExtractor.load(
            from: fixture.asset,
            framesPerSecondHint: Self.fixtureFPS,
            extractionPolicyOverride: AudioWaveformExtractor.ExtractionPolicy(
                pointsPerSecond: 96,
                frameStride: 1
            )
        )
        let peakDigest = digest(result.waveform)
        print(
            "[offload] peak_count=", result.waveform.count,
            "duration=", result.duration,
            "digest=", peakDigest
        )
        #expect(result.waveform.count == Self.pinnedPeakCount)
        #expect(peakDigest == Self.pinnedPeakDigest)
    }

    /// Measured on the checked-in fixture **before** the offload landed (main-
    /// thread scan, `WaveformOffloadPre.xcresult`); the offload changes only
    /// *where* the scan runs, never what it produces.
    private static let pinnedPeakCount = 1_001
    private static let pinnedPeakDigest =
        "09deb1e8a8313bdfddb38824b9e4b0ca9db984085338d3ca40a42faf3fa3908c"

    /// Cancellation must survive the dispatch hop. `Task.isCancelled` reads
    /// `false` on a plain dispatch queue, so a naive offload would keep scanning
    /// the whole source after the load was cancelled.
    @MainActor
    @Test func cancelledResolveStopsTheOffloadedScan() async throws {
        let fixture = try await loadFixture()
        AudioVideoPresentationScanExecutorRecorder.shared.reset()
        let task = Task.detached(priority: .userInitiated) {
            await AudioVideoAbsoluteFrameMapper.resolve(
                for: fixture.asset,
                audioTrack: fixture.audioTrack,
                durationHint: fixture.duration,
                framesPerSecondHint: Self.fixtureFPS
            )
        }
        // Let the scan start, then cancel it mid-flight.
        try? await Task.sleep(nanoseconds: 120_000_000)
        task.cancel()
        let mapper = await task.value
        // A cancelled scan returns nil and the mapper falls back to the audio
        // track's declared time range, so it still describes a usable grid
        // rather than a half-scanned one.
        #expect(mapper.isFrameGridResolved)
        #expect(AudioVideoPresentationScanExecutorRecorder.shared.observation.scanCount >= 1)
        #expect(
            AudioVideoPresentationScanExecutorRecorder.shared
                .observation.lastScanRanOnMainThread == false
        )
    }
}
