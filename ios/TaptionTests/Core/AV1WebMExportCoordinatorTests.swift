#if canImport(TaptionAOMCodecs) && canImport(TaptionWebMCodecs)

import Foundation
import XCTest
@testable import Taption

final class AV1WebMExportCoordinatorTests: XCTestCase {
    func testBoundedFrameStreamPreservesAllFramesAndTimestamps() async throws {
        let stream = AV1WebMVideoFrameStream(capacity: 2)
        let frameCount = 12
        let producer = Task {
            do {
                for index in 0..<frameCount {
                    try await stream.send(
                        AV1WebMVideoFrame(
                            yPlane: Data(repeating: UInt8(index), count: 16),
                            uPlane: Data(repeating: 128, count: 4),
                            vPlane: Data(repeating: 128, count: 4),
                            yStrideBytes: 4,
                            uStrideBytes: 2,
                            vStrideBytes: 2,
                            timestampNanoseconds: Int64(index) * 33_333_333,
                            durationNanoseconds: 33_333_333,
                            forceKeyFrame: index == 0
                        )
                    )
                }
                await stream.finish()
            } catch {
                await stream.finish(throwing: error)
            }
        }

        var timestamps: [Int64] = []
        for try await frame in stream {
            timestamps.append(frame.timestampNanoseconds)
            try await Task.sleep(nanoseconds: 500_000)
        }
        _ = await producer.value
        XCTAssertEqual(timestamps.count, frameCount)
        XCTAssertEqual(timestamps, (0..<frameCount).map { Int64($0) * 33_333_333 })
    }

