import AVFoundation
import CoreGraphics
import CoreText
import CoreVideo
import Foundation

nonisolated struct AVAssetWriterSubtitleCue: Equatable, Sendable {
    var startFrame: Int
    var endFrame: Int
    var text: String

    nonisolated init(startFrame: Int, endFrame: Int, text: String) {
        self.startFrame = max(0, startFrame)
        self.endFrame = max(self.startFrame, endFrame)
        self.text = text
    }

    nonisolated func contains(frame: Int) -> Bool {
        frame >= startFrame && frame <= endFrame && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

nonisolated struct AVAssetWriterFeasibilityReport: Equatable, Sendable {
    var isFeasible: Bool
    var outputFileType: String
    var videoTrackCount: Int
    var audioTrackCount: Int
    var naturalSize: CGSize
    var nominalFrameRate: Double
    var durationSeconds: Double
    var renderedFrameCount: Int
    var writtenFrameCount: Int
    var failureReason: AVAssetWriterFeasibilityFailure?
}

nonisolated enum AVAssetWriterFeasibilityFailure: String, Equatable, Sendable {
    case missingVideoTrack
    case readerUnavailable
    case readerOutputUnavailable
    case readerCannotAddOutput
    case writerUnavailable
    case writerCannotAddInput
    case pixelBufferPoolUnavailable
    case pixelBufferCreationFailed
    case readerFailed
    case writerFailed
    case noFramesWritten
    case cancelled
}

enum AVAssetWriterFeasibility {
    nonisolated static func exportProof(
        asset: AVAsset,
        outputURL: URL,
        cues: [AVAssetWriterSubtitleCue],
        outputFileType: AVFileType = .mp4,
        frameLimit: Int? = nil
    ) async -> AVAssetWriterFeasibilityReport {
        let metadata = await metadata(for: asset)
        let tracks = try? await asset.load(.tracks)
        guard let videoTrack = tracks?.first(where: { $0.mediaType == .video }) else {
            return report(
                metadata: metadata,
                outputFileType: outputFileType,
                renderedFrameCount: 0,
                writtenFrameCount: 0,
                failureReason: .missingVideoTrack
            )
        }

        guard let reader = try? AVAssetReader(asset: asset) else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .readerUnavailable)
        }

        var exceptionMessage: NSString?
        guard let readerOutput = AISSAssetReaderOutputFactory.trackOutput(
            for: videoTrack,
            outputSettings: readerOutputSettings(),
            exceptionMessage: &exceptionMessage
        ) else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .readerOutputUnavailable)
        }
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .readerCannotAddOutput)
        }
        reader.add(readerOutput)

        try? FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: outputURL)

        guard let writer = try? AVAssetWriter(outputURL: outputURL, fileType: outputFileType) else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .writerUnavailable)
        }
        let writerInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: writerOutputSettings(size: metadata.naturalSize, fps: metadata.nominalFrameRate)
        )
        writerInput.expectsMediaDataInRealTime = false

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: pixelBufferAttributes(size: metadata.naturalSize)
        )
        guard writer.canAdd(writerInput) else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .writerCannotAddInput)
        }
        writer.add(writerInput)

        guard reader.startReading() else {
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .readerFailed)
        }
        guard writer.startWriting() else {
            reader.cancelReading()
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .writerFailed)
        }
        writer.startSession(atSourceTime: .zero)

        guard let pool = adaptor.pixelBufferPool else {
            reader.cancelReading()
            writer.cancelWriting()
            return report(metadata: metadata, outputFileType: outputFileType, failureReason: .pixelBufferPoolUnavailable)
        }

        let fps = normalizedFPS(metadata.nominalFrameRate)
        var renderedFrameCount = 0
        var writtenFrameCount = 0
        var frameIndex = 0
        var failureReason: AVAssetWriterFeasibilityFailure?

        while reader.status == .reading {
            if Task.isCancelled {
                failureReason = .cancelled
                break
            }
            if let frameLimit, frameIndex >= frameLimit {
                break
            }
            guard writerInput.isReadyForMoreMediaData else {
                try? await Task.sleep(nanoseconds: 1_000_000)
                continue
            }
            guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                break
            }
            guard let sourcePixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
                  let destinationPixelBuffer = makePixelBuffer(from: pool) else {
                failureReason = .pixelBufferCreationFailed
                break
            }

            guard copyPixelBuffer(sourcePixelBuffer, to: destinationPixelBuffer) else {
                failureReason = .pixelBufferCreationFailed
                break
            }

            if let cue = activeCue(for: frameIndex, cues: cues),
               renderSubtitleOverlay(into: destinationPixelBuffer, renderSize: metadata.naturalSize, text: cue.text) {
                renderedFrameCount += 1
            }

            let presentationTime = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
            guard adaptor.append(destinationPixelBuffer, withPresentationTime: presentationTime) else {
                failureReason = .writerFailed
                break
            }
            writtenFrameCount += 1
            frameIndex += 1
        }

        if reader.status == .failed, failureReason == nil {
            failureReason = .readerFailed
        }

        writerInput.markAsFinished()
        if failureReason != nil {
            reader.cancelReading()
            writer.cancelWriting()
            return report(
                metadata: metadata,
                outputFileType: outputFileType,
                renderedFrameCount: renderedFrameCount,
                writtenFrameCount: writtenFrameCount,
                failureReason: failureReason
            )
        }

        if reader.status == .reading {
            reader.cancelReading()
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        if writtenFrameCount == 0 {
            failureReason = .noFramesWritten
        } else if writer.status != .completed || !FileManager.default.fileExists(atPath: outputURL.path) {
            failureReason = .writerFailed
        }

        return report(
            metadata: metadata,
            outputFileType: outputFileType,
            renderedFrameCount: renderedFrameCount,
            writtenFrameCount: writtenFrameCount,
            failureReason: failureReason
        )
    }

    nonisolated static func renderSubtitleOverlay(
        into pixelBuffer: CVPixelBuffer,
        renderSize: CGSize,
        text: String
    ) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return false
        }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard width > 0, height > 0 else { return false }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue
            | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let context = CGContext(
            data: baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return false
        }

        let resolvedWidth = max(renderSize.width, CGFloat(width))
        let resolvedHeight = max(renderSize.height, CGFloat(height))
        let fontSize = min(max(resolvedHeight * 0.07, 12), 42)
        let boxWidth = min(resolvedWidth * 0.78, resolvedWidth - 18)
        let boxHeight = fontSize * 1.75
        let box = CGRect(
            x: (resolvedWidth - boxWidth) / 2,
            y: max(resolvedHeight * 0.08, 8),
            width: boxWidth,
            height: boxHeight
        )

        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.78))
        context.fill(box)

        context.setStrokeColor(CGColor(red: 0.0, green: 0.78, blue: 0.95, alpha: 1))
        context.setLineWidth(max(2, fontSize * 0.08))
        context.stroke(box.insetBy(dx: 1, dy: 1))

        let textFont = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): textFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let attributedText = NSAttributedString(string: trimmed, attributes: attributes)
        let line = CTLineCreateWithAttributedString(attributedText)
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let textX = box.midX - min(lineWidth, box.width - fontSize) / 2
        let textY = box.midY - fontSize * 0.32
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: max(box.minX + fontSize * 0.35, textX), y: textY)
        CTLineDraw(line, context)
        return true
    }

    private nonisolated static func makePixelBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    private nonisolated static func copyPixelBuffer(_ source: CVPixelBuffer, to destination: CVPixelBuffer) -> Bool {
        guard CVPixelBufferGetPixelFormatType(source) == CVPixelBufferGetPixelFormatType(destination),
              CVPixelBufferGetPlaneCount(source) == CVPixelBufferGetPlaneCount(destination),
              CVPixelBufferGetPlaneCount(source) == 0 else {
            return false
        }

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

        let sourceHeight = CVPixelBufferGetHeight(source)
        let destinationHeight = CVPixelBufferGetHeight(destination)
        let rows = min(sourceHeight, destinationHeight)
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

    private nonisolated static func activeCue(
        for frameIndex: Int,
        cues: [AVAssetWriterSubtitleCue]
    ) -> AVAssetWriterSubtitleCue? {
        cues.first { $0.contains(frame: frameIndex) }
    }

    private nonisolated static func readerOutputSettings() -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
    }

    private nonisolated static func pixelBufferAttributes(size: CGSize) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(max(size.width.rounded(), 1)),
            kCVPixelBufferHeightKey as String: Int(max(size.height.rounded(), 1)),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
    }

    private nonisolated static func writerOutputSettings(size: CGSize, fps: Double) -> [String: Any] {
        let width = Int(max(size.width.rounded(), 1))
        let height = Int(max(size.height.rounded(), 1))
        let bitrate = max(width * height * Int(normalizedFPS(fps)) * 4, 1_000_000)
        return [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
    }

    private nonisolated static func metadata(for asset: AVAsset) async -> AVAssetWriterMediaMetadata {
        let tracks = (try? await asset.load(.tracks)) ?? []
        let videoTracks = tracks.filter { $0.mediaType == .video }
        let audioTracks = tracks.filter { $0.mediaType == .audio }
        let videoTrack = videoTracks.first
        let durationValue = (try? await asset.load(.duration)) ?? .zero
        let videoTrackLoaded = try? await videoTrack?.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        return AVAssetWriterMediaMetadata(
            videoTrackCount: videoTracks.count,
            audioTrackCount: audioTracks.count,
            naturalSize: normalizedRenderSize(
                naturalSize: videoTrackLoaded?.0 ?? .zero,
                preferredTransform: videoTrackLoaded?.1 ?? .identity
            ),
            nominalFrameRate: Double(videoTrackLoaded?.2 ?? 0),
            durationSeconds: validDuration(durationValue).seconds
        )
    }

    private nonisolated static func normalizedRenderSize(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform
    ) -> CGSize {
        BurnedSubtitleVideoExportRenderer.normalizedRenderSize(
            naturalSize: naturalSize,
            preferredTransform: preferredTransform
        )
    }

    private nonisolated static func normalizedFPS(_ fps: Double) -> CMTimeScale {
        let resolved = fps.isFinite && fps > 0 ? fps : 30
        return CMTimeScale(max(resolved.rounded(), 1))
    }

    private nonisolated static func validDuration(_ duration: CMTime) -> CMTime {
        guard duration.isValid, duration.isNumeric, duration.seconds.isFinite, duration.seconds > 0 else {
            return CMTime(seconds: 1, preferredTimescale: 600)
        }
        return duration
    }

    private nonisolated static func report(
        metadata: AVAssetWriterMediaMetadata,
        outputFileType: AVFileType,
        renderedFrameCount: Int = 0,
        writtenFrameCount: Int = 0,
        failureReason: AVAssetWriterFeasibilityFailure?
    ) -> AVAssetWriterFeasibilityReport {
        AVAssetWriterFeasibilityReport(
            isFeasible: failureReason == nil,
            outputFileType: outputFileType.rawValue,
            videoTrackCount: metadata.videoTrackCount,
            audioTrackCount: metadata.audioTrackCount,
            naturalSize: metadata.naturalSize,
            nominalFrameRate: metadata.nominalFrameRate,
            durationSeconds: metadata.durationSeconds,
            renderedFrameCount: renderedFrameCount,
            writtenFrameCount: writtenFrameCount,
            failureReason: failureReason
        )
    }
}

private nonisolated struct AVAssetWriterMediaMetadata: Sendable {
    var videoTrackCount: Int
    var audioTrackCount: Int
    var naturalSize: CGSize
    var nominalFrameRate: Double
    var durationSeconds: Double
}
