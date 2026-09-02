import AVFoundation
import CoreMedia
import Foundation
import TaptionDav1d
import TaptionWebMCodecs
import XCTest
@testable import Taption

final class PermissiveCodecIntegrationTests: XCTestCase {
    func testPinnedPermissiveDecoderVersions() throws {
        XCTAssertEqual(String(cString: taption_dav1d_version()), "1.5.2")
        XCTAssertTrue(String(cString: taption_libvpx_version()).contains("v1.15.2"))
        XCTAssertTrue(String(cString: taption_opus_version()).contains("1.5.2"))
        XCTAssertEqual(String(cString: taption_libwebm_version()), "libwebm-1.0.0.32")
    }

    @MainActor
    func testLibwebmInspectsBundledVP8AndVP9Fixtures() async throws {
        let vp8 = try fixture(named: "taption_test_sample_vp8", extension: "webm")
        let vp9 = try fixture(named: "taption_test_sample_vp9", extension: "webm")

        let vp8Inspection = try await MediaCompatibilityInspector.inspect(url: vp8)
        let vp9Inspection = try await MediaCompatibilityInspector.inspect(url: vp9)

        XCTAssertEqual(vp8Inspection.codec, .vp8)
        XCTAssertEqual(vp9Inspection.codec, .vp9)
        for inspection in [vp8Inspection, vp9Inspection] {
            XCTAssertEqual(inspection.width, 320)
            XCTAssertEqual(inspection.height, 180)
            XCTAssertEqual(inspection.audioChannels, 2)
            XCTAssertEqual(inspection.audioSampleRate, 48_000)
            XCTAssertEqual(inspection.framesPerSecond, 24, accuracy: 0.01)
            XCTAssertEqual(inspection.durationSeconds, 5.008, accuracy: 0.02)
        }
    }

    @MainActor
    func testLibwebmInspectsBundledAV1AndOpusFixture() async throws {
        let sourceURL = try fixture(named: "taption_test_sample_av1_opus", extension: "webm")

        let inspection = try await MediaCompatibilityInspector.inspect(url: sourceURL)

        XCTAssertEqual(inspection.codec, .av1)
        XCTAssertEqual(inspection.width, 320)
        XCTAssertEqual(inspection.height, 180)
        XCTAssertEqual(inspection.audioChannels, 2)
        XCTAssertEqual(inspection.audioSampleRate, 48_000)
        XCTAssertEqual(inspection.framesPerSecond, 30, accuracy: 0.01)
        XCTAssertEqual(inspection.durationSeconds, 2.008, accuracy: 0.02)
    }

    @MainActor
    func testLibvpxTranscodesBundledVP8AndVP9ToHEVCWithAACAudio() async throws {
        for stem in ["taption_test_sample_vp8", "taption_test_sample_vp9"] {
            let sourceURL = try fixture(named: stem, extension: "webm")
            let outputDirectory = temporaryDirectory(named: stem)
            defer { try? FileManager.default.removeItem(at: outputDirectory) }

            let result = try await WebMHEVCTranscodingService().transcode(
                sourceURL: sourceURL,
                outputDirectory: outputDirectory
            )

            XCTAssertEqual(result.outputInspection.codec, .hevc)
            XCTAssertTrue(result.outputInspection.hasAudio)
            XCTAssertGreaterThan(result.decodedAudioSampleCount, 0)
            XCTAssertEqual(result.outputInspection.width, 320)
            XCTAssertEqual(result.outputInspection.height, 180)
            XCTAssertEqual(result.outputInspection.durationSeconds, 5.008, accuracy: 0.08)
        }
    }

