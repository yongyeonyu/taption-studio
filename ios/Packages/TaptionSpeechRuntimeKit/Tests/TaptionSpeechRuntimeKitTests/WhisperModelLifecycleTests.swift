import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

@Suite("Whisper model lifecycle")
struct WhisperModelLifecycleTests {
    @Test("Caller-owned store keeps its layout while package owns verification")
    func verifiesAndDeletesCallerOwnedArtifact() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let modelFolder = root
            .appendingPathComponent("models/argmaxinc/whisperkit-coreml", isDirectory: true)
            .appendingPathComponent("openai_whisper-large-v3-v20240930_626MB", isDirectory: true)
        let lifecycle = SpeechRuntimeWhisperModelLifecycle(
            containerURL: root,
            downloader: { _, downloadBase in
                #expect(downloadBase == root)
                try FileManager.default.createDirectory(
                    at: modelFolder,
                    withIntermediateDirectories: true
                )
                try Data("model-config".utf8).write(
                    to: modelFolder.appendingPathComponent("config.json")
                )
                try Data("app-sidecar".utf8).write(
                    to: modelFolder.appendingPathComponent("taption-model-install.json")
                )
                return modelFolder
            }
        )

        let verified = try await lifecycle.downloadAndVerify(
            .largeMultilingual,
            downloadBase: root,
            excludingRelativePaths: ["taption-model-install.json"]
        )
        #expect(verified.localURL == modelFolder)
        #expect(verified.byteCount == Data("model-config".utf8).count)
        #expect(
            !FileManager.default.fileExists(
                atPath: modelFolder
                    .appendingPathComponent(SpeechRuntimeWhisperModelLifecycle.installInfoFilename)
                    .path
            )
        )
        #expect((await lifecycle.record(for: .largeMultilingual)).state == .installed)

        try await lifecycle.deleteArtifact(.largeMultilingual, at: modelFolder)
        #expect(!FileManager.default.fileExists(atPath: modelFolder.path))
        #expect((await lifecycle.record(for: .largeMultilingual)).state == .missing)
    }

    @Test("Caller-owned downloader cannot publish outside its model root")
    func rejectsArtifactOutsideDownloadRoot() async throws {
        let root = try temporaryDirectory()
        let outside = try temporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }
        let modelFolder = outside.appendingPathComponent("model", isDirectory: true)
        let lifecycle = SpeechRuntimeWhisperModelLifecycle(
            containerURL: root,
            downloader: { _, _ in
                try FileManager.default.createDirectory(
                    at: modelFolder,
                    withIntermediateDirectories: true
                )
                try Data("model-config".utf8).write(
                    to: modelFolder.appendingPathComponent("config.json")
                )
                return modelFolder
            }
        )

        await #expect(
            throws: SpeechRuntimeWhisperModelLifecycleError.downloadFailed(
                "artifact_outside_download_root"
            )
        ) {
            try await lifecycle.downloadAndVerify(
                .largeMultilingual,
                downloadBase: root
            )
        }
        #expect(FileManager.default.fileExists(atPath: modelFolder.path))
        #expect((await lifecycle.record(for: .largeMultilingual)).state == .missing)
    }

    @Test("Install verifies, publishes, reads back and deletes an artifact")
    func installReadbackDelete() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let lifecycle = SpeechRuntimeWhisperModelLifecycle(
            containerURL: root,
            downloader: { _, stagingDirectory in
                let artifact = stagingDirectory.appendingPathComponent("downloaded", isDirectory: true)
                try FileManager.default.createDirectory(at: artifact, withIntermediateDirectories: true)
                try Data("model-config".utf8).write(to: artifact.appendingPathComponent("config.json"))
                try Data("model-weights".utf8).write(to: artifact.appendingPathComponent("weights.bin"))
                return artifact
            }
        )

        let installed = try await lifecycle.install(.largeMultilingual)
        #expect(installed.modelID == .largeMultilingual)
        #expect(installed.byteCount > 0)
        #expect(installed.checksum.count == 64)
        #expect(FileManager.default.fileExists(atPath: installed.localURL.path))
        let readback = try await lifecycle.readback(.largeMultilingual)
        #expect(readback == installed)
        #expect((await lifecycle.record(for: .largeMultilingual)).state == .installed)

        try await lifecycle.delete(.largeMultilingual)
        #expect(!FileManager.default.fileExists(atPath: installed.localURL.path))
        #expect((await lifecycle.record(for: .largeMultilingual)).state == .missing)
    }

    @Test("Pinned artifact mismatch never replaces the installed directory")
    func pinnedMismatchPreservesPreviousInstall() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let counter = DownloadCounter()
        let lifecycle = SpeechRuntimeWhisperModelLifecycle(
            containerURL: root,
            downloader: { _, stagingDirectory in
                let artifact = stagingDirectory.appendingPathComponent("downloaded", isDirectory: true)
                try FileManager.default.createDirectory(at: artifact, withIntermediateDirectories: true)
                let payload = await counter.next() == 1 ? "first" : "tampered"
                try Data(payload.utf8).write(to: artifact.appendingPathComponent("weights.bin"))
                return artifact
            }
        )

        await #expect(throws: SpeechRuntimeWhisperModelLifecycleError.self) {
            try await lifecycle.install(.mediumMultilingual)
        }
        #expect((await lifecycle.record(for: .mediumMultilingual)).state == .missing)
    }

    private func temporaryDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("speech-runtime-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}

private actor DownloadCounter {
    private var value = 0

    func next() -> Int {
        value += 1
        return value
    }
}
