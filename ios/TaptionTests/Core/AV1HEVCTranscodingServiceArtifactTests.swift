import AVFoundation
import CoreMedia
import Foundation
import Testing
import XCTest
@testable import Taption

struct AV1HEVCTranscodingServiceArtifactTests {
    @MainActor
    @Test func transcodesExternalAV1FixtureToHEVCWhenProvided() async throws {
        guard AV1HEVCTranscodingServiceArtifactHarness.fixtureURL() != nil else {
            if AV1HEVCTranscodingServiceArtifactHarness.isStrictRehearsal {
                throw AV1HEVCTranscodingServiceArtifactHarness.ArtifactError.missingStrictFixtureEnvironment
            }
            return
        }
        let outputCodec = try await AV1HEVCTranscodingServiceArtifactHarness.transcodeAndCopyArtifact()
        #expect(["hvc1", "hev1"].contains(outputCodec))
    }
}

final class AV1HEVCTranscodingServiceArtifactXCTests: XCTestCase {
    @MainActor
    func testTranscodesExternalAV1FixtureToHEVCWhenProvided() async throws {
        guard AV1HEVCTranscodingServiceArtifactHarness.fixtureURL() != nil else {
            if AV1HEVCTranscodingServiceArtifactHarness.isStrictRehearsal {
                throw AV1HEVCTranscodingServiceArtifactHarness.ArtifactError.missingStrictFixtureEnvironment
            }
            throw XCTSkip("Missing AV1 fixture")
        }
        let outputCodec = try await AV1HEVCTranscodingServiceArtifactHarness.transcodeAndCopyArtifact()
        XCTAssertTrue(["hvc1", "hev1"].contains(outputCodec))
    }
}

private enum AV1HEVCTranscodingServiceArtifactHarness {
    enum ArtifactError: Error {
        case missingFixture
        case missingOutputArtifact(URL)
        case missingStrictFixtureEnvironment
        case missingStrictArtifactEnvironment
        case missingVideoTrack(URL)
        case missingFormatDescription(URL)
    }

    static var isStrictRehearsal: Bool {
        ProcessInfo.processInfo.environment["TAPTION_AV1_REHEARSAL_STRICT"] == "1"
    }

    @MainActor
    static func transcodeAndCopyArtifact() async throws -> String {
        guard let sourceURL = fixtureURL() else {
            throw ArtifactError.missingFixture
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

        guard FileManager.default.fileExists(atPath: result.outputURL.path) else {
            throw ArtifactError.missingOutputArtifact(result.outputURL)
        }

        let outputCodec = try await firstVideoCodecFourCC(in: result.outputURL)

        guard let artifactURL = artifactOutputURL() else {
            if isStrictRehearsal {
                throw ArtifactError.missingStrictArtifactEnvironment
            }
            return outputCodec
        }
        try FileManager.default.createDirectory(
            at: artifactURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: artifactURL)
        try FileManager.default.copyItem(at: result.outputURL, to: artifactURL)
        return outputCodec
    }

    static func fixtureURL() -> URL? {
        if let fixturePath = ProcessInfo.processInfo.environment["TAPTION_AV1_FIXTURE_PATH"],
           !fixturePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: fixturePath)
        }
        if isStrictRehearsal {
            return nil
        }

        let longFixture = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4")
        if FileManager.default.fileExists(atPath: longFixture.path) {
            return longFixture
        }

        let generated = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/tiny_av1_fixture.mp4")
        return FileManager.default.fileExists(atPath: generated.path) ? generated : nil
    }

    private static func artifactOutputURL() -> URL? {
        if let artifactPath = ProcessInfo.processInfo.environment["TAPTION_AV1_ARTIFACT_OUTPUT_PATH"],
           !artifactPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: artifactPath)
        }
        if isStrictRehearsal {
            return nil
        }

        let longFixture = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/nle-c29-long-av1-30s.mp4")
        if FileManager.default.fileExists(atPath: longFixture.path) {
            return repoRootURL()
                .appendingPathComponent("ios/Reports/Automation/nle-c29-long-av1-30s-to-hevc-output.mp4")
        }

        let generatedFixture = repoRootURL()
            .appendingPathComponent("ios/Reports/Fixtures/Generated/tiny_av1_fixture.mp4")
        guard FileManager.default.fileExists(atPath: generatedFixture.path) else {
            return nil
        }
        return repoRootURL()
            .appendingPathComponent("ios/Reports/Automation/nle-c7e-tiny-av1-to-hevc-output.mp4")
    }

    private static func repoRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func firstVideoCodecFourCC(in url: URL) async throws -> String {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = tracks.first else {
            throw ArtifactError.missingVideoTrack(url)
        }
        let formatDescriptions = try await videoTrack.load(.formatDescriptions)
        guard let formatDescription = formatDescriptions.first else {
            throw ArtifactError.missingFormatDescription(url)
        }
        return fourCharacterCode(CMFormatDescriptionGetMediaSubType(formatDescription))
    }

    private static func fourCharacterCode(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xff),
            UInt8((code >> 16) & 0xff),
            UInt8((code >> 8) & 0xff),
            UInt8(code & 0xff)
        ]
        return String(bytes: bytes, encoding: .macOSRoman) ?? ""
    }
}
