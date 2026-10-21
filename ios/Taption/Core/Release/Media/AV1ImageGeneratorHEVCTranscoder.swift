import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation

enum AV1ImageGeneratorHEVCTranscoder {
    static func transcode(
        sourceURL: URL,
        configuration: AV1HEVCFrameConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        try? FileManager.default.createDirectory(
            at: configuration.videoOnlyOutputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)

        let writer = try AVAssetWriter(
            outputURL: configuration.videoOnlyOutputURL,
            fileType: configuration.outputFileType
        )
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: AV1ReaderWriterHEVCTranscoder.writerVideoOutputSettings(
                encodedSize: configuration.targetSize,
                renderSize: configuration.targetSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(max(configuration.targetSize.width.rounded(), 2)),
                kCVPixelBufferHeightKey as String: Int(max(configuration.targetSize.height.rounded(), 2)),
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -71,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add the frame-generator H.265 video input."]
            )
        }
        writer.add(videoInput)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -72,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the frame-generator H.265 writer."]
            )
        }
        writer.startSession(atSourceTime: .zero)

        guard let pixelBufferPool = adaptor.pixelBufferPool else {
            writer.cancelWriting()
            throw NSError(
                domain: "AV1Transcoder",
                code: -73,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the frame-generator pixel buffer pool."]
            )
        }

        let asset = AVURLAsset(url: sourceURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        // Decode near the writer's target size instead of materializing a full
        // native-resolution (often 4K) CGImage before the CI render step.
        generator.maximumSize = configuration.targetSize
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let ciContext = CIContext(options: [.cacheIntermediates: false])
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let frameRect = CGRect(origin: .zero, size: configuration.targetSize)
        let frameDurationSeconds = FrameTimeQuantizer.seconds(
            from: configuration.frameDuration
        )
        let durationSeconds = max(
            FrameTimeQuantizer.seconds(from: configuration.duration),
            frameDurationSeconds,
            0.001
        )
        let estimatedFrameCount = max(configuration.expectedFrameCount, 1)
        var wroteAnyFrame = false

        do {
            for frameIndex in 0..<estimatedFrameCount {
                try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()

                while !videoInput.isReadyForMoreMediaData {
                    try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
                    try AV1ReaderWriterHEVCTranscoder.throwIfWriterFailed(writer)
                    try await Task.sleep(nanoseconds: 2_000_000)
                }

                let presentationTime = CMTimeMultiply(
                    configuration.frameDuration,
                    multiplier: Int32(clamping: frameIndex)
                )
                if FrameTimeQuantizer.seconds(from: presentationTime)
                    >= durationSeconds + frameDurationSeconds {
                    break
                }

                let cgImage = try await generator.image(at: presentationTime).image

                try autoreleasepool {
                    var pixelBuffer: CVPixelBuffer?
                    guard CVPixelBufferPoolCreatePixelBuffer(
                        kCFAllocatorDefault,
                        pixelBufferPool,
                        &pixelBuffer
                    ) == kCVReturnSuccess,
                    let pixelBuffer else {
                        throw NSError(
                            domain: "AV1Transcoder",
                            code: -74,
                            userInfo: [NSLocalizedDescriptionKey: "Failed to allocate a frame-generator pixel buffer."]
                        )
                    }

                    let sourceImage = CIImage(cgImage: cgImage)
                    let sourceExtent = sourceImage.extent
                    let scaleX = frameRect.width / max(sourceExtent.width, 1)
                    let scaleY = frameRect.height / max(sourceExtent.height, 1)
                    let renderImage = sourceImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                    ciContext.render(renderImage, to: pixelBuffer, bounds: frameRect, colorSpace: colorSpace)

                    guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                        throw writer.error ?? NSError(
                            domain: "AV1Transcoder",
                            code: -75,
                            userInfo: [NSLocalizedDescriptionKey: "Failed to append a frame-generator video frame to the H.265 writer."]
                        )
                    }
                }

                wroteAnyFrame = true
                await progressHandler(min(max(Double(frameIndex + 1) / Double(estimatedFrameCount), 0), 1))
            }
        } catch {
            generator.cancelAllCGImageGeneration()
            writer.cancelWriting()
            throw error
        }

        generator.cancelAllCGImageGeneration()

        guard wroteAnyFrame else {
            writer.cancelWriting()
            throw NSError(
                domain: "AV1Transcoder",
                code: -76,
                userInfo: [NSLocalizedDescriptionKey: "The AV1 source did not produce any frame-generator video frames."]
            )
        }

        videoInput.markAsFinished()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: configuration.videoOnlyOutputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -77,
                userInfo: [NSLocalizedDescriptionKey: "Frame-generator H.265 output file was not finalized."]
            )
        }
    }
}
