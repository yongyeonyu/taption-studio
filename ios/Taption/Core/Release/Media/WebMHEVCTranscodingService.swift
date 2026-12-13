import AVFoundation
#if targetEnvironment(macCatalyst)
import CoreAudio
#endif
import CoreGraphics
import CoreMedia
import Foundation
import TaptionDav1d
import TaptionWebMCodecs

struct WebMHEVCTranscodeResult: Sendable {
    let outputURL: URL
    let sourceInspection: MediaCompatibilityInspection
    let outputInspection: MediaCompatibilityInspection
    let decodedAudioSampleCount: Int
    let durationSeconds: Double
}

nonisolated private let webMDecodeCallbackFailure: Int32 = -30_001

nonisolated private func taptionWebMPictureCallback(
    _ context: UnsafeMutableRawPointer?,
    _ picture: UnsafePointer<TaptionWebMPictureView>?
) -> Int32 {
    guard let context, let picture else { return webMDecodeCallbackFailure }
    return Unmanaged<WebMDecodeContext>
        .fromOpaque(context)
        .takeUnretainedValue()
        .consume(picture: picture.pointee)
}

nonisolated private func taptionWebMAudioCallback(
    _ context: UnsafeMutableRawPointer?,
    _ audio: UnsafePointer<TaptionWebMAudioView>?
) -> Int32 {
    guard let context, let audio else { return webMDecodeCallbackFailure }
    return Unmanaged<WebMDecodeContext>
        .fromOpaque(context)
        .takeUnretainedValue()
        .consume(audio: audio.pointee)
}

nonisolated private func taptionWebMAV1PacketCallback(
    _ context: UnsafeMutableRawPointer?,
    _ packet: UnsafePointer<TaptionWebMAV1PacketView>?
) -> Int32 {
    guard let context, let packet else { return webMDecodeCallbackFailure }
    return Unmanaged<WebMAV1DecodeContext>
        .fromOpaque(context)
        .takeUnretainedValue()
        .consume(packet: packet.pointee)
}

nonisolated private func taptionWebMAV1AudioCallback(
    _ context: UnsafeMutableRawPointer?,
    _ audio: UnsafePointer<TaptionWebMAudioView>?
) -> Int32 {
    guard let context, let audio else { return webMDecodeCallbackFailure }
    return Unmanaged<WebMAV1DecodeContext>
        .fromOpaque(context)
        .takeUnretainedValue()
        .consume(audio: audio.pointee)
}

nonisolated private func taptionWebMAV1PictureCallback(
    _ context: UnsafeMutableRawPointer?,
    _ picture: UnsafePointer<TaptionDav1dPictureView>?
) -> Int32 {
    guard let context, let picture else { return webMDecodeCallbackFailure }
    return Unmanaged<WebMAV1DecodeContext>
        .fromOpaque(context)
        .takeUnretainedValue()
        .consume(picture: picture.pointee)
}