    func testEncoderPacketsMuxAndIndependentReadback() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("av1-webm-coordinator-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let width = 64
        let height = 64
        let y = Data(repeating: 96, count: width * height)
        let u = Data(repeating: 128, count: width * height / 4)
        let v = Data(repeating: 128, count: width * height / 4)
        let frames = AsyncThrowingStream<AV1WebMVideoFrame, Error> { continuation in
            continuation.yield(
                AV1WebMVideoFrame(
                    yPlane: y,
                    uPlane: u,
                    vPlane: v,
                    yStrideBytes: Int32(width),
                    uStrideBytes: Int32(width / 2),
                    vStrideBytes: Int32(width / 2),
                    timestampNanoseconds: 0,
                    durationNanoseconds: 33_333_333,
                    forceKeyFrame: true
                )
            )
            continuation.yield(
                AV1WebMVideoFrame(
                    yPlane: y,
                    uPlane: u,
                    vPlane: v,
                    yStrideBytes: Int32(width),
                    uStrideBytes: Int32(width / 2),
                    vStrideBytes: Int32(width / 2),
                    timestampNanoseconds: 33_333_333,
                    durationNanoseconds: 33_333_333
                )
            )
            continuation.finish()
        }
        let request = AV1WebMExportRequest(
            outputURL: directory.appendingPathComponent("output.webm"),
            width: Int32(width),
            height: Int32(height),
            defaultVideoDurationNanoseconds: 33_333_333,
            av1Request: MediaCodecAV1OutputRequest(
                preset: .fast,
                profile: .main8Bit420SDR,
                rateControl: .constantRateFactor(32),
                requestsAlpha: false
            )
        )

        let result = try await AV1WebMExportCoordinator().export(
            request: request,
            videoFrames: frames
        )

        XCTAssertGreaterThanOrEqual(result.encodedPacketCount, 2)
        XCTAssertGreaterThanOrEqual(result.readbackPacketCount, 2)
        XCTAssertFalse(result.hasOpusTrack)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.outputURL.path))
    }

    func testEncoderContinuesPastNanosecond32BitBoundary() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("av1-webm-timebase-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let width = 64
        let height = 64
        let frameCount = 150
        let frameDurationNanoseconds: Int64 = 33_333_333
        let y = Data(repeating: 96, count: width * height)
        let u = Data(repeating: 128, count: width * height / 4)
        let v = Data(repeating: 128, count: width * height / 4)
        let frames = AsyncThrowingStream<AV1WebMVideoFrame, Error> { continuation in
            for index in 0..<frameCount {
                continuation.yield(
                    AV1WebMVideoFrame(
                        yPlane: y,
                        uPlane: u,
                        vPlane: v,
                        yStrideBytes: Int32(width),
                        uStrideBytes: Int32(width / 2),
                        vStrideBytes: Int32(width / 2),
                        timestampNanoseconds: Int64(index) * frameDurationNanoseconds,
                        durationNanoseconds: frameDurationNanoseconds,
                        forceKeyFrame: index == 0
                    )
                )
            }
            continuation.finish()
        }
        let request = AV1WebMExportRequest(
            outputURL: directory.appendingPathComponent("output.webm"),
            width: Int32(width),
            height: Int32(height),
            defaultVideoDurationNanoseconds: frameDurationNanoseconds,
            av1Request: MediaCodecAV1OutputRequest(
                preset: .fast,
                profile: .main8Bit420SDR,
                rateControl: .constantRateFactor(32),
                requestsAlpha: false
            )
        )

        let result = try await AV1WebMExportCoordinator().export(
            request: request,
            videoFrames: frames
        )

        XCTAssertEqual(result.encodedPacketCount, frameCount)
        XCTAssertEqual(result.readbackPacketCount, frameCount)
    }

    func testHighBitProfilesEncodeAndReadBackDeclaredMetadata() async throws {
        let profiles: [MediaCodecAV1OutputProfile] = [
            .main10Bit420SDR,
            .main10Bit420HLG,
            .main10Bit420PQ,
            .professional12Bit420
        ]
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("av1-webm-high-bit-(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let width = 64
        let height = 64
        for profile in profiles {
            let bytesPerSample = profile.bitDepth > 8 ? 2 : 1
            let neutralSample = UInt16(1 << (profile.bitDepth - 1))
            let y = makeLittleEndianPlane(
                sampleCount: width * height,
                bytesPerSample: bytesPerSample,
                value: neutralSample
            )
            let u = makeLittleEndianPlane(
                sampleCount: width * height / 4,
                bytesPerSample: bytesPerSample,
                value: neutralSample
            )
            let v = makeLittleEndianPlane(
                sampleCount: width * height / 4,
                bytesPerSample: bytesPerSample,
                value: neutralSample
            )
            let frames = AsyncThrowingStream<AV1WebMVideoFrame, Error> { continuation in
                continuation.yield(
                    AV1WebMVideoFrame(
                        yPlane: y,
                        uPlane: u,
                        vPlane: v,
                        yStrideBytes: Int32(width * bytesPerSample),
                        uStrideBytes: Int32(width / 2 * bytesPerSample),
                        vStrideBytes: Int32(width / 2 * bytesPerSample),
                        timestampNanoseconds: 0,
                        durationNanoseconds: 33_333_333,
                        forceKeyFrame: true,
                        bitDepth: profile.bitDepth
                    )
                )
                continuation.finish()
            }
            let request = AV1WebMExportRequest(
                outputURL: directory.appendingPathComponent("\(profile.rawValue).webm"),
                width: Int32(width),
                height: Int32(height),
                defaultVideoDurationNanoseconds: 33_333_333,
                av1Request: MediaCodecAV1OutputRequest(
                    preset: .fast,
                    profile: profile,
                    rateControl: .constantRateFactor(32),
                    requestsAlpha: false
                )
            )

            let result = try await AV1WebMExportCoordinator().export(
                request: request,
                videoFrames: frames
            )

            XCTAssertGreaterThan(result.encodedPacketCount, 0)
            XCTAssertGreaterThan(result.readbackPacketCount, 0)
            XCTAssertEqual(result.readback.bitDepth, profile.bitDepth)
            XCTAssertEqual(result.readback.colorPrimaries, Int(profile.colorMetadata.primaries))
            XCTAssertEqual(
                result.readback.transferCharacteristics,
                Int(profile.colorMetadata.transferCharacteristics)
            )
            XCTAssertEqual(result.readback.matrixCoefficients, Int(profile.colorMetadata.matrixCoefficients))
            XCTAssertEqual(result.readback.colorRange, 1)
        }
    }

    func testSourcePCMProducesOpusPacketsAndMuxReadback() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("av1-webm-opus-(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let channels = 1
        let framesPerChunk = 480
        let pcmChunk = Data(
            repeating: 0,
            count: framesPerChunk * channels * MemoryLayout<Int16>.size
        )
        let audioChunks = AsyncThrowingStream<AV1WebMAudioPCMChunk, Error> { continuation in
            continuation.yield(
                AV1WebMAudioPCMChunk(
                    pcmS16LE: pcmChunk,
                    frameCount: framesPerChunk,
                    timestampNanoseconds: 0
                )
            )
            continuation.yield(
                AV1WebMAudioPCMChunk(
                    pcmS16LE: pcmChunk,
                    frameCount: framesPerChunk,
                    timestampNanoseconds: 10_000_000
                )
            )
            continuation.finish()
        }
        let audioTrack = try await AV1WebMExportCoordinator.encodeOpus(
            audioChunks: audioChunks,
            channels: Int32(channels)
        )
        XCTAssertEqual(audioTrack.codecPrivate.count, 19)
        XCTAssertEqual(String(decoding: audioTrack.codecPrivate.prefix(8), as: UTF8.self), "OpusHead")
        XCTAssertGreaterThanOrEqual(audioTrack.packets.count, 1)

        let width = 64
        let height = 64
        let y = Data(repeating: 96, count: width * height)
        let u = Data(repeating: 128, count: width * height / 4)
        let v = Data(repeating: 128, count: width * height / 4)
        let frames = AsyncThrowingStream<AV1WebMVideoFrame, Error> { continuation in
            continuation.yield(
                AV1WebMVideoFrame(
                    yPlane: y,
                    uPlane: u,
                    vPlane: v,
                    yStrideBytes: Int32(width),
                    uStrideBytes: Int32(width / 2),
                    vStrideBytes: Int32(width / 2),
                    timestampNanoseconds: 0,
                    durationNanoseconds: 33_333_333,
                    forceKeyFrame: true
                )
            )
            continuation.finish()
        }
        let request = AV1WebMExportRequest(
            outputURL: directory.appendingPathComponent("with-audio.webm"),
            width: Int32(width),
            height: Int32(height),
            defaultVideoDurationNanoseconds: 33_333_333,
            av1Request: MediaCodecAV1OutputRequest(
                preset: .fast,
                profile: .main8Bit420SDR,
                rateControl: .constantRateFactor(32),
                requestsAlpha: false
            ),
            opusCodecPrivate: audioTrack.codecPrivate,
            audioChannels: audioTrack.channels,
            audioSampleRate: audioTrack.sampleRate
        )
        let result = try await AV1WebMExportCoordinator().export(
            request: request,
            videoFrames: frames,
            audioPackets: audioTrack.packets
        )
        XCTAssertTrue(result.hasOpusTrack)
        XCTAssertGreaterThanOrEqual(result.readbackPacketCount, 1)
    }

    private func makeLittleEndianPlane(
        sampleCount: Int,
        bytesPerSample: Int,
        value: UInt16
    ) -> Data {
        if bytesPerSample == 1 {
            return Data(repeating: UInt8(truncatingIfNeeded: value), count: sampleCount)
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(sampleCount * 2)
        for _ in 0..<sampleCount {
            bytes.append(UInt8(truncatingIfNeeded: value))
            bytes.append(UInt8(truncatingIfNeeded: value >> 8))
        }
        return Data(bytes)
    }
}

#endif
