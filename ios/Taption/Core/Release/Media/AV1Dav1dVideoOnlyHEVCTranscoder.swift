import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import TaptionDav1d

nonisolated(unsafe) private let taptionDav1dWriterFailure: Int32 = -20_001

struct SoftwareYUVPictureView {
    let width: Int
    let height: Int
    let bitDepth: Int
    let layout: Int32
    let plane0: UnsafePointer<UInt8>?
    let plane1: UnsafePointer<UInt8>?
    let plane2: UnsafePointer<UInt8>?
    let lumaStride: Int
    let chromaStride: Int
    let timestamp: Int64
    let timestampTimescale: Int32
}

nonisolated private func taptionDav1dPictureCallback(
    _ context: UnsafeMutableRawPointer?,
    _ picture: UnsafePointer<TaptionDav1dPictureView>?
) -> Int32 {
    guard let context, let picture else {
        return taptionDav1dWriterFailure
    }
    let writer = Unmanaged<SoftwareYUVHEVCFrameWriter>.fromOpaque(context).takeUnretainedValue()
    let value = picture.pointee
    return writer.consume(
        SoftwareYUVPictureView(
            width: Int(value.width),
            height: Int(value.height),
            bitDepth: Int(value.bitDepth),
            layout: value.layout,
            plane0: value.planes.0,
            plane1: value.planes.1,
            plane2: value.planes.2,
            lumaStride: Int(value.strides.0),
            chromaStride: Int(value.strides.1),
            timestamp: value.timestamp,
            timestampTimescale: 1_000_000
        )
    )
}

enum AV1Dav1dVideoOnlyHEVCTranscoder {
    static func transcode(
        sourceURL: URL,
        configuration: AV1HEVCFrameConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        let asset = AVURLAsset(url: sourceURL)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw error(code: -80, message: "The AV1 source has no video track.")
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderSampleReferenceOutput(track: videoTrack)
        guard reader.canAdd(output) else {
            throw error(code: -81, message: "The AV1 compressed track cannot be read.")
        }
        reader.add(output)
        let sourceHandle = try FileHandle(forReadingFrom: sourceURL)
        defer { try? sourceHandle.close() }

        let frameWriter = try SoftwareYUVHEVCFrameWriter(configuration: configuration)
        guard let decoder = taption_dav1d_decoder_create(2, 1) else {
            throw error(code: -82, message: "Failed to initialize the dav1d AV1 decoder.")
        }
        let callbackContext = Unmanaged.passRetained(frameWriter).toOpaque()
        defer {
            taption_dav1d_decoder_destroy(decoder)
            Unmanaged<SoftwareYUVHEVCFrameWriter>.fromOpaque(callbackContext).release()
        }

        guard reader.startReading() else {
            throw reader.error ?? error(code: -83, message: "Failed to start AV1 compressed sample reading.")
        }

        do {
            while let sampleBuffer = output.copyNextSampleBuffer() {
                try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
                guard let packet = try packetData(
                    from: sampleBuffer,
                    sourceHandle: sourceHandle
                ) else {
                    continue
                }
                let timestamp = microseconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
                let duration = microseconds(CMSampleBufferGetDuration(sampleBuffer), invalidValue: 0)
                let result = packet.withUnsafeBytes { rawBuffer -> Int32 in
                    let bytes = rawBuffer.bindMemory(to: UInt8.self)
                    return taption_dav1d_decoder_decode(
                        decoder,
                        bytes.baseAddress,
                        bytes.count,
                        timestamp,
                        duration,
                        taptionDav1dPictureCallback,
                        callbackContext
                    )
                }
                try frameWriter.throwPendingError(orCodecResult: result, codecName: "dav1d")
                await progressHandler(frameWriter.progress)
            }

            guard reader.status == .completed else {
                throw reader.error ?? error(code: -84, message: "AV1 compressed sample reading did not complete.")
            }

            let drainResult = taption_dav1d_decoder_drain(
                decoder,
                taptionDav1dPictureCallback,
                callbackContext
            )
            try frameWriter.throwPendingError(orCodecResult: drainResult, codecName: "dav1d")
            try await frameWriter.finish()
            await progressHandler(1)
        } catch {
            reader.cancelReading()
            frameWriter.cancel()
            throw error
        }
    }

