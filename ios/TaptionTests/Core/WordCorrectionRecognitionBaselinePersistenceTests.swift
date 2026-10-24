import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit
import Testing
@testable import Taption

struct WordCorrectionRecognitionBaselinePersistenceTests {
    private func makeProject() throws -> (root: URL, project: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecognitionBaseline-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (root, root.appendingPathComponent("Project.finalier"))
    }

    private func baseline() -> WordCorrectionRecognitionBaseline {
        WordCorrectionRecognitionBaseline(
            mediaIdentity: "file|source.mov|300|30000|1000",
            generationID: UUID(),
            language: "eng",
            cues: [
                .init(
                    id: UUID(),
                    startFrame: 12,
                    endFrame: 48,
                    text: "Original words",
                    observationID: "observation-12-48"
                )
            ]
        )
    }

    private func save(
        to projectURL: URL,
        baseline: WordCorrectionRecognitionBaseline?
    ) throws {
        _ = try FinalierProjectStore.publish(snapshot: TaptionFinalierSaveSnapshot(
            destinationURL: projectURL,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Edited words")],
            clips: [],
            fps: 30,
            totalFrames: 60,
            environment: .empty,
            styleSettings: .desktopDefault,
            wordCorrectionRecognitionBaseline: baseline
        ))
    }

    @Test func baselineRoundTripsAsAGenerationBlob() throws {
        let (root, projectURL) = try makeProject()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let expected = baseline()

        try save(to: projectURL, baseline: expected)

        let opened = try FinalierProjectStore.open(url: projectURL)
        #expect(opened.recognitionBaseline == expected)
        #expect(opened.generation.blobs.contains {
            $0.role == FinalierProjectPaths.recognitionBaselineRole
        })
    }

    @Test func baselineBlobTamperingIsRejectedWithoutLosingTheProject() throws {
        let (root, projectURL) = try makeProject()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        try save(to: projectURL, baseline: baseline())
        let opened = try FinalierProjectStore.open(url: projectURL)
        let ref = try #require(opened.generation.blobs.first {
            $0.role == FinalierProjectPaths.recognitionBaselineRole
        })
        let blobURL = projectURL.appendingPathComponent(ref.relativePath)
        var tampered = try Data(contentsOf: blobURL)
        tampered[0] = tampered[0] ^ 1
        try tampered.write(to: blobURL, options: .atomic)

        // Same-size corruption keeps the size check green, so the baseline
        // itself must refuse to decode into learning state: it is optional
        // context, never project truth.
        let reopened = try FinalierProjectStore.open(url: projectURL)
        #expect(reopened.recognitionBaseline == nil)
        #expect(reopened.decoded.subtitles.records.map(\.text) == ["Edited words"])
    }

    @Test func projectWithoutABaselineOpensWithNone() throws {
        let (root, projectURL) = try makeProject()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        try save(to: projectURL, baseline: nil)

        #expect(try FinalierProjectStore.open(url: projectURL).recognitionBaseline == nil)
    }

    @Test func savingWithoutABaselineDropsOnlyTheStaleBaselineBlob() throws {
        let (root, projectURL) = try makeProject()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        try save(to: projectURL, baseline: baseline())
        let working = FinalierProjectPaths.workingDirectory(for: projectURL)
        try Data("preserve".utf8).write(to: working.appendingPathComponent("Speakers-note.txt"))

        try save(to: projectURL, baseline: nil)

        let opened = try FinalierProjectStore.open(url: projectURL)
        #expect(opened.recognitionBaseline == nil)
        #expect(!opened.generation.blobs.contains { $0.role == FinalierProjectPaths.recognitionBaselineRole })
        #expect(opened.generation.sequence == 2)
        #expect(try Data(contentsOf: FinalierProjectPaths.workingDirectory(for: projectURL)
            .appendingPathComponent("Speakers-note.txt")) == Data("preserve".utf8))
    }
}
