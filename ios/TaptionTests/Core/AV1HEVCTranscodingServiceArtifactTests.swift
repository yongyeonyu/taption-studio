import AVFoundation
import CoreMedia
import Foundation
import Testing
@testable import Taption

struct AV1HEVCTranscodingServiceArtifactTests {
    @MainActor
    @Test func transcodesExternalAV1FixtureToHEVCWhenProvided() async throws {
        guard let sourceURL = fixtureURL() else {
            return
        }
        let outputDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionAV1HEVCTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let service = AV1HEVCTranscodingService()
        let result = try await service.transcode(
            request: AV1HEVCTranscodeRequest(
                source: .sourceURL(sourceURL),
                outputDirectory: outputDirectory
            )
        )

        #expect(FileManager.default.fileExists(atPath: result.outputURL.path))

        let outputCodec = try await firstVideoCodecFourCC(in: result.outputURL)
        #expect(["hvc1", "hev1"].contains(outputCodec))

        if let artifactURL = artifactOutputURL() {
            try FileManager.default.createDirectory(
                at: artifactURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? FileManager.default.removeItem(at: artifactURL)
            try FileManager.default.copyItem(at: result.outputURL, to: artifactURL)
        }
    }

    private func fixtureURL() -> URL? {
        if let fixturePath = ProcessInfo.processInfo.environment["TAPTION_AV1_FIXTURE_PATH"],
           !fixturePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: fixturePath)
        }
        let generated = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/tiny_av1_fixture.mp4")
        return FileManager.default.fileExists(atPath: generated.path) ? generated : nil
    }

    private func artifactOutputURL() -> URL? {
        if let artifactPath = ProcessInfo.processInfo.environment["TAPTION_AV1_ARTIFACT_OUTPUT_PATH"],
           !artifactPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: artifactPath)
        }
        let generatedFixture = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/tiny_av1_fixture.mp4")
        guard FileManager.default.fileExists(atPath: generatedFixture.path) else {
            return nil
        }
        return repoRootURL()
            .appendingPathComponent("ios/Reports/Automation/nle-c7e-tiny-av1-to-hevc-output.mp4")
    }

    private func repoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func firstVideoCodecFourCC(in url: URL) async throws -> String {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let videoTrack = try #require(tracks.first)
        let formatDescriptions = try await videoTrack.load(.formatDescriptions)
        let formatDescription = try #require(formatDescriptions.first)
        return fourCharacterCode(CMFormatDescriptionGetMediaSubType(formatDescription))
    }

    private func fourCharacterCode(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xff),
            UInt8((code >> 16) & 0xff),
            UInt8((code >> 8) & 0xff),
            UInt8(code & 0xff)
        ]
        return String(bytes: bytes, encoding: .macOSRoman) ?? ""
    }
}
