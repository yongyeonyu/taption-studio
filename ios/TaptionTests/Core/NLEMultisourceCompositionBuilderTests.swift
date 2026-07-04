import AVFoundation
import CoreVideo
import XCTest
@testable import Taption

final class NLEMultisourceCompositionBuilderTests: XCTestCase {
    func testBuildsCompositionFromClipSourceRanges() async throws {
        let firstURL = temporaryURL(filename: "first.mp4")
        let secondURL = temporaryURL(filename: "second.mp4")
        try await makeTinyVideo(at: firstURL, frameCount: 60)
        try await makeTinyVideo(at: secondURL, frameCount: 45)

        let firstClip = mappedClip(
            id: "clip_first",
            sourceURL: firstURL,
            displayName: "first.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 20,
            sourceStartFrame: 10,
            sourceFrameCount: 20,
            sourceMediaFrameCount: 60
        )
        let secondClip = mappedClip(
            id: "clip_second",
            sourceURL: secondURL,
            displayName: "second.mp4",
            order: 1,
            timelineStartFrame: 20,
            timelineEndFrame: 30,
            sourceStartFrame: 5,
            sourceFrameCount: 10,
            sourceMediaFrameCount: 45
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [firstClip, secondClip],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        XCTAssertEqual(videoTracks.count, 1)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(duration.seconds, 1.0, accuracy: 0.05)
        XCTAssertEqual(videoTrack.segments.count, 2)

        let firstSegment = videoTrack.segments[0]
        XCTAssertEqual(firstSegment.timeMapping.target.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(firstSegment.timeMapping.target.duration.seconds, 20.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(firstSegment.timeMapping.source.start.seconds, 10.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(firstSegment.timeMapping.source.duration.seconds, 20.0 / 30.0, accuracy: 0.02)

        let secondSegment = videoTrack.segments[1]
        XCTAssertEqual(secondSegment.timeMapping.target.start.seconds, 20.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.target.duration.seconds, 10.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.source.start.seconds, 5.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.source.duration.seconds, 10.0 / 30.0, accuracy: 0.02)
    }

    func testBuildsCompositionWithTimelineGap() async throws {
        let sourceURL = temporaryURL(filename: "gap-source.mp4")
        try await makeTinyVideo(at: sourceURL, frameCount: 60)
        let clip = mappedClip(
            id: "clip_gap",
            sourceURL: sourceURL,
            displayName: "gap-source.mp4",
            timelineStartFrame: 30,
            timelineEndFrame: 45,
            sourceStartFrame: 0,
            sourceFrameCount: 15,
            sourceMediaFrameCount: 60
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [clip],
            assetForClip: { _ in AVURLAsset(url: sourceURL) },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(duration.seconds, 1.5, accuracy: 0.05)
        XCTAssertEqual(videoTrack.segments.count, 2)
        XCTAssertTrue(videoTrack.segments[0].isEmpty)
        XCTAssertEqual(videoTrack.segments[1].timeMapping.target.start.seconds, 1.0, accuracy: 0.02)
    }

    func testBuildsOverlappingParallelTimelineTracksSeparately() async throws {
        let baseURL = temporaryURL(filename: "base.mp4")
        let overlayURL = temporaryURL(filename: "overlay.mp4")
        try await makeTinyVideo(at: baseURL, frameCount: 30)
        try await makeTinyVideo(at: overlayURL, frameCount: 30)

        let baseClip = mappedClip(
            id: "clip_base",
            sourceURL: baseURL,
            displayName: "base.mp4",
            timelineTrackID: "video_track_0",
            timelineTrackOrder: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let overlayClip = mappedClip(
            id: "clip_overlay",
            sourceURL: overlayURL,
            displayName: "overlay.mp4",
            order: 1,
            timelineTrackID: "video_track_1",
            timelineTrackOrder: 1,
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [overlayClip, baseClip],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(videoTracks.count, 2)
        XCTAssertEqual(duration.seconds, 1.0, accuracy: 0.05)

        for videoTrack in videoTracks {
            XCTAssertEqual(videoTrack.segments.count, 1)
            let segment = try XCTUnwrap(videoTrack.segments.first)
            XCTAssertEqual(segment.timeMapping.target.start.seconds, 0, accuracy: 0.001)
            XCTAssertEqual(segment.timeMapping.target.duration.seconds, 1.0, accuracy: 0.05)
            XCTAssertEqual(segment.timeMapping.source.start.seconds, 0, accuracy: 0.001)
            XCTAssertEqual(segment.timeMapping.source.duration.seconds, 1.0, accuracy: 0.05)
        }
    }

    private func temporaryURL(filename: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("NLEMultisourceCompositionBuilderTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(filename)
    }

    private func makeTinyVideo(
        at url: URL,
        width: Int = 160,
        height: Int = 90,
        frameRate: Int32 = 30,
        frameCount: Int
    ) async throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: url)

        let videoWriter = try TinyVideoFixtureWriter(
            outputURL: url,
            width: width,
            height: height
        )

        XCTAssertTrue(videoWriter.canAddInput)
        videoWriter.addInput()
        XCTAssertTrue(videoWriter.startWriting())
        videoWriter.startSession()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "NLEMultisourceCompositionBuilderTests.writer")
            videoWriter.requestMediaDataWhenReady(on: queue) {
                guard !videoWriter.hasFinished else { return }

                while videoWriter.canAppendMoreFrames(until: frameCount) {
                    do {
                        let currentFrame = videoWriter.currentFrame
                        let pixelBuffer = try Self.makePixelBuffer(width: width, height: height, frame: currentFrame)
                        try videoWriter.append(
                            pixelBuffer,
                            frame: currentFrame,
                            frameRate: frameRate,
                            appendFailure: BuilderTestVideoError.appendFailed
                        )
                        videoWriter.advanceFrame()
                    } catch {
                        videoWriter.markDidFinish()
                        videoWriter.markAsFinished()
                        videoWriter.cancelWriting()
                        continuation.resume(throwing: error)
                        return
                    }
                }

                guard videoWriter.hasWrittenAllFrames(frameCount) else { return }
                videoWriter.markDidFinish()
                videoWriter.markAsFinished()
                videoWriter.finishWriting {
                    if videoWriter.status == .completed {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: videoWriter.error ?? BuilderTestVideoError.finishFailed)
                    }
                }
            }
        }
    }

    private static func makePixelBuffer(width: Int, height: Int, frame: Int) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ] as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw BuilderTestVideoError.pixelBufferFailed
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw BuilderTestVideoError.pixelBufferFailed
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let byteCount = bytesPerRow * height
        memset(baseAddress, Int32((frame * 17) % 255), byteCount)
        return pixelBuffer
    }

    private func mappedClip(
        id: String,
        sourceURL: URL,
        displayName: String,
        order: Int = 0,
        timelineTrackID: String = "video_track_0",
        timelineTrackOrder: Int = 0,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceStartFrame: Int,
        sourceFrameCount: Int,
        sourceMediaFrameCount: Int
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            timelineTrackID: timelineTrackID,
            timelineTrackOrder: timelineTrackOrder,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: 30),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: 30),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: 30),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceStartFrame + sourceFrameCount,
            sourceMediaFrameCount: sourceMediaFrameCount,
            fps: 30,
            sourceSize: CGSize(width: 160, height: 90)
        )
    }
}

private enum BuilderTestVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}
