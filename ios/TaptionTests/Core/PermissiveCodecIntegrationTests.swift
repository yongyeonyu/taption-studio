import AVFoundation
import CoreMedia
import Foundation
import TaptionDav1d
import TaptionWebMCodecs
import XCTest
@testable import Taption

private final class AV1PacketCollector: @unchecked Sendable {
    var bytes = Data()
    var timestampNanoseconds: Int64 = 0
    var keyFrame = false
}

private func collectFirstAV1Packet(
    _ context: UnsafeMutableRawPointer?,
    _ packet: UnsafePointer<TaptionWebMAV1PacketView>?
) -> Int32 {
    guard let context, let packet, packet.pointee.bytes != nil else {
        return -1
    }
    let collector = Unmanaged<AV1PacketCollector>
        .fromOpaque(context)
        .takeUnretainedValue()
    if collector.bytes.isEmpty {
        collector.bytes = Data(
            bytes: packet.pointee.bytes!,
            count: packet.pointee.byteCount
        )
        collector.timestampNanoseconds = packet.pointee.timestampNanoseconds
        collector.keyFrame = packet.pointee.keyFrame != 0
    }
    return 0
}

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

    func testAV1WebMMuxerPublishesAParseableAV1Output() throws {
        let sourceURL = try fixture(named: "taption_test_sample_av1_opus", extension: "webm")
        var sourceInfo = TaptionWebMMediaInfo()
        let openedSourceDecoder = sourceURL.path.withCString {
            taption_webm_decoder_open($0, &sourceInfo)
        }
        let sourceDecoder = try XCTUnwrap(openedSourceDecoder)
        defer { taption_webm_decoder_close(sourceDecoder) }

        let collector = AV1PacketCollector()
        let callbackContext = Unmanaged.passUnretained(collector).toOpaque()
        XCTAssertEqual(
            taption_webm_decoder_decode_av1(
                sourceDecoder,
                collectFirstAV1Packet,
                nil,
                callbackContext
            ),
            0,
            String(cString: taption_webm_decoder_last_error(sourceDecoder))
        )
        XCTAssertFalse(collector.bytes.isEmpty)

        let outputDirectory = temporaryDirectory(named: "av1-webm-muxer")
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let outputURL = outputDirectory.appendingPathComponent("output.webm")
        let av1CodecPrivate: [UInt8] = [0x81]
        let openedMuxer = outputURL.path.withCString { path in
            av1CodecPrivate.withUnsafeBufferPointer { codecPrivate in
                var configuration = TaptionWebMMuxerConfiguration(
                    width: sourceInfo.width,
                    height: sourceInfo.height,
                    defaultVideoDurationNanoseconds: 33_333_333,
                    videoBitDepth: 8,
                    videoColorPrimaries: 1,
                    videoTransferCharacteristics: 1,
                    videoMatrixCoefficients: 1,
                    videoColorRange: 1,
                    av1CodecPrivate: codecPrivate.baseAddress,
                    av1CodecPrivateByteCount: codecPrivate.count,
                    audioChannels: 0,
                    audioSampleRate: 0,
                    opusCodecPrivate: nil,
                    opusCodecPrivateByteCount: 0
                )
                return taption_webm_muxer_open(path, &configuration)
            }
        }
        let muxer = try XCTUnwrap(
            openedMuxer,
            String(cString: taption_webm_muxer_last_open_error())
        )
        defer { taption_webm_muxer_close(muxer) }

        let appendResult = collector.bytes.withUnsafeBytes { packetBytes in
            taption_webm_muxer_add_av1_frame(
                muxer,
                packetBytes.bindMemory(to: UInt8.self).baseAddress,
                packetBytes.count,
                collector.timestampNanoseconds,
                collector.keyFrame ? 1 : 0
            )
        }
        XCTAssertEqual(
            appendResult,
            0,
            String(cString: taption_webm_muxer_last_error(muxer))
        )
        XCTAssertEqual(
            taption_webm_muxer_finalize(muxer),
            0,
            String(cString: taption_webm_muxer_last_error(muxer))
        )

        var outputInfo = TaptionWebMMediaInfo()
        let openedOutputDecoder = outputURL.path.withCString {
            taption_webm_decoder_open($0, &outputInfo)
        }
        let outputDecoder = try XCTUnwrap(
            openedOutputDecoder,
            String(cString: taption_webm_last_open_error())
        )
        defer { taption_webm_decoder_close(outputDecoder) }
        XCTAssertEqual(outputInfo.videoCodec, 1)
        XCTAssertEqual(outputInfo.width, sourceInfo.width)
        XCTAssertEqual(outputInfo.height, sourceInfo.height)
        XCTAssertEqual(outputInfo.audioCodec, 0)
    }

    func testAV1WebMMuxerAllowsChronologicalAudioVideoInterleaving() throws {
        let outputDirectory = temporaryDirectory(named: "av1-webm-muxer-interleaving")
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: outputDirectory) }
        let outputURL = outputDirectory.appendingPathComponent("output.webm")
        let av1CodecPrivate: [UInt8] = [0x81]
        let opusCodecPrivate: [UInt8] = [
            0x4F, 0x70, 0x75, 0x73, 0x48, 0x65, 0x61, 0x64,
            0x01, 0x01, 0x00, 0x00, 0x80, 0xBB, 0x00, 0x00,
            0x00, 0x00, 0x00
        ]
        let openedMuxer = outputURL.path.withCString { path in
            av1CodecPrivate.withUnsafeBufferPointer { av1Private in
                opusCodecPrivate.withUnsafeBufferPointer { opusPrivate in
                    var configuration = TaptionWebMMuxerConfiguration(
                        width: 320,
                        height: 180,
                        defaultVideoDurationNanoseconds: 33_333_333,
                        videoBitDepth: 8,
                        videoColorPrimaries: 1,
                        videoTransferCharacteristics: 1,
                        videoMatrixCoefficients: 1,
                        videoColorRange: 1,
                        av1CodecPrivate: av1Private.baseAddress,
                        av1CodecPrivateByteCount: av1Private.count,
                        audioChannels: 1,
                        audioSampleRate: 48_000,
                        opusCodecPrivate: opusPrivate.baseAddress,
                        opusCodecPrivateByteCount: opusPrivate.count
                    )
                    return taption_webm_muxer_open(path, &configuration)
                }
            }
        }
        let muxer = try XCTUnwrap(
            openedMuxer,
            String(cString: taption_webm_muxer_last_open_error())
        )
        defer { taption_webm_muxer_close(muxer) }

        let videoPacket = Data([0x12])
        let audioPacket = Data([0x00])
        XCTAssertEqual(
            videoPacket.withUnsafeBytes { packetBytes in
                taption_webm_muxer_add_av1_frame(
                    muxer,
                    packetBytes.bindMemory(to: UInt8.self).baseAddress,
                    packetBytes.count,
                    0,
                    1
                )
            },
            0,
            String(cString: taption_webm_muxer_last_error(muxer))
        )
        XCTAssertEqual(
            audioPacket.withUnsafeBytes { packetBytes in
                taption_webm_muxer_add_opus_frame(
                    muxer,
                    packetBytes.bindMemory(to: UInt8.self).baseAddress,
                    packetBytes.count,
                    20_000_000,
                    0
                )
            },
            0,
            String(cString: taption_webm_muxer_last_error(muxer))
        )
        XCTAssertEqual(
            taption_webm_muxer_finalize(muxer),
            0,
            String(cString: taption_webm_muxer_last_error(muxer))
        )

        var outputInfo = TaptionWebMMediaInfo()
        let openedOutputDecoder = outputURL.path.withCString {
            taption_webm_decoder_open($0, &outputInfo)
        }
        let outputDecoder = try XCTUnwrap(
            openedOutputDecoder,
            String(cString: taption_webm_last_open_error())
        )
        defer { taption_webm_decoder_close(outputDecoder) }
        XCTAssertEqual(outputInfo.videoCodec, 1)
        XCTAssertEqual(outputInfo.audioCodec, 1)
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
