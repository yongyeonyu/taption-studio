import Foundation
import Testing
import TaptionCoreEngine
@testable import Taption

/// Opt-in proof that the second engine's *real* lifecycle works on a simulator:
/// pinned download → per-file digest verification → load → CoreML inference →
/// delete.
///
/// Gated behind `TAPTION_DIARIZER_DOWNLOAD_PROOF=1` on purpose. It reaches the
/// network and pulls ~21 MB, so it must never run inside the ordinary focused
/// suites — a red lane there would report a flaky network as a product failure.
/// Run it explicitly when the artifact pin or the runtime binding changes.
struct FluidAudioEngineDownloadProofTests {
    private static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["TAPTION_DIARIZER_DOWNLOAD_PROOF"] == "1"
    }

    @Test(.enabled(if: FluidAudioEngineDownloadProofTests.isEnabled))
    func downloadsVerifiesRunsAndDeletesThePinnedEngine() async throws {
        let engine = SpeakerDiarizationEngineID.fluidAudioPyannoteCommunity1
        let manifest = SpeakerDiarizationEngineArtifacts.fluidAudioPyannoteCommunity1

        // Start clean so the proof cannot pass on a leftover install.
        SpeakerDiarizationEngineModelInstaller.delete(engine)
        #expect(SpeakerDiarizationEngineModelInstaller.installState(for: engine) == .missing)
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(
                for: engine,
                installState: .missing
            ) == .needsDownload
        )

        var lastProgress = 0.0
        let downloadStart = Date()
        let installURL = try await SpeakerDiarizationEngineModelInstaller.download(engine) {
            fraction in
            lastProgress = max(lastProgress, fraction)
        }
        let downloadSeconds = Date().timeIntervalSince(downloadStart)
        #expect(lastProgress > 0.99)

        // Verification runs against the pinned per-file digests, in the repo
        // folder layout the SDK resolves.
        let artifactURL = SpeakerDiarizationEngineModelInstaller.artifactDirectoryURL(for: engine)
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(
                manifest: manifest,
                installedAt: artifactURL
            ) == .verified
        )
        #expect(SpeakerDiarizationEngineModelInstaller.installState(for: engine) == .installed)
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(
                for: engine,
                installState: .installed
            ) == .ready
        )

        // A single flipped byte must be caught, not tolerated.
        let victim = artifactURL.appendingPathComponent("plda-parameters.json")
        let original = try Data(contentsOf: victim)
        var corrupted = original
        corrupted[0] = corrupted[0] &+ 1
        try corrupted.write(to: victim)
        #expect(SpeakerDiarizationEngineModelInstaller.installState(for: engine) == .missing)
        try original.write(to: victim)
        #expect(SpeakerDiarizationEngineModelInstaller.installState(for: engine) == .installed)

        // Real inference on the deterministic two-voice fixture.
        let turnCount = 8
        let subtitles = Self.fixtureSubtitles(turnCount: turnCount)
        let audio = SpeakerDiarizationAudio(
            samples: Self.twoVoiceSamples(turnCount: turnCount),
            sampleRate: Self.sampleRate,
            duration: Self.turnSeconds * Double(turnCount)
        )
        let residentBefore = Self.residentBytes()
        let runStart = Date()
        let result = try await FluidAudioSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles,
            modelDirectory: installURL
        )
        let runSeconds = Date().timeIntervalSince(runStart)
        let residentAfter = Self.residentBytes()

        #expect(result.analyzedSegmentCount == subtitles.count)
        #expect(result.assignments.count == subtitles.count)
        // Subtitle truth is untouched by construction: the engine only returns
        // attributions keyed by the caller's own subtitle ids.
        #expect(Set(result.assignments.map(\.segmentID)) == Set(subtitles.map(\.id)))
        // The engine has to actually separate the two voices. Before the
        // pipeline bounds were passed to the SDK this came back as one speaker
        // and Taption assigned nothing at all (field session 0C6F871B).
        #expect(result.speakerCount >= 2)
        #expect(result.selectedClusterCount >= 2)
        #expect(result.separationConfidence != .indeterminate)
        // Window accounting must name three different quantities.
        #expect(result.analyzedWindowCount > 0)
        #expect(result.subtitleWindowCount > 0)
        #expect(result.speechWindowCount > 0)

        // Same fixture through the first-party clusterer, so the two engines'
        // cluster statistics are comparable in one run.
        let builtIn = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        let audioSeconds = Self.turnSeconds * Double(turnCount)
        print(
            """
            FLUIDAUDIO_PROOF \
            download_s=\(String(format: "%.2f", downloadSeconds)) \
            bytes=\(manifest.totalByteCount) \
            infer_s=\(String(format: "%.2f", runSeconds)) \
            audio_s=\(String(format: "%.1f", audioSeconds)) \
            rtf=\(String(format: "%.3f", runSeconds / audioSeconds)) \
            rss_before_mb=\(residentBefore / (1024 * 1024)) \
            rss_after_mb=\(residentAfter / (1024 * 1024)) \
            speakers=\(result.speakerCount) \
            confidence=\(result.separationConfidence.rawValue) \
            score=\(String(format: "%.4f", result.clusterScore)) \
            k=\(result.selectedClusterCount) \
            minority=\(String(format: "%.4f", result.minorityWindowShare)) \
            analysis_windows=\(result.analyzedWindowCount) \
            subtitle_windows=\(result.subtitleWindowCount) \
            speech_windows=\(result.speechWindowCount) \
            assigned=\(result.assignments.map(\.speakerID).joined(separator: ",")) \
            multi_speaker_rows=\(result.assignments.filter { !$0.coSpeakerIDs.isEmpty }.count)
            """
        )
        print(
            """
            BUILTIN_COMPARISON \
            speakers=\(builtIn.speakerCount) \
            confidence=\(builtIn.separationConfidence.rawValue) \
            score=\(String(format: "%.4f", builtIn.clusterScore)) \
            k=\(builtIn.selectedClusterCount) \
            minority=\(String(format: "%.4f", builtIn.minorityWindowShare)) \
            analysis_windows=\(builtIn.analyzedWindowCount) \
            subtitle_windows=\(builtIn.subtitleWindowCount) \
            speech_windows=\(builtIn.speechWindowCount) \
            assigned=\(builtIn.assignments.map(\.speakerID).joined(separator: ",")) \
            multi_speaker_rows=\(builtIn.assignments.filter { !$0.coSpeakerIDs.isEmpty }.count) \
            scores_by_k=\(builtIn.clusterScoreByCount.sorted { $0.key < $1.key }
                .map { "k\($0.key)=\(String(format: "%.4f", $0.value))" }
                .joined(separator: ","))
            """
        )

        // Delete reclaims everything and returns the engine to needs-download.
        #expect(SpeakerDiarizationEngineModelInstaller.delete(engine))
        #expect(SpeakerDiarizationEngineModelInstaller.installState(for: engine) == .missing)
    }

    // MARK: - Fixture

    private static let sampleRate = 16_000
    private static let turnSeconds: Double = 4

    private static func fixtureSubtitles(turnCount: Int) -> [SubtitleSegment] {
        (0..<turnCount).map { turn in
            SubtitleSegment(
                index: turn + 1,
                start: Double(turn) * turnSeconds + 0.2,
                end: Double(turn + 1) * turnSeconds - 0.2,
                text: "Turn \(turn + 1)"
            )
        }
    }

    private static func twoVoiceSamples(turnCount: Int) -> [Int16] {
        let rate = Double(sampleRate)
        let total = Int(rate * turnSeconds) * turnCount
        var samples: [Int16] = []
        samples.reserveCapacity(total)
        var phase = 0.0
        var noiseState: UInt64 = 0x5EED_1234_ABCD_0001
        for index in 0..<total {
            let time = Double(index) / rate
            let turn = Int(time / turnSeconds)
            let pitch = (turn % 2 == 0 ? 115.0 : 205.0) * (1 + 0.05 * sin(2 * .pi * 5 * time))
            phase += 2 * .pi * pitch / rate
            var value = sin(phase) + 0.5 * sin(2 * phase) + 0.25 * sin(3 * phase)
            value /= 1.75
            noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double((noiseState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2 - 1
            value += 0.05 * noise
            samples.append(Int16(max(-1, min(1, value)) * 12_000))
        }
        return samples
    }

    private static func residentBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }
}