nonisolated final class WebMHEVCTranscodingService: @unchecked Sendable {
    private let stateLock = NSLock()
    private var isCancelled = false
    private var activeOutputURLStorage: URL?

    var activeOutputURL: URL? {
        stateLock.withLock { activeOutputURLStorage }
    }

    func cancel() {
        stateLock.withLock { isCancelled = true }
    }

    func transcode(
        sourceURL: URL,
        outputDirectory: URL,
        progressHandler: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> WebMHEVCTranscodeResult {
        try throwIfCancelled()
        let started = ProcessInfo.processInfo.systemUptime
        let source = try await MediaCompatibilityInspector.inspect(url: sourceURL)
        try throwIfCancelled()
        guard source.codec == .av1 || source.codec == .vp8 || source.codec == .vp9 else {
            throw Self.error(code: -1, message: "The source is not AV1, VP8 or VP9 WebM media.")
        }
        if source.hasAudio,
           (source.audioChannels == nil || source.audioSampleRate == nil) {
            throw Self.error(
                code: -2,
                message: "This WebM audio codec is not supported by the permissive codec set."
            )
        }

        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let token = UUID().uuidString
        let videoOnlyURL = outputDirectory.appendingPathComponent("webm-video-\(token).mp4")
        let decodedAudioURL = outputDirectory.appendingPathComponent("webm-audio-\(token).caf")
        let outputURL = outputDirectory.appendingPathComponent("webm-hevc-\(token).mp4")
        stateLock.withLock { activeOutputURLStorage = outputURL }
        defer {
            try? FileManager.default.removeItem(at: videoOnlyURL)
            try? FileManager.default.removeItem(at: decodedAudioURL)
            stateLock.withLock { activeOutputURLStorage = nil }
        }

        do {
            let fps = FrameTimeQuantizer.normalizeFPS(source.framesPerSecond)
            let expectedFrameCount = max(
                1,
                FrameTimeQuantizer.frameCount(
                    duration: source.durationSeconds,
                    fps: fps,
                    mode: .nearest
                )
            )
            let duration = FrameTimeQuantizer.cmTime(for: expectedFrameCount, fps: fps)
            let frameDuration = FrameTimeQuantizer.frameDuration(fps: fps)
            let targetSize = Self.evenSize(width: source.width, height: source.height)
            let configuration = AV1HEVCFrameConfiguration(
                preferredTransform: .identity,
                targetSize: targetSize,
                frameDuration: frameDuration,
                fps: fps,
                expectedFrameCount: expectedFrameCount,
                duration: duration,
                includesAudio: source.hasAudio,
                videoOnlyOutputURL: videoOnlyURL,
                outputURL: outputURL,
                outputFileType: .mp4
            )

            let decodeTask = Task.detached(priority: .userInitiated) {
                try await Self.decode(
                    sourceURL: sourceURL,
                    configuration: configuration,
                    audioOutputURL: source.hasAudio ? decodedAudioURL : nil,
                    audioChannels: source.audioChannels,
                    audioSampleRate: source.audioSampleRate,
                    isCancelled: { self.cancellationRequested },
                    progressHandler: progressHandler
                )
            }
            let decodedAudioSampleCount = try await withTaskCancellationHandler {
                try await decodeTask.value
            } onCancel: {
                decodeTask.cancel()
                self.cancel()
            }
            try throwIfCancelled()
            await progressHandler(0.8)

            if source.hasAudio {
                try await Self.mux(
                    videoURL: videoOnlyURL,
                    audioURL: decodedAudioURL,
                    outputURL: outputURL,
                    targetDuration: duration,
                    isCancelled: { self.cancellationRequested }
                )
            } else {
                try? FileManager.default.removeItem(at: outputURL)
                try FileManager.default.moveItem(at: videoOnlyURL, to: outputURL)
            }
            try throwIfCancelled()
            await progressHandler(0.95)

            let output = try await MediaCompatibilityInspector.inspect(url: outputURL)
            try throwIfCancelled()
            guard output.codec == .hevc,
                  output.hasAudio == source.hasAudio,
                  output.width == Int(targetSize.width),
                  output.height == Int(targetSize.height),
                  abs(output.durationSeconds - source.durationSeconds) <= 0.15 else {
                throw Self.error(code: -3, message: "The H.265/AAC output contract was not satisfied.")
            }
            await progressHandler(1)
            return WebMHEVCTranscodeResult(
                outputURL: outputURL,
                sourceInspection: source,
                outputInspection: output,
                decodedAudioSampleCount: decodedAudioSampleCount,
                durationSeconds: ProcessInfo.processInfo.systemUptime - started
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }

    private func throwIfCancelled() throws {
        if Task.isCancelled || cancellationRequested {
            throw CancellationError()
        }
    }

    private var cancellationRequested: Bool {
        stateLock.withLock { isCancelled }
    }

    private static func decode(
        sourceURL: URL,
        configuration: AV1HEVCFrameConfiguration,
        audioOutputURL: URL?,
        audioChannels: Int?,
        audioSampleRate: Int?,
        isCancelled: @escaping @Sendable () -> Bool,
        progressHandler: @escaping @Sendable (Double) async -> Void
    ) async throws -> Int {
        var mediaInfo = TaptionWebMMediaInfo()
        guard let decoder = sourceURL.path.withCString({
            taption_webm_decoder_open($0, &mediaInfo)
        }) else {
            throw error(code: -20, message: "Failed to open the WebM container with libwebm.")
        }
        defer { taption_webm_decoder_close(decoder) }

        if mediaInfo.videoCodec == 1 {
            let context = try WebMAV1DecodeContext(
                configuration: configuration,
                audioOutputURL: audioOutputURL,
                audioChannels: audioChannels,
                audioSampleRate: audioSampleRate,
                isCancelled: isCancelled,
                progressHandler: progressHandler
            )
            let opaque = Unmanaged.passRetained(context).toOpaque()
            defer { Unmanaged<WebMAV1DecodeContext>.fromOpaque(opaque).release() }

            do {
                let result = taption_webm_decoder_decode_av1(
                    decoder,
                    taptionWebMAV1PacketCallback,
                    audioOutputURL == nil ? nil : taptionWebMAV1AudioCallback,
                    opaque
                )
                let codecMessage = String(cString: taption_webm_decoder_last_error(decoder))
                try context.throwPendingError(
                    codecResult: result,
                    codecMessage: codecMessage
                )
                return try await context.finish()
            } catch {
                context.cancel()
                throw error
            }
        }

        let context = try WebMDecodeContext(
            configuration: configuration,
            audioOutputURL: audioOutputURL,
            audioChannels: audioChannels,
            audioSampleRate: audioSampleRate,
            isCancelled: isCancelled,
            progressHandler: progressHandler
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        defer { Unmanaged<WebMDecodeContext>.fromOpaque(opaque).release() }

        do {
            let result = taption_webm_decoder_decode(
                decoder,
                taptionWebMPictureCallback,
                audioOutputURL == nil ? nil : taptionWebMAudioCallback,
                opaque
            )
            let codecMessage = String(cString: taption_webm_decoder_last_error(decoder))
            try context.throwPendingError(
                codecResult: result,
                codecMessage: codecMessage,
                codecName: "libvpx"
            )
            return try await context.finish()
        } catch {
            context.cancel()
            throw error
        }
    }

    private static func evenSize(width: Int, height: Int) -> CGSize {
        CGSize(
            width: max(2, width - width % 2),
            height: max(2, height - height % 2)
        )
    }

    private static func mux(
        videoURL: URL,
        audioURL: URL,
        outputURL: URL,
        targetDuration: CMTime,
        isCancelled: @escaping @Sendable () -> Bool
    ) async throws {
        guard !Task.isCancelled, !isCancelled() else { throw CancellationError() }
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        guard let sourceVideoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let sourceAudioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw error(code: -4, message: "The decoded video or audio track is missing.")
        }
        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let resolvedTargetDuration = targetDuration.isNumeric
            && FrameTimeQuantizer.seconds(from: targetDuration) > 0
            ? targetDuration
            : CMTimeMaximum(videoDuration, audioDuration)
        let composition = AVMutableComposition()
        guard let videoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ),
              let audioTrack = composition.addMutableTrack(
                withMediaType: .audio,
                preferredTrackID: kCMPersistentTrackID_Invalid
              ) else {
            throw error(code: -5, message: "Failed to create the WebM compatibility composition.")
        }
        try videoTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: videoDuration),
            of: sourceVideoTrack,
            at: .zero
        )
        if abs(
            FrameTimeQuantizer.seconds(from: videoDuration)
                - FrameTimeQuantizer.seconds(from: resolvedTargetDuration)
        ) > 0.001 {
            videoTrack.scaleTimeRange(
                CMTimeRange(start: .zero, duration: videoDuration),
                toDuration: resolvedTargetDuration
            )
        }
        try audioTrack.insertTimeRange(
            CMTimeRange(
                start: .zero,
                duration: CMTimeMinimum(audioDuration, resolvedTargetDuration)
            ),
            of: sourceAudioTrack,
            at: .zero
        )

        let reader = try AVAssetReader(asset: composition)
        let videoOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: nil)
        let audioOutput = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
        )
        videoOutput.alwaysCopiesSampleData = false
        audioOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput), reader.canAdd(audioOutput) else {
            throw error(code: -6, message: "Failed to create the WebM compatibility reader outputs.")
        }
        reader.add(videoOutput)
        reader.add(audioOutput)

        let videoFormatHint = try await sourceVideoTrack.load(.formatDescriptions).first
        let audioFormatHint = try await sourceAudioTrack.load(.formatDescriptions).first
        let audioDescription = audioFormatHint.flatMap {
            CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee
        }
        let sampleRate = max(8_000, audioDescription?.mSampleRate ?? 48_000)
        let channelCount = max(1, min(2, Int(audioDescription?.mChannelsPerFrame ?? 2)))
        try? FileManager.default.removeItem(at: outputURL)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: videoFormatHint
        )
        videoInput.expectsMediaDataInRealTime = false
        let audioInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: channelCount,
                AVEncoderBitRateKey: channelCount == 1 ? 96_000 : 192_000
            ],
            sourceFormatHint: audioFormatHint
        )
        audioInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput), writer.canAdd(audioInput) else {
            throw error(code: -7, message: "Failed to create H.265/AAC writer inputs.")
        }
        writer.add(videoInput)
        writer.add(audioInput)
        guard writer.startWriting(), reader.startReading() else {
            throw writer.error ?? reader.error ?? error(code: -8, message: "Failed to start the H.265/AAC mux.")
        }
        writer.startSession(atSourceTime: .zero)
        do {
            async let videoSampleCount = copySamplesAndFinish(
                from: videoOutput,
                to: videoInput,
                isCancelled: isCancelled
            )
            async let audioSampleCount = copySamplesAndFinish(
                from: audioOutput,
                to: audioInput,
                isCancelled: isCancelled
            )
            _ = try await (videoSampleCount, audioSampleCount)
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        guard reader.status != .failed else {
            writer.cancelWriting()
            throw reader.error ?? error(code: -9, message: "The H.265/AAC compatibility reader failed.")
        }
        guard !Task.isCancelled, !isCancelled() else {
            reader.cancelReading()
            writer.cancelWriting()
            throw CancellationError()
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            throw writer.error ?? error(code: -10, message: "The H.265/AAC output was not finalized.")
        }
    }

    private static func copySamplesAndFinish(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput,
        isCancelled: @escaping @Sendable () -> Bool
    ) async throws -> Int {
        var sampleCount = 0
        var lastProgressUptime = ProcessInfo.processInfo.systemUptime
        while true {
            try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
            guard !isCancelled() else { throw CancellationError() }
            guard input.isReadyForMoreMediaData else {
                if ProcessInfo.processInfo.systemUptime - lastProgressUptime > 15 {
                    throw error(code: -13, message: "Timed out waiting for a compatibility writer input.")
                }
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard input.append(sample) else {
                throw error(code: -11, message: "Failed to append a compatibility sample.")
            }
            sampleCount += 1
            lastProgressUptime = ProcessInfo.processInfo.systemUptime
        }
        input.markAsFinished()
        guard sampleCount > 0 else {
            throw error(code: -12, message: "The compatibility track produced no samples.")
        }
        return sampleCount
    }

    fileprivate static func error(code: Int, message: String) -> NSError {
        NSError(
            domain: "TaptionWebMTranscoder",
            code: code,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }
}

private nonisolated final class WebMDecodeContext: @unchecked Sendable {
    private let videoWriter: SoftwareYUVHEVCFrameWriter
    private let audioFormat: AVAudioFormat?
    private var audioFile: AVAudioFile?
    private let progressHandler: @Sendable (Double) async -> Void
    private let isCancelled: @Sendable () -> Bool
    private let stateLock = NSLock()
    private var pendingError: Error?
    private var decodedAudioSampleCountStorage = 0
    private var lastReportedProgress = 0.0

    init(
        configuration: AV1HEVCFrameConfiguration,
        audioOutputURL: URL?,
        audioChannels: Int?,
        audioSampleRate: Int?,
        isCancelled: @escaping @Sendable () -> Bool,
        progressHandler: @escaping @Sendable (Double) async -> Void
    ) throws {
        videoWriter = try SoftwareYUVHEVCFrameWriter(configuration: configuration)
        self.isCancelled = isCancelled
        self.progressHandler = progressHandler
        if let audioOutputURL, let audioChannels, let audioSampleRate {
            guard let format = AVAudioFormat(
                commonFormat: .pcmFormatInt16,
                sampleRate: Double(audioSampleRate),
                channels: AVAudioChannelCount(audioChannels),
                interleaved: true
            ) else {
                throw WebMHEVCTranscodingService.error(code: -30, message: "Failed to create the Opus PCM format.")
            }
            audioFormat = format
            audioFile = try AVAudioFile(
                forWriting: audioOutputURL,
                settings: format.settings,
                commonFormat: .pcmFormatInt16,
                interleaved: true
            )
        } else {
            audioFormat = nil
            audioFile = nil
        }
    }

    func consume(picture: TaptionWebMPictureView) -> Int32 {
        consume(
            SoftwareYUVPictureView(
                width: Int(picture.width),
                height: Int(picture.height),
                bitDepth: Int(picture.bitDepth),
                layout: picture.layout,
                plane0: picture.planes.0,
                plane1: picture.planes.1,
                plane2: picture.planes.2,
                lumaStride: Int(picture.strides.0),
                chromaStride: Int(picture.strides.1),
                timestamp: picture.timestampNanoseconds,
                timestampTimescale: 1_000_000_000
            )
        )
    }

    func consume(picture: TaptionDav1dPictureView) -> Int32 {
        consume(
            SoftwareYUVPictureView(
                width: Int(picture.width),
                height: Int(picture.height),
                bitDepth: Int(picture.bitDepth),
                layout: picture.layout,
                plane0: picture.planes.0,
                plane1: picture.planes.1,
                plane2: picture.planes.2,
                lumaStride: Int(picture.strides.0),
                chromaStride: Int(picture.strides.1),
                timestamp: picture.timestamp,
                timestampTimescale: 1_000_000_000
            )
        )
    }

    private func consume(_ picture: SoftwareYUVPictureView) -> Int32 {
        guard !isCancelled() else { return webMDecodeCallbackFailure }
        let result = videoWriter.consume(picture)
        if result == 0 {
            let progress = min(videoWriter.progress * 0.75, 0.75)
            stateLock.lock()
            let shouldReport = progress - lastReportedProgress >= 0.01
            if shouldReport { lastReportedProgress = progress }
            stateLock.unlock()
            if shouldReport {
                Task { await progressHandler(progress) }
            }
        }
        return result
    }

    func consume(audio: TaptionWebMAudioView) -> Int32 {
        do {
            guard !isCancelled() else { throw CancellationError() }
            guard let audioFormat, let audioFile,
                  let samples = audio.interleavedSamples,
                  audio.frameCount > 0 else {
                return 0
            }
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: audioFormat,
                frameCapacity: AVAudioFrameCount(audio.frameCount)
            ) else {
                throw WebMHEVCTranscodingService.error(code: -31, message: "Failed to allocate an Opus PCM buffer.")
            }
            buffer.frameLength = AVAudioFrameCount(audio.frameCount)
            let buffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
            guard !buffers.isEmpty, let destination = buffers[0].mData else {
                throw WebMHEVCTranscodingService.error(code: -32, message: "Failed to access the Opus PCM buffer.")
            }
            let frameCount = Int(audio.frameCount)
            let channelCount = Int(audio.channelCount)
            let byteCount = frameCount * channelCount * MemoryLayout<Int16>.stride
            memcpy(destination, samples, byteCount)
            buffers[0].mDataByteSize = UInt32(byteCount)
            try audioFile.write(from: buffer)
            stateLock.lock()
            decodedAudioSampleCountStorage += frameCount
            stateLock.unlock()
            return 0
        } catch {
            stateLock.lock()
            if pendingError == nil { pendingError = error }
            stateLock.unlock()
            return webMDecodeCallbackFailure
        }
    }

    func throwPendingError(
        codecResult: Int32,
        codecMessage: String,
        codecName: String
    ) throws {
        stateLock.lock()
        let error = pendingError
        stateLock.unlock()
        if isCancelled() { throw CancellationError() }
        if let error { throw error }
        try videoWriter.throwPendingError(orCodecResult: 0, codecName: codecName)
        if codecResult < 0 {
            throw WebMHEVCTranscodingService.error(
                code: Int(codecResult),
                message: codecMessage.isEmpty
                    ? "\(codecName) could not decode the WebM video."
                    : codecMessage
            )
        }
    }

    func finish() async throws -> Int {
        guard !isCancelled() else { throw CancellationError() }
        try await videoWriter.finish()
        audioFile = nil
        let count = stateLock.withLock { decodedAudioSampleCountStorage }
        return count
    }

    func cancel() {
        videoWriter.cancel()
        audioFile = nil
    }

    var cancellationRequested: Bool {
        isCancelled()
    }
}

