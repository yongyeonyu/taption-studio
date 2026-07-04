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

    func testExportCompatibilityProofPreservesSourceAudioTrack() async throws {
        let videoURL = temporaryURL(filename: "tiny-audio-video-source.mp4")
        let audioURL = temporaryURL(filename: "tiny-audio-source.m4a")
        let outputURL = temporaryURL(filename: "tiny-audio-export-output.mp4")
        try await makeTinyVideo(at: videoURL)
        try makeTinyAudio(at: audioURL)
        let sourceComposition = try await makeAudioVideoComposition(
            videoURL: videoURL,
            audioURL: audioURL
        )

        let report = await AVAssetExportSessionFeasibility.exportCompatibilityProof(
            asset: sourceComposition,
            outputURL: outputURL
        )

        XCTAssertTrue(report.isFeasible)
        XCTAssertNil(report.failureReason)
        XCTAssertEqual(report.videoTrackCount, 1)
        XCTAssertEqual(report.audioTrackCount, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        let fileSize = try FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        XCTAssertGreaterThan(fileSize?.intValue ?? 0, 0)

        let exportedAsset = AVURLAsset(url: outputURL)
        let exportedAudioTracks = try await exportedAsset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(exportedAudioTracks.count, 1)
        let exportedAudioTrack = try XCTUnwrap(exportedAudioTracks.first)
        let exportedAudioTimeRange = try await exportedAudioTrack.load(.timeRange)
        XCTAssertEqual(exportedAudioTimeRange.start.seconds, 0, accuracy: 0.001)
        XCTAssertGreaterThan(exportedAudioTimeRange.duration.seconds, 0)
        XCTAssertEqual(exportedAudioTimeRange.duration.seconds, report.durationSeconds, accuracy: 0.25)
    }

    func testExportCompatibilityProofHandlesSequentialNLECompositionWithBurnedOverlayPreflight() async throws {
        let firstURL = temporaryURL(filename: "nle-burned-first.mp4")
        let secondURL = temporaryURL(filename: "nle-burned-second.mp4")
        let outputURL = temporaryURL(filename: "nle-burned-preflight-output.mp4")
        try await makeTinyVideo(at: firstURL, frameCount: 12)
        try await makeTinyVideo(at: secondURL, frameCount: 12)

        let clips = [
            mappedNLEClip(
                id: "clip_first",
                sourceURL: firstURL,
                displayName: firstURL.lastPathComponent,
                order: 0,
                timelineStartFrame: 0,
                timelineEndFrame: 12
            ),
            mappedNLEClip(
                id: "clip_second",
                sourceURL: secondURL,
                displayName: secondURL.lastPathComponent,
                order: 1,
                timelineStartFrame: 12,
                timelineEndFrame: 24
            )
        ]
        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: clips,
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )
        let compositionVideoTracks = try await composition.loadTracks(withMediaType: .video)
        let compositionVideoTrack = try XCTUnwrap(compositionVideoTracks.first)
        XCTAssertEqual(compositionVideoTrack.segments.count, 2)

        let maybeOverlayComposition = await AVAssetExportSessionFeasibility.makeSubtitleOverlayVideoComposition(
            asset: composition,
            overlayText: "NLE subtitles",
            fps: 30
        )
        let overlayComposition = try XCTUnwrap(maybeOverlayComposition)
        XCTAssertEqual(overlayComposition.renderSize.width, 160, accuracy: 0.001)
        XCTAssertEqual(overlayComposition.renderSize.height, 90, accuracy: 0.001)
        XCTAssertNotNil(overlayComposition.animationTool)
        XCTAssertFalse(overlayComposition.instructions.isEmpty)

        let cueTimings = BurnedSubtitleVideoExportRenderer.quantizedCueTimings(
            for: [
                SubtitleSegment(index: 1, start: 0.0, end: 0.32, text: "First clip"),
                SubtitleSegment(index: 2, start: 0.42, end: 0.72, text: "Second clip")
            ],
            fps: 30,
            duration: 0.8
        )
        XCTAssertEqual(cueTimings.count, 2)
        let cueTimingSnapshot = await MainActor.run {
            (
                firstStartFrame: cueTimings[0].startFrame,
                firstEndFrameExclusive: cueTimings[0].endFrameExclusive,
                secondStartFrame: cueTimings[1].startFrame
            )
        }
        XCTAssertEqual(cueTimingSnapshot.firstStartFrame, 0)
        XCTAssertGreaterThan(cueTimingSnapshot.secondStartFrame, cueTimingSnapshot.firstEndFrameExclusive)

        let report = await AVAssetExportSessionFeasibility.exportCompatibilityProof(
            asset: composition,
            outputURL: outputURL
        )

        XCTAssertTrue(report.isFeasible)
        XCTAssertNil(report.failureReason)
        XCTAssertEqual(report.videoTrackCount, 1)
        XCTAssertEqual(report.audioTrackCount, 0)
        XCTAssertEqual(report.durationSeconds, 0.8, accuracy: 0.15)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outputURL.path))
        let fileSize = try FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        XCTAssertGreaterThan(fileSize?.intValue ?? 0, 0)

        let exportedAsset = AVURLAsset(url: outputURL)
        let exportedDuration = try await exportedAsset.load(.duration)
        let exportedVideoTracks = try await exportedAsset.loadTracks(withMediaType: .video)
        XCTAssertEqual(exportedVideoTracks.count, 1)
        XCTAssertGreaterThan(exportedDuration.seconds, 0)
        XCTAssertEqual(exportedDuration.seconds, report.durationSeconds, accuracy: 0.25)
    }

    func testExportCompositionAllowsNoAudioFallback() async throws {
        let sourceURL = temporaryURL(filename: "tiny-video-without-audio.mp4")
        try await makeTinyVideo(at: sourceURL)

        let composition = await AVAssetExportSessionFeasibility.makeExportComposition(
            from: AVURLAsset(url: sourceURL)
        )
        let exportComposition = try XCTUnwrap(composition)
        let tracks = try await exportComposition.load(.tracks)

        XCTAssertEqual(tracks.filter { $0.mediaType == .video }.count, 1)
        XCTAssertEqual(tracks.filter { $0.mediaType == .audio }.count, 0)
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

    private func makeTinyAudio(
        at url: URL,
        duration: TimeInterval = 1.0,
        sampleRate: Double = 44_100
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: url)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = try XCTUnwrap(AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        ))
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        ))
        buffer.frameLength = frameCount

        if let samples = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                let phase = 2 * Double.pi * 440 * Double(frame) / sampleRate
                samples[frame] = Float(sin(phase) * 0.05)
            }
        }

        try file.write(from: buffer)
    }

    private func makeAudioVideoComposition(
        videoURL: URL,
        audioURL: URL
    ) async throws -> AVMutableComposition {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let audioTrack = try XCTUnwrap(audioTracks.first)
        let duration = try await videoAsset.load(.duration)
        let timeRange = CMTimeRange(start: .zero, duration: duration)

        let composition = AVMutableComposition()
        let compositionVideoTrack = try XCTUnwrap(
            composition.addMutableTrack(
                withMediaType: .video,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionVideoTrack.insertTimeRange(timeRange, of: videoTrack, at: .zero)
        compositionVideoTrack.preferredTransform = try await videoTrack.load(.preferredTransform)

        let compositionAudioTrack = try XCTUnwrap(
            composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
            )
        )
        try compositionAudioTrack.insertTimeRange(timeRange, of: audioTrack, at: .zero)
        return composition
    }

    private func mappedNLEClip(
        id: String,
        sourceURL: URL,
        displayName: String,
        order: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        fps: Double = 30
    ) -> AISSProjectMappedClip {
        let frameCount = max(1, timelineEndFrame - timelineStartFrame)
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: fps),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: fps),
            sourceFrameCount: frameCount,
            sourceDuration: FrameClockSync.time(for: frameCount, fps: fps),
            sourceStartFrame: 0,
            sourceEndFrame: frameCount,
            sourceMediaFrameCount: frameCount,
            fps: fps,
            sourceSize: CGSize(width: 160, height: 90)
        )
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