    @MainActor
    func testDav1dTranscodesBundledAV1VideoToHEVC() async throws {
        let sourceURL = try fixture(named: "taption_test_sample_av1", extension: "mp4")
        let outputDirectory = temporaryDirectory(named: "dav1d-av1")
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let asset = AVURLAsset(url: sourceURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let duration = try await asset.load(.duration)
        let nominalFPS = Double(try await videoTrack.load(.nominalFrameRate))
        let fps = FrameClockSync.normalizeFPS(nominalFPS)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let targetSize = CGSize(
            width: max(2, abs(transformedRect.width).rounded()),
            height: max(2, abs(transformedRect.height).rounded())
        )
        let outputURL = outputDirectory.appendingPathComponent("dav1d-video.mp4")
        let configuration = AV1HEVCFrameConfiguration(
            preferredTransform: preferredTransform,
            targetSize: targetSize,
            frameDuration: CMTime(seconds: 1 / fps, preferredTimescale: 60_000),
            fps: fps,
            expectedFrameCount: FrameClockSync.frameCount(duration: duration.seconds, fps: fps),
            duration: duration,
            includesAudio: false,
            videoOnlyOutputURL: outputURL,
            outputURL: outputURL,
            outputFileType: .mp4
        )

        try await AV1Dav1dVideoOnlyHEVCTranscoder.transcode(
            sourceURL: sourceURL,
            configuration: configuration
        ) { _ in }

        let inspection = try await MediaCompatibilityInspector.inspect(url: outputURL)
        XCTAssertEqual(inspection.codec, .hevc)
        XCTAssertGreaterThan(inspection.durationSeconds, 0)
        XCTAssertEqual(inspection.width, Int(targetSize.width))
        XCTAssertEqual(inspection.height, Int(targetSize.height))
    }

    @MainActor
    func testDav1dTranscodesBundledAV1WebMToHEVCWithAACAudio() async throws {
        let sourceURL = try fixture(named: "taption_test_sample_av1_opus", extension: "webm")
        let outputDirectory = temporaryDirectory(named: "dav1d-av1-webm")
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let result = try await WebMHEVCTranscodingService().transcode(
            sourceURL: sourceURL,
            outputDirectory: outputDirectory
        )

        XCTAssertEqual(result.sourceInspection.codec, .av1)
        XCTAssertEqual(result.outputInspection.codec, .hevc)
        XCTAssertTrue(result.outputInspection.hasAudio)
        XCTAssertGreaterThan(result.decodedAudioSampleCount, 0)
        XCTAssertEqual(result.outputInspection.width, 320)
        XCTAssertEqual(result.outputInspection.height, 180)
        XCTAssertEqual(result.outputInspection.durationSeconds, 2.008, accuracy: 0.08)
    }

    @MainActor
    func testCancelledWebMTranscodeDoesNotCreateOutput() async throws {
        let sourceURL = try fixture(named: "taption_test_sample_av1_opus", extension: "webm")
        let outputDirectory = temporaryDirectory(named: "cancelled-av1-webm")
        let service = WebMHEVCTranscodingService()
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        service.cancel()
        do {
            _ = try await service.transcode(
                sourceURL: sourceURL,
                outputDirectory: outputDirectory
            )
            XCTFail("A cancelled WebM transcode must not complete.")
        } catch is CancellationError {
        } catch {
            XCTFail("Expected CancellationError, received \(error).")
        }

        XCTAssertNil(service.activeOutputURL)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputDirectory.path))
    }

    @MainActor
    func testActiveWebMTranscodeCancellationRemovesPartialOutput() async throws {
        let sourceURL = try fixture(named: "taption_test_sample_vp9", extension: "webm")
        let outputDirectory = temporaryDirectory(named: "active-cancelled-webm")
        let service = WebMHEVCTranscodingService()
        defer { try? FileManager.default.removeItem(at: outputDirectory) }

        let transcodeTask = Task {
            try await service.transcode(
                sourceURL: sourceURL,
                outputDirectory: outputDirectory
            )
        }
        let deadline = Date().addingTimeInterval(2)
        while service.activeOutputURL == nil, Date() < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        XCTAssertNotNil(service.activeOutputURL)

        service.cancel()
        do {
            _ = try await transcodeTask.value
            XCTFail("An active cancelled WebM transcode must not complete.")
        } catch is CancellationError {
        } catch {
            XCTFail("Expected CancellationError, received \(error).")
        }

        XCTAssertNil(service.activeOutputURL)
        let files = try FileManager.default.contentsOfDirectory(
            at: outputDirectory,
            includingPropertiesForKeys: nil
        )
        XCTAssertTrue(files.isEmpty)
    }

    private func fixture(named name: String, extension pathExtension: String) throws -> URL {
        let testBundle = Bundle(for: Self.self)
        return try XCTUnwrap(
            testBundle.url(forResource: name, withExtension: pathExtension)
                ?? Bundle.main.url(forResource: name, withExtension: pathExtension),
            "Missing bundled codec fixture: \(name).\(pathExtension)"
        )
    }

    private func temporaryDirectory(named name: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionCodecTests-\(name)-\(UUID().uuidString)", isDirectory: true)
    }
}