    private static func packetData(
        from sampleBuffer: CMSampleBuffer,
        sourceHandle: FileHandle
    ) throws -> Data? {
        let length = (0..<CMSampleBufferGetNumSamples(sampleBuffer)).reduce(into: 0) {
            $0 += CMSampleBufferGetSampleSize(sampleBuffer, at: $1)
        }
        guard length > 0 else { return nil }
        guard let offsetValue = CMGetAttachment(
            sampleBuffer,
            key: kCMSampleBufferAttachmentKey_SampleReferenceByteOffset,
            attachmentModeOut: nil
        ) as? NSNumber else {
            throw error(code: -85, message: "An AV1 sample has no source byte offset.")
        }
        try sourceHandle.seek(toOffset: offsetValue.uint64Value)
        guard let data = try sourceHandle.read(upToCount: length), data.count == length else {
            throw error(code: -87, message: "Failed to read an AV1 compressed sample from its container.")
        }
        return data
    }

    private static func microseconds(_ time: CMTime, invalidValue: Int64 = Int64.min) -> Int64 {
        guard time.isValid, !time.isIndefinite else { return invalidValue }
        return CMTimeConvertScale(time, timescale: 1_000_000, method: .default).value
    }

    fileprivate static func error(code: Int, message: String) -> NSError {
        NSError(
            domain: "AV1Transcoder",
            code: code,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }
}

nonisolated final class SoftwareYUVHEVCFrameWriter: @unchecked Sendable {
    private let configuration: AV1HEVCFrameConfiguration
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private let targetRect: CGRect
    private let stateLock = NSLock()

    private var frameCountStorage = 0
    private var pendingError: Error?
    private var firstTimestamp: Int64?
    private var lastPresentationTime = CMTime.invalid

    init(configuration: AV1HEVCFrameConfiguration) throws {
        self.configuration = configuration
        targetRect = CGRect(origin: .zero, size: configuration.targetSize)
        try? FileManager.default.createDirectory(
            at: configuration.videoOnlyOutputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: configuration.videoOnlyOutputURL)

        writer = try AVAssetWriter(
            outputURL: configuration.videoOnlyOutputURL,
            fileType: configuration.outputFileType
        )
        videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: AV1ReaderWriterHEVCTranscoder.writerVideoOutputSettings(
                encodedSize: configuration.targetSize,
                renderSize: configuration.targetSize
            )
        )
        videoInput.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(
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
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -88,
                message: "Failed to add the dav1d H.265 video input."
            )
        }
        writer.add(videoInput)
        guard writer.startWriting() else {
            throw writer.error ?? AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -89,
                message: "Failed to start the dav1d H.265 writer."
            )
        }
        writer.startSession(atSourceTime: .zero)
    }

    var progress: Double {
        stateLock.lock()
        defer { stateLock.unlock() }
        return min(max(Double(frameCountStorage) / Double(max(configuration.expectedFrameCount, 1)), 0), 1)
    }

    func consume(_ picture: SoftwareYUVPictureView) -> Int32 {
        do {
            try append(picture)
            return 0
        } catch {
            stateLock.lock()
            if pendingError == nil {
                pendingError = error
            }
            stateLock.unlock()
            return taptionDav1dWriterFailure
        }
    }

    func throwPendingError(orCodecResult result: Int32, codecName: String) throws {
        stateLock.lock()
        let error = pendingError
        stateLock.unlock()
        if let error {
            throw error
        }
        guard result >= 0 else {
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: Int(result),
                message: "\(codecName) could not decode the video bitstream (error \(result))."
            )
        }
    }

    func finish() async throws {
        stateLock.lock()
        let count = frameCountStorage
        stateLock.unlock()
        guard count > 0 else {
            writer.cancelWriting()
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -90,
                message: "dav1d did not produce any AV1 video frames."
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
            throw writer.error ?? AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -91,
                message: "The dav1d H.265 output file was not finalized."
            )
        }
    }

    func cancel() {
        writer.cancelWriting()
    }

    private func append(_ picture: SoftwareYUVPictureView) throws {
        guard picture.width > 0, picture.height > 0,
              (8...12).contains(picture.bitDepth) else {
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -92,
                message: "dav1d returned an unsupported AV1 picture format."
            )
        }
        guard let sourceBuffer = makeSourcePixelBuffer(from: picture) else {
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -93,
                message: "Failed to create the dav1d YUV pixel buffer."
            )
        }
        guard let targetPool = adaptor.pixelBufferPool else {
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -94,
                message: "Failed to access the H.265 pixel buffer pool."
            )
        }

        var targetBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(
            kCFAllocatorDefault,
            targetPool,
            &targetBuffer
        ) == kCVReturnSuccess,
        let targetBuffer else {
            throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -95,
                message: "Failed to allocate the H.265 output pixel buffer."
            )
        }

        let sourceImage = CIImage(cvPixelBuffer: sourceBuffer)
        let transformed = sourceImage.transformed(by: configuration.preferredTransform)
        let normalized = transformed.transformed(
            by: CGAffineTransform(
                translationX: -transformed.extent.minX,
                y: -transformed.extent.minY
            )
        )
        let scaleX = targetRect.width / max(normalized.extent.width, 1)
        let scaleY = targetRect.height / max(normalized.extent.height, 1)
        let renderImage = normalized.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        ciContext.render(renderImage, to: targetBuffer, bounds: targetRect, colorSpace: colorSpace)

        let presentationTime = nextPresentationTime(
            timestamp: picture.timestamp,
            timescale: picture.timestampTimescale
        )
        let deadline = ProcessInfo.processInfo.systemUptime + 15
        while !videoInput.isReadyForMoreMediaData {
            if writer.status == .failed || writer.status == .cancelled || Task.isCancelled {
                throw writer.error ?? AV1HEVCTranscodeCancellationError()
            }
            guard ProcessInfo.processInfo.systemUptime < deadline else {
                throw AV1Dav1dVideoOnlyHEVCTranscoder.error(
                    code: -96,
                    message: "Timed out waiting for the H.265 writer."
                )
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        guard adaptor.append(targetBuffer, withPresentationTime: presentationTime) else {
            throw writer.error ?? AV1Dav1dVideoOnlyHEVCTranscoder.error(
                code: -97,
                message: "Failed to append a dav1d frame to the H.265 writer."
            )
        }

        stateLock.lock()
        frameCountStorage += 1
        stateLock.unlock()
    }

    private func nextPresentationTime(timestamp: Int64, timescale: Int32) -> CMTime {
        var candidate: CMTime
        if timestamp != Int64.min {
            if firstTimestamp == nil {
                firstTimestamp = timestamp
            }
            candidate = CMTime(
                value: max(timestamp - (firstTimestamp ?? timestamp), 0),
                timescale: max(timescale, 1)
            )
        } else {
            stateLock.lock()
            let index = frameCountStorage
            stateLock.unlock()
            candidate = CMTimeMultiply(configuration.frameDuration, multiplier: Int32(clamping: index))
        }
        if lastPresentationTime.isValid,
           CMTimeCompare(candidate, lastPresentationTime) <= 0 {
            candidate = CMTimeAdd(lastPresentationTime, configuration.frameDuration)
        }
        lastPresentationTime = candidate
        return candidate
    }

    private func makeSourcePixelBuffer(from picture: SoftwareYUVPictureView) -> CVPixelBuffer? {
        let pixelFormat = picture.bitDepth == 8
            ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
            : kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        let attributes = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
        ] as CFDictionary
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferCreate(
            kCFAllocatorDefault,
            picture.width,
            picture.height,
            pixelFormat,
            attributes,
            &pixelBuffer
        ) == kCVReturnSuccess,
        let pixelBuffer else {
            return nil
        }
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard CVPixelBufferGetPlaneCount(pixelBuffer) == 2,
              let luma = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0),
              let chroma = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1),
              let sourceLuma = picture.plane0 else {
            return nil
        }

        if picture.bitDepth == 8 {
            copy8BitLuma(
                source: sourceLuma,
                sourceStride: picture.lumaStride,
                destination: luma.assumingMemoryBound(to: UInt8.self),
                destinationStride: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0),
                width: picture.width,
                height: picture.height
            )
            copy8BitChroma(
                picture: picture,
                destination: chroma.assumingMemoryBound(to: UInt8.self),
                destinationStride: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
            )
        } else {
            copy10BitLuma(
                source: sourceLuma,
                sourceStride: picture.lumaStride,
                destination: luma.assumingMemoryBound(to: UInt16.self),
                destinationStrideBytes: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0),
                width: picture.width,
                height: picture.height,
                sourceBitDepth: picture.bitDepth
            )
            copy10BitChroma(
                picture: picture,
                destination: chroma.assumingMemoryBound(to: UInt16.self),
                destinationStrideBytes: CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
            )
        }
        return pixelBuffer
    }

    private func copy8BitLuma(
        source: UnsafePointer<UInt8>,
        sourceStride: Int,
        destination: UnsafeMutablePointer<UInt8>,
        destinationStride: Int,
        width: Int,
        height: Int
    ) {
        for row in 0..<height {
            memcpy(
                destination.advanced(by: row * destinationStride),
                sourceRow(source, stride: sourceStride, row: row, height: height),
                width
            )
        }
    }

    private func copy10BitLuma(
        source: UnsafePointer<UInt8>,
        sourceStride: Int,
        destination: UnsafeMutablePointer<UInt16>,
        destinationStrideBytes: Int,
        width: Int,
        height: Int,
        sourceBitDepth: Int
    ) {
        let destinationStride = destinationStrideBytes / MemoryLayout<UInt16>.stride
        for row in 0..<height {
            let sourceWords = sourceRow(source, stride: sourceStride, row: row, height: height)
                .withMemoryRebound(to: UInt16.self, capacity: width) { $0 }
            let destinationRow = destination.advanced(by: row * destinationStride)
            for column in 0..<width {
                destinationRow[column] = p010Value(
                    Int(sourceWords[column]),
                    sourceBitDepth: sourceBitDepth
                )
            }
        }
    }

    private func copy8BitChroma(
        picture: SoftwareYUVPictureView,
        destination: UnsafeMutablePointer<UInt8>,
        destinationStride: Int
    ) {
        let chromaWidth = (picture.width + 1) / 2
        let chromaHeight = (picture.height + 1) / 2
        guard picture.layout != 0,
              let sourceU = picture.plane1,
              let sourceV = picture.plane2 else {
            for row in 0..<chromaHeight {
                memset(destination.advanced(by: row * destinationStride), 128, chromaWidth * 2)
            }
            return
        }
        for row in 0..<chromaHeight {
            let destinationRow = destination.advanced(by: row * destinationStride)
            for column in 0..<chromaWidth {
                destinationRow[column * 2] = UInt8(chromaSample8(
                    source: sourceU,
                    stride: picture.chromaStride,
                    layout: picture.layout,
                    column: column,
                    row: row,
                    width: picture.width,
                    height: picture.height
                ))
                destinationRow[column * 2 + 1] = UInt8(chromaSample8(
                    source: sourceV,
                    stride: picture.chromaStride,
                    layout: picture.layout,
                    column: column,
                    row: row,
                    width: picture.width,
                    height: picture.height
                ))
            }
        }
    }

    private func copy10BitChroma(
        picture: SoftwareYUVPictureView,
        destination: UnsafeMutablePointer<UInt16>,
        destinationStrideBytes: Int
    ) {
        let destinationStride = destinationStrideBytes / MemoryLayout<UInt16>.stride
        let chromaWidth = (picture.width + 1) / 2
        let chromaHeight = (picture.height + 1) / 2
        guard picture.layout != 0,
              let sourceU = picture.plane1,
              let sourceV = picture.plane2 else {
            for row in 0..<chromaHeight {
                let destinationRow = destination.advanced(by: row * destinationStride)
                for column in 0..<chromaWidth {
                    let neutral = p010Value(
                        1 << max(picture.bitDepth - 1, 0),
                        sourceBitDepth: picture.bitDepth
                    )
                    destinationRow[column * 2] = neutral
                    destinationRow[column * 2 + 1] = neutral
                }
            }
            return
        }
        for row in 0..<chromaHeight {
            let destinationRow = destination.advanced(by: row * destinationStride)
            for column in 0..<chromaWidth {
                destinationRow[column * 2] = p010Value(chromaSample10(
                    source: sourceU,
                    stride: picture.chromaStride,
                    layout: picture.layout,
                    column: column,
                    row: row,
                    width: picture.width,
                    height: picture.height
                ), sourceBitDepth: picture.bitDepth)
                destinationRow[column * 2 + 1] = p010Value(chromaSample10(
                    source: sourceV,
                    stride: picture.chromaStride,
                    layout: picture.layout,
                    column: column,
                    row: row,
                    width: picture.width,
                    height: picture.height
                ), sourceBitDepth: picture.bitDepth)
            }
        }
    }

    private func chromaSample8(
        source: UnsafePointer<UInt8>,
        stride: Int,
        layout: Int32,
        column: Int,
        row: Int,
        width: Int,
        height: Int
    ) -> Int {
        chromaSample(
            layout: layout,
            column: column,
            row: row,
            width: width,
            height: height
        ) { sourceColumn, sourceRowIndex, sourceHeight in
            Int(sourceRow(source, stride: stride, row: sourceRowIndex, height: sourceHeight)[sourceColumn])
        }
    }

    private func chromaSample10(
        source: UnsafePointer<UInt8>,
        stride: Int,
        layout: Int32,
        column: Int,
        row: Int,
        width: Int,
        height: Int
    ) -> Int {
        chromaSample(
            layout: layout,
            column: column,
            row: row,
            width: width,
            height: height
        ) { sourceColumn, sourceRowIndex, sourceHeight in
            let rowPointer = sourceRow(source, stride: stride, row: sourceRowIndex, height: sourceHeight)
            return rowPointer.withMemoryRebound(to: UInt16.self, capacity: sourceColumn + 1) {
                Int($0[sourceColumn])
            }
        }
    }

    private func chromaSample(
        layout: Int32,
        column: Int,
        row: Int,
        width: Int,
        height: Int,
        read: (Int, Int, Int) -> Int
    ) -> Int {
        let sourceWidth: Int
        let sourceHeight: Int
        let horizontalScale: Int
        let verticalScale: Int
        switch layout {
        case 1: // I420
            sourceWidth = (width + 1) / 2
            sourceHeight = (height + 1) / 2
            horizontalScale = 1
            verticalScale = 1
        case 2: // I422
            sourceWidth = (width + 1) / 2
            sourceHeight = height
            horizontalScale = 1
            verticalScale = 2
        case 3: // I444
            sourceWidth = width
            sourceHeight = height
            horizontalScale = 2
            verticalScale = 2
        default:
            return 128
        }

        var total = 0
        var count = 0
        for verticalOffset in 0..<verticalScale {
            let sourceRowIndex = min(row * verticalScale + verticalOffset, sourceHeight - 1)
            for horizontalOffset in 0..<horizontalScale {
                let sourceColumn = min(column * horizontalScale + horizontalOffset, sourceWidth - 1)
                total += read(sourceColumn, sourceRowIndex, sourceHeight)
                count += 1
            }
        }
        return total / max(count, 1)
    }

    private func sourceRow(
        _ source: UnsafePointer<UInt8>,
        stride: Int,
        row: Int,
        height: Int
    ) -> UnsafePointer<UInt8> {
        if stride >= 0 {
            return source.advanced(by: row * stride)
        }
        return source.advanced(by: (height - 1 - row) * -stride)
    }

    private func p010Value(_ sourceValue: Int, sourceBitDepth: Int) -> UInt16 {
        let tenBitValue = sourceBitDepth > 10
            ? sourceValue >> (sourceBitDepth - 10)
            : sourceValue << (10 - sourceBitDepth)
        return UInt16(clamping: min(max(tenBitValue, 0), 1_023)) << 6
    }
}
