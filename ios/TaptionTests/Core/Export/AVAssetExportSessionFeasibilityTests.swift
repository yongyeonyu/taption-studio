import AVFoundation
import CoreVideo
import XCTest
@testable import Taption

final class AVAssetExportSessionFeasibilityTests: XCTestCase {
    func testEvaluatesGeneratedMovieWithCoreAnimationSubtitleOverlay() async throws {
        let sourceURL = temporaryURL(filename: "tiny-source.mp4")
        try await makeTinyVideo(at: sourceURL)

        let report = await AVAssetExportSessionFeasibility.evaluate(asset: AVURLAsset(url: sourceURL))

        XCTAssertTrue(report.isFeasible)
        XCTAssertNotNil(report.selectedPreset)
        XCTAssertEqual(report.outputFileType, AVFileType.mp4.rawValue)
        XCTAssertEqual(report.videoTrackCount, 1)
        XCTAssertEqual(report.naturalSize.width, 160, accuracy: 0.001)
        XCTAssertEqual(report.naturalSize.height, 90, accuracy: 0.001)
        XCTAssertGreaterThan(report.nominalFrameRate, 0)
        XCTAssertGreaterThan(report.durationSeconds, 0)
        XCTAssertNil(report.failureReason)
        XCTAssertTrue(report.compatibleFileTypes.contains(AVFileType.mp4.rawValue))
    }

    func testBuildsCoreAnimationSubtitleOverlayComposition() async throws {
        let sourceURL = temporaryURL(filename: "tiny-composition-source.mp4")
        try await makeTinyVideo(at: sourceURL)

        let composition = await AVAssetExportSessionFeasibility.makeSubtitleOverlayVideoComposition(
            asset: AVURLAsset(url: sourceURL),
            overlayText: "Subtitle Preview"
        )
        let videoComposition = try XCTUnwrap(composition)

        XCTAssertEqual(videoComposition.renderSize.width, 160, accuracy: 0.001)
        XCTAssertEqual(videoComposition.renderSize.height, 90, accuracy: 0.001)
        XCTAssertNotNil(videoComposition.animationTool)
        XCTAssertFalse(videoComposition.instructions.isEmpty)
    }

    func testExportsTinyMovieUsingAVAssetExportSessionCompatibilityPath() async throws {
        let sourceURL = temporaryURL(filename: "tiny-export-source.mp4")
        let outputURL = temporaryURL(filename: "tiny-export-output.mp4")
        try await makeTinyVideo(at: sourceURL)

        let report = await AVAssetExportSessionFeasibility.exportCompatibilityProof(
            asset: AVURLAsset(url: sourceURL),
            outputURL: outputURL
        )

        XCTAssertTrue(report.isFeasible)
        XCTAssertNil(report.failureReason)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        let fileSize = try FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        XCTAssertGreaterThan(fileSize?.intValue ?? 0, 0)

        let exportedAsset = AVURLAsset(url: outputURL)
        let duration = try await exportedAsset.load(.duration)
        XCTAssertGreaterThan(duration.seconds, 0)
    }

    func testMissingVideoTrackReportsNotFeasible() async throws {
        let report = await AVAssetExportSessionFeasibility.evaluate(asset: AVMutableComposition())

        XCTAssertFalse(report.isFeasible)
        XCTAssertNil(report.selectedPreset)
        XCTAssertEqual(report.failureReason, .missingVideoTrack)
        XCTAssertEqual(report.videoTrackCount, 0)
    }

    private func temporaryURL(filename: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("AVAssetExportSessionFeasibilityTests", isDirectory: true)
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
            let queue = DispatchQueue(label: "AVAssetExportSessionFeasibilityTests.writer")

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
                            appendFailure: TestVideoError.appendFailed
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
                        continuation.resume(throwing: videoWriter.error ?? TestVideoError.finishFailed)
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
            throw TestVideoError.pixelBufferFailed
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw TestVideoError.pixelBufferFailed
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
}

final class TinyVideoFixtureWriter: @unchecked Sendable {
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private var frame = 0
    private var didFinish = false

    init(outputURL: URL, width: Int, height: Int) throws {
        writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
        )
        input.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
    }

    var canAddInput: Bool {
        writer.canAdd(input)
    }

    var isReadyForMoreMediaData: Bool {
        input.isReadyForMoreMediaData
    }

    var hasFinished: Bool {
        didFinish
    }

    var currentFrame: Int {
        frame
    }

    var status: AVAssetWriter.Status {
        writer.status
    }

    var error: Error? {
        writer.error
    }

    func addInput() {
        writer.add(input)
    }

    func startWriting() -> Bool {
        writer.startWriting()
    }

    func startSession() {
        writer.startSession(atSourceTime: .zero)
    }

    func requestMediaDataWhenReady(on queue: DispatchQueue, using block: @escaping @Sendable () -> Void) {
        input.requestMediaDataWhenReady(on: queue, using: block)
    }

    func canAppendMoreFrames(until frameLimit: Int) -> Bool {
        input.isReadyForMoreMediaData && frame < frameLimit
    }

    func hasWrittenAllFrames(_ frameLimit: Int) -> Bool {
        frame >= frameLimit
    }

    func append(_ pixelBuffer: CVPixelBuffer, frame: Int, frameRate: Int32, appendFailure: Error) throws {
        let time = CMTime(value: CMTimeValue(frame), timescale: frameRate)
        guard adaptor.append(pixelBuffer, withPresentationTime: time) else {
            throw writer.error ?? appendFailure
        }
    }

    func advanceFrame() {
        frame += 1
    }

    func markDidFinish() {
        didFinish = true
    }

    func markAsFinished() {
        input.markAsFinished()
    }

    func cancelWriting() {
        writer.cancelWriting()
    }

    func finishWriting(completionHandler: @escaping @Sendable () -> Void) {
        writer.finishWriting(completionHandler: completionHandler)
    }
}

private enum TestVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}
