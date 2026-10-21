import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Darwin
import Foundation

enum AV1ReaderWriterHEVCTranscoder {
    static func transcode(
        configuration: AV1HEVCReaderWriterConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        try? FileManager.default.createDirectory(
            at: configuration.outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.outputURL)

        let writer = try AVAssetWriter(outputURL: configuration.outputURL, fileType: configuration.outputFileType)
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: writerVideoOutputSettings(
                encodedSize: configuration.encodedSize,
                renderSize: configuration.renderSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = configuration.preferredTransform

        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: pixelBufferAttributes(size: configuration.encodedSize)
        )

        guard writer.canAdd(videoInput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -4,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add HEVC video input."]
            )
        }
        writer.add(videoInput)

        var audioInput: AVAssetWriterInput?
        var audioOutput: AVAssetReaderTrackOutput?
        if let audioTrack = configuration.audioTrack {
            let candidateAudioInput = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: nil,
                sourceFormatHint: configuration.audioFormatHint
            )
            candidateAudioInput.expectsMediaDataInRealTime = false
            if writer.canAdd(candidateAudioInput) {
                writer.add(candidateAudioInput)
                audioInput = candidateAudioInput
                let candidateAudioOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
                candidateAudioOutput.alwaysCopiesSampleData = false
                audioOutput = candidateAudioOutput
            }
        }

        let reader = try AVAssetReader(asset: configuration.asset)
        var exceptionMessage: NSString?
        guard let videoOutput = AISSAssetReaderOutputFactory.trackOutput(
            for: configuration.videoTrack,
            outputSettings: readerOutputSettings(),
            exceptionMessage: &exceptionMessage
        ) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -5,
                userInfo: [NSLocalizedDescriptionKey: exceptionMessage as String? ?? "Failed to create an AV1 reader output."]
            )
        }
        videoOutput.alwaysCopiesSampleData = false

        guard reader.canAdd(videoOutput) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -6,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add an AV1 video reader output."]
            )
        }
        reader.add(videoOutput)

        if let audioOutput {
            guard reader.canAdd(audioOutput) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -7,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to add an audio reader output."]
                )
            }
            reader.add(audioOutput)
        }

        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -8,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start HEVC writer."]
            )
        }
        guard reader.startReading() else {
            writer.cancelWriting()
            throw reader.error ?? NSError(
                domain: "AV1Transcoder",
                code: -9,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start AV1 reader."]
            )
        }

        writer.startSession(atSourceTime: .zero)

        do {
            try await writeVideoSamples(
                from: videoOutput,
                to: videoInput,
                adaptor: pixelBufferAdaptor,
                duration: configuration.duration,
                writer: writer,
                progressHandler: progressHandler
            )
            videoInput.markAsFinished()

            if let audioInput, let audioOutput {
                try await writeAudioSamples(
                    from: audioOutput,
                    to: audioInput,
                    writer: writer
                )
                audioInput.markAsFinished()
            }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }

        if reader.status == .failed {
            writer.cancelWriting()
            throw reader.error ?? NSError(
                domain: "AV1Transcoder",
                code: -10,
                userInfo: [NSLocalizedDescriptionKey: "AV1 reader failed during H.265 conversion."]
            )
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: configuration.outputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -11,
                userInfo: [NSLocalizedDescriptionKey: "H.265 output file was not finalized."]
            )
        }
    }

    /// A failed writer never becomes ready again; waiting on it would spin forever.
    static func throwIfWriterFailed(_ writer: AVAssetWriter) throws {
        guard writer.status == .failed || writer.status == .cancelled else { return }
        throw writer.error ?? NSError(
            domain: "AV1Transcoder",
            code: -19,
            userInfo: [NSLocalizedDescriptionKey: "H.265 writer stopped before the conversion finished."]
        )
    }

    private static func writeVideoSamples(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        duration: CMTime,
        writer: AVAssetWriter,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        guard let pool = adaptor.pixelBufferPool else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -12,
                userInfo: [NSLocalizedDescriptionKey: "Missing video pixel buffer pool."]
            )
        }

        let durationSeconds = max(FrameTimeQuantizer.seconds(from: duration), 0.001)
        var wroteAnyFrame = false

        while true {
            try throwIfCancelled()
            try throwIfWriterFailed(writer)

            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }
            guard let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
                  let destinationPixelBuffer = makePixelBuffer(from: pool) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -13,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to prepare a video frame for H.265 encoding."]
                )
            }

            guard copyPixelBuffer(sourcePixelBuffer, to: destinationPixelBuffer) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -14,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to copy an AV1 frame into the H.265 buffer."]
                )
            }

            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            guard adaptor.append(destinationPixelBuffer, withPresentationTime: presentationTime) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -15,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append a video frame to the H.265 writer."]
                )
            }

            wroteAnyFrame = true
            let progress = min(
                max(FrameTimeQuantizer.seconds(from: presentationTime) / durationSeconds, 0.02),
                0.98
            )
            await progressHandler(progress)
        }

        guard wroteAnyFrame else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -16,
                userInfo: [NSLocalizedDescriptionKey: "The AV1 source did not produce any video frames."]
            )
        }
    }

    private static func writeAudioSamples(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput,
        writer: AVAssetWriter
    ) async throws {
        while true {
            try throwIfCancelled()
            try throwIfWriterFailed(writer)

            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }

            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }

            guard input.append(sampleBuffer) else {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -17,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append audio samples to the H.265 writer."]
                )
            }
        }
    }

    nonisolated static func throwIfCancelled() throws {
        if Task.isCancelled {
            throw AV1HEVCTranscodeCancellationError()
        }
    }

    private static func readerOutputSettings() -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
    }

    private static func pixelBufferAttributes(size: CGSize) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(max(size.width.rounded(), 1)),
            kCVPixelBufferHeightKey as String: Int(max(size.height.rounded(), 1)),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
    }

    nonisolated static func writerVideoOutputSettings(
        encodedSize: CGSize,
        renderSize: CGSize
    ) -> [String: Any] {
        let width = Int(max(encodedSize.width.rounded(), 2))
        let height = Int(max(encodedSize.height.rounded(), 2))
        let bitrate = max(Int(renderSize.width * renderSize.height * 6), 2_000_000)
        return [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate
            ]
        ]
    }

    private static func makePixelBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    private static func copyPixelBuffer(_ source: CVPixelBuffer, to destination: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(source, .readOnly)
        CVPixelBufferLockBaseAddress(destination, [])
        defer {
            CVPixelBufferUnlockBaseAddress(destination, [])
            CVPixelBufferUnlockBaseAddress(source, .readOnly)
        }

        guard let sourceBase = CVPixelBufferGetBaseAddress(source),
              let destinationBase = CVPixelBufferGetBaseAddress(destination) else {
            return false
        }

        let rows = min(CVPixelBufferGetHeight(source), CVPixelBufferGetHeight(destination))
        let sourceBytesPerRow = CVPixelBufferGetBytesPerRow(source)
        let destinationBytesPerRow = CVPixelBufferGetBytesPerRow(destination)
        let bytesPerRow = min(sourceBytesPerRow, destinationBytesPerRow)

        for row in 0..<rows {
            memcpy(
                destinationBase.advanced(by: row * destinationBytesPerRow),
                sourceBase.advanced(by: row * sourceBytesPerRow),
                bytesPerRow
            )
        }
        return true
    }
}