private nonisolated final class WebMAV1DecodeContext: @unchecked Sendable {
    private let base: WebMDecodeContext
    private let decoder: OpaquePointer

    init(
        configuration: AV1HEVCFrameConfiguration,
        audioOutputURL: URL?,
        audioChannels: Int?,
        audioSampleRate: Int?,
        isCancelled: @escaping @Sendable () -> Bool,
        progressHandler: @escaping @Sendable (Double) async -> Void
    ) throws {
        guard let decoder = taption_dav1d_decoder_create(2, 1) else {
            throw WebMHEVCTranscodingService.error(
                code: -40,
                message: "Failed to initialize dav1d for WebM AV1."
            )
        }
        self.decoder = decoder
        do {
            base = try WebMDecodeContext(
                configuration: configuration,
                audioOutputURL: audioOutputURL,
                audioChannels: audioChannels,
                audioSampleRate: audioSampleRate,
                isCancelled: isCancelled,
                progressHandler: progressHandler
            )
        } catch {
            taption_dav1d_decoder_destroy(decoder)
            throw error
        }
    }

    deinit {
        taption_dav1d_decoder_destroy(decoder)
    }

    func consume(packet: TaptionWebMAV1PacketView) -> Int32 {
        guard !base.cancellationRequested,
              let bytes = packet.bytes,
              packet.byteCount > 0 else {
            return webMDecodeCallbackFailure
        }
        let result = taption_dav1d_decoder_decode(
            decoder,
            bytes,
            packet.byteCount,
            packet.timestampNanoseconds,
            packet.durationNanoseconds,
            taptionWebMAV1PictureCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        return result < 0 ? result : 0
    }

    func consume(audio: TaptionWebMAudioView) -> Int32 {
        base.consume(audio: audio)
    }

    func consume(picture: TaptionDav1dPictureView) -> Int32 {
        base.consume(picture: picture)
    }

    func throwPendingError(codecResult: Int32, codecMessage: String) throws {
        try base.throwPendingError(
            codecResult: codecResult,
            codecMessage: codecMessage,
            codecName: "dav1d"
        )
    }

    func finish() async throws -> Int {
        guard !base.cancellationRequested else { throw CancellationError() }
        let drainResult = taption_dav1d_decoder_drain(
            decoder,
            taptionWebMAV1PictureCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        try base.throwPendingError(
            codecResult: drainResult,
            codecMessage: "",
            codecName: "dav1d"
        )
        return try await base.finish()
    }

    func cancel() {
        base.cancel()
    }
}
