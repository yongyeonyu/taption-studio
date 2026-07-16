import Foundation
import Testing
@testable import Taption

struct SpeakerDiarizationCoordinatorTests {
    private struct StubEngine: SpeakerDiarizationEngine {
        let turns: [DiarizedSpeakerTurn]
        func diarize(audioURL: URL, modelDirectoryURL: URL) async throws -> [DiarizedSpeakerTurn] {
            turns
        }
    }

    private func makeInstalledModel(
        artifacts: [String]
    ) throws -> (base: URL, descriptor: DiarizationModelDescriptor) {
        let fm = FileManager.default
        let base = fm.temporaryDirectory
            .appendingPathComponent("diar-coord-\(UUID().uuidString)", isDirectory: true)
        let modelDir = DiarizationModelStorage.modelDirectoryURL(for: .fluidAudioCommunity1, baseURL: base)
        for path in artifacts {
            let fileURL = modelDir.appendingPathComponent(path)
            try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: fileURL)
        }
        let descriptor = DiarizationModelDescriptor(
            id: .fluidAudioCommunity1,
            displayName: "Test",
            engine: "Test",
            mirrorBaseURLString: "https://example.invalid/",
            artifactRelativePaths: artifacts,
            checksum: "abc",
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            expectedByteCount: 1
        )
        return (base, descriptor)
    }

    private var sampleSegments: [SubtitleSegment] {
        [
            SubtitleSegment(index: 1, start: 0, end: 2, text: "a"),
            SubtitleSegment(index: 2, start: 2, end: 4, text: "b")
        ]
    }

    @Test func missingModelDirectoryYieldsModelNotInstalled() async {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("diar-empty-\(UUID().uuidString)", isDirectory: true)
        let (_, descriptor) = try! makeInstalledModel(artifacts: ["config.json"])
        let coordinator = SpeakerDiarizationCoordinator(
            baseURL: base,
            resolveDescriptor: { _ in descriptor }
        )
        let outcome = await coordinator.diarize(
            segments: sampleSegments,
            audioURL: URL(fileURLWithPath: "/dev/null"),
            modelID: .fluidAudioCommunity1
        )
        #expect(outcome == .modelNotInstalled)
    }

    @Test func placeholderEngineYieldsEngineUnavailableWhenModelPresent() async throws {
        let installed = try makeInstalledModel(artifacts: ["config.json"])
        defer { try? FileManager.default.removeItem(at: installed.base) }
        let coordinator = SpeakerDiarizationCoordinator(
            engine: UnavailableSpeakerDiarizationEngine(),
            baseURL: installed.base,
            resolveDescriptor: { _ in installed.descriptor }
        )
        let outcome = await coordinator.diarize(
            segments: sampleSegments,
            audioURL: URL(fileURLWithPath: "/dev/null"),
            modelID: .fluidAudioCommunity1
        )
        #expect(outcome == .engineUnavailable)
    }

    @Test func stubEngineTurnsAreMappedOntoSegments() async throws {
        let installed = try makeInstalledModel(artifacts: ["config.json"])
        defer { try? FileManager.default.removeItem(at: installed.base) }
        let engine = StubEngine(turns: [
            DiarizedSpeakerTurn(speakerIndex: 0, startSeconds: 0, endSeconds: 2),
            DiarizedSpeakerTurn(speakerIndex: 1, startSeconds: 2, endSeconds: 4)
        ])
        let coordinator = SpeakerDiarizationCoordinator(
            engine: engine,
            baseURL: installed.base,
            resolveDescriptor: { _ in installed.descriptor }
        )
        let outcome = await coordinator.diarize(
            segments: sampleSegments,
            audioURL: URL(fileURLWithPath: "/dev/null"),
            modelID: .fluidAudioCommunity1
        )
        guard case let .applied(segments, speakerCount) = outcome else {
            Issue.record("expected .applied, got \(outcome)")
            return
        }
        #expect(segments[0].speaker == "00")
        #expect(segments[1].speaker == "01")
        #expect(speakerCount == 2)
    }

    @Test func emptyTurnsYieldNoTurns() async throws {
        let installed = try makeInstalledModel(artifacts: ["config.json"])
        defer { try? FileManager.default.removeItem(at: installed.base) }
        let coordinator = SpeakerDiarizationCoordinator(
            engine: StubEngine(turns: []),
            baseURL: installed.base,
            resolveDescriptor: { _ in installed.descriptor }
        )
        let outcome = await coordinator.diarize(
            segments: sampleSegments,
            audioURL: URL(fileURLWithPath: "/dev/null"),
            modelID: .fluidAudioCommunity1
        )
        #expect(outcome == .noTurns)
    }
}
