import Foundation
import TaptionCoreEngine
import TaptionProjectFormatKit
import Testing
@testable import Taption

struct WordCorrectionRecognitionBaselinePersistenceTests {
    private func makeProject() throws -> (root: URL, project: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecognitionBaseline-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return (root, root.appendingPathComponent("Project.fcpxml"))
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
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/recognition-baseline-source.mov"),
            duration: 2,
            fps: 30,
            width: 1920,
            height: 1080
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: projectURL,
            video: video,
            subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Edited words")],
            clips: [],
            environment: .empty,
            styleSettings: .desktopDefault,
            wordCorrectionRecognitionBaseline: baseline
        )
    }

    @Test func baselineRoundTripsAsManifestBoundAsset() throws {
        let (root, projectURL) = try makeProject()
        defer { try? FileManager.default.removeItem(at: root) }
        let expected = baseline()

        try save(to: projectURL, baseline: expected)

        #expect(
            try TaptionFCPXMLProjectAssetsReader.validatedRecognitionBaseline(for: projectURL)
                == expected
        )
        let manifest = try JSONDecoder().decode(
            TaptionProjectAssetManifest.self,
            from: Data(contentsOf: TaptionFCPXMLProjectWriter.manifestURL(for: projectURL))
        )
        let assetName = TaptionFCPXMLProjectWriter
            .recognitionOriginalSubtitlesURL(for: projectURL).lastPathComponent
        #expect(manifest.entry(relativePath: assetName, role: "recognition_original_subtitles") != nil)
        #expect(
            TaptionFCPXMLProjectWriter.saveGenerationTargets(for: projectURL)
                .contains { $0.relativePath == assetName && $0.role == "recognition_original_subtitles" }
        )
    }

    @Test func baselineHashTamperingIsRejected() throws {
        let (root, projectURL) = try makeProject()
        defer { try? FileManager.default.removeItem(at: root) }
        try save(to: projectURL, baseline: baseline())
        let baselineURL = TaptionFCPXMLProjectWriter
            .recognitionOriginalSubtitlesURL(for: projectURL)
        var tamperedData = try Data(contentsOf: baselineURL)
        tamperedData[0] = tamperedData[0] ^ 1
        try tamperedData.write(to: baselineURL, options: .atomic)

        #expect(throws: TaptionFCPXMLProjectAssetsError.self) {
            try TaptionFCPXMLProjectAssetsReader.validatedRecognitionBaseline(for: projectURL)
        }
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: projectURL) != nil)
    }

    @Test func legacyManifestWithoutBaselineReturnsNil() throws {
        let (root, projectURL) = try makeProject()
        defer { try? FileManager.default.removeItem(at: root) }
        try save(to: projectURL, baseline: nil)

        #expect(
            try TaptionFCPXMLProjectAssetsReader.validatedRecognitionBaseline(for: projectURL)
                == nil
        )
    }

    @Test func savingWithoutBaselineRemovesOnlyTheStaleBaselineAsset() throws {
        let (root, projectURL) = try makeProject()
        defer { try? FileManager.default.removeItem(at: root) }
        try save(to: projectURL, baseline: baseline())
        let baselineURL = TaptionFCPXMLProjectWriter
            .recognitionOriginalSubtitlesURL(for: projectURL)
        let speechAnalysisURL = TaptionFCPXMLProjectWriter
            .speechTimelineAnalysisURL(for: projectURL)
        let unrelatedURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
            .appendingPathComponent("unrelated-user-file.txt")
        try Data("preserve".utf8).write(to: unrelatedURL)

        try save(to: projectURL, baseline: nil)

        #expect(!FileManager.default.fileExists(atPath: baselineURL.path))
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedRecognitionBaseline(for: projectURL) == nil)
        #expect(FileManager.default.fileExists(atPath: TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL).path))
        #expect(FileManager.default.fileExists(atPath: TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL).path))
        #expect(!FileManager.default.fileExists(atPath: speechAnalysisURL.path))
        #expect(try Data(contentsOf: unrelatedURL) == Data("preserve".utf8))
    }
}
