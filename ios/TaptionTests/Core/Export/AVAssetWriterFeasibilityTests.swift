import AVFoundation
import CoreVideo
import XCTest
@testable import Taption

final class AVAssetWriterFeasibilityTests: XCTestCase {
    func testRendersSubtitleOverlayIntoPixelBuffer() throws {
        let pixelBuffer = try Self.makePixelBuffer(width: 160, height: 90, frame: 0)
        let before = pixelSnapshot(pixelBuffer)

        let rendered = AVAssetWriterFeasibility.renderSubtitleOverlay(
            into: pixelBuffer,
            renderSize: CGSize(width: 160, height: 90),
            text: "Subtitle Preview"
        )
        let after = pixelSnapshot(pixelBuffer)

        XCTAssertTrue(rendered)
        XCTAssertNotEqual(before, after)
        XCTAssertTrue(after.contains { pixel in
            pixel.red < 40 && pixel.green < 60 && pixel.blue < 80
        })
    }

    func testExportsTinyMovieWithFrameBasedSubtitleOverlayUsingAVAssetWriter() async throws {
        let sourceURL = temporaryURL(filename: "tiny-writer-source.mp4")
        let outputURL = temporaryURL(filename: "tiny-writer-output.mp4")
        try await makeTinyVideo(at: sourceURL)

        let report = await AVAssetWriterFeasibility.exportProof(
            asset: AVURLAsset(url: sourceURL),
            outputURL: outputURL,
            cues: [
                AVAssetWriterSubtitleCue(startFrame: 0, endFrame: 5, text: "Subtitle Preview")
            ],
            frameLimit: 12
        )

        XCTAssertTrue(report.isFeasible)
        XCTAssertNil(report.failureReason)
        XCTAssertEqual(report.outputFileType, AVFileType.mp4.rawValue)
        XCTAssertEqual(report.videoTrackCount, 1)
        XCTAssertEqual(report.naturalSize.width, 160, accuracy: 0.001)
        XCTAssertEqual(report.naturalSize.height, 90, accuracy: 0.001)
        XCTAssertEqual(report.renderedFrameCount, 6)
        XCTAssertEqual(report.writtenFrameCount, 12)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        let fileSize = try FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        XCTAssertGreaterThan(fileSize?.intValue ?? 0, 0)

        let exportedAsset = AVURLAsset(url: outputURL)
        let duration = try await exportedAsset.load(.duration)
        XCTAssertGreaterThan(duration.seconds, 0)
    }

    func testMissingVideoTrackReportsNotFeasible() async {
        let report = await AVAssetWriterFeasibility.exportProof(
            asset: AVMutableComposition(),
            outputURL: temporaryURL(filename: "missing-video.mp4"),
            cues: []
        )

        XCTAssertFalse(report.isFeasible)
        XCTAssertEqual(report.failureReason, .missingVideoTrack)
        XCTAssertEqual(report.videoTrackCount, 0)
    }

    private func temporaryURL(filename: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("AVAssetWriterFeasibilityTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(filename)
    }

    private func makeTinyVideo(
        at url: URL,
        width: Int = 160,
        height: Int = 90,
        frameRate: Int32 = 30,
        frameCount: Int = 12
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
            let queue = DispatchQueue(label: "AVAssetWriterFeasibilityTests.writer")

            videoWriter.requestMediaDataWhenReady(on: queue) {
                guard !videoWriter.hasFinished else {
                    return
                }

                while videoWriter.canAppendMoreFrames(until: frameCount) {
                    do {
                        let currentFrame = videoWriter.currentFrame
                        let pixelBuffer = try Self.makePixelBuffer(width: width, height: height, frame: currentFrame)
                        try videoWriter.append(
                            pixelBuffer,
                            frame: currentFrame,
                            frameRate: frameRate,
                            appendFailure: WriterTestVideoError.appendFailed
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

                guard videoWriter.hasWrittenAllFrames(frameCount) else {
                    return
                }

                videoWriter.markDidFinish()
                videoWriter.markAsFinished()
                videoWriter.finishWriting {
                    if videoWriter.status == .completed {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: videoWriter.error ?? WriterTestVideoError.finishFailed)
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
            throw WriterTestVideoError.pixelBufferFailed
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw WriterTestVideoError.pixelBufferFailed
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * 4
                pixels[offset + 0] = UInt8((x + frame * 8) % 255)
                pixels[offset + 1] = UInt8((y * 2 + frame * 4) % 255)
                pixels[offset + 2] = UInt8((80 + frame * 12) % 255)
                pixels[offset + 3] = 255
            }
        }

        return pixelBuffer
    }

    private func pixelSnapshot(_ pixelBuffer: CVPixelBuffer) -> [Pixel] {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return []
        }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let pixels = baseAddress.assumingMemoryBound(to: UInt8.self)
        let step = max(1, min(width, height) / 10)
        var snapshot: [Pixel] = []

        for y in stride(from: 0, to: height, by: step) {
            for x in stride(from: 0, to: width, by: step) {
                let offset = y * bytesPerRow + x * 4
                snapshot.append(
                    Pixel(
                        blue: pixels[offset + 0],
                        green: pixels[offset + 1],
                        red: pixels[offset + 2],
                        alpha: pixels[offset + 3]
                    )
                )
            }
        }
        return snapshot
    }
}

private struct Pixel: Equatable {
    var blue: UInt8
    var green: UInt8
    var red: UInt8
    var alpha: UInt8
}

private enum WriterTestVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}
