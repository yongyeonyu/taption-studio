import CLibVLC
import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Darwin
import Foundation

private final class AV1SendablePixelBufferBox: @unchecked Sendable {
    let pixelBuffer: CVPixelBuffer

    init(_ pixelBuffer: CVPixelBuffer) {
        self.pixelBuffer = pixelBuffer
    }
}

enum AV1VLCVideoOnlyHEVCTranscoder {
    static func transcode(
        sourceURL: URL,
        configuration: AV1HEVCVLCConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws {
        _ = try await transcodeInternal(
            sourceURL: sourceURL,
            configuration: configuration,
            audioConfiguration: nil,
            progressHandler: progressHandler
        )
    }

    static func transcodeWithAudio(
        sourceURL: URL,
        configuration: AV1HEVCVLCConfiguration,
        audioConfiguration: VLCAudioPCMExtractionConfiguration,
        progressHandler: @escaping (Double) async -> Void
    ) async throws -> VLCAudioPCMExtractionResult {
        guard let result = try await transcodeInternal(
            sourceURL: sourceURL,
            configuration: configuration,
            audioConfiguration: audioConfiguration,
            progressHandler: progressHandler
        ) else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -68,
                userInfo: [NSLocalizedDescriptionKey: "The combined libVLC decoder produced no audio result."]
            )
        }
        return result
    }

    private static func transcodeInternal(
        sourceURL: URL,
        configuration: AV1HEVCVLCConfiguration,
        audioConfiguration: VLCAudioPCMExtractionConfiguration?,
        progressHandler: @escaping (Double) async -> Void
    ) async throws -> VLCAudioPCMExtractionResult? {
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
                code: -60,
                userInfo: [NSLocalizedDescriptionKey: "Failed to add the libVLC H.265 video input."]
            )
        }
        writer.add(videoInput)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -61,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the libVLC H.265 writer."]
            )
        }
        writer.startSession(atSourceTime: .zero)

        let context = AV1VLCFrameWriterContext(
            writer: writer,
            videoInput: videoInput,
            adaptor: adaptor,
            targetSize: configuration.targetSize,
            frameDuration: configuration.frameDuration,
            expectedFrameCount: configuration.expectedFrameCount,
            progressHandler: progressHandler
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let audioContext: VLCAudioPCMWriterContext? = try audioConfiguration.map { configuration in
            try FileManager.default.createDirectory(
                at: configuration.outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? FileManager.default.removeItem(at: configuration.outputURL)
            return try VLCAudioPCMWriterContext(
                outputURL: configuration.outputURL,
                sampleRate: configuration.resolvedSampleRate,
                channelCount: configuration.resolvedChannelCount,
                expectedSampleCount: configuration.expectedSampleCount
            )
        }
        let audioOpaque = audioContext.map { Unmanaged.passRetained($0).toOpaque() }
        let instance = try makeInstance()
        let media = try makeMedia(sourceURL: sourceURL, includesAudio: audioContext != nil)
        guard let player = libvlc_media_player_new_from_media(instance, media) else {
            libvlc_media_release(media)
            libvlc_release(instance)
            if let audioOpaque {
                Unmanaged<VLCAudioPCMWriterContext>.fromOpaque(audioOpaque).release()
            }
            Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).release()
            throw NSError(
                domain: "AV1Transcoder",
                code: -62,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the libVLC AV1 player."]
            )
        }

        defer {
            context.requestCancellation()
            audioContext?.requestCancellation()
            _ = libvlc_media_player_stop_async(player)
            waitForVLCQuiescence(player)
            libvlc_video_set_callbacks(player, nil, nil, nil, nil)
            context.clearDecodePool()
            libvlc_media_player_release(player)
            libvlc_media_release(media)
            libvlc_release(instance)
            if let audioOpaque {
                Unmanaged<VLCAudioPCMWriterContext>.fromOpaque(audioOpaque).release()
            }
            Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).release()
        }

        libvlc_video_set_callbacks(
            player,
            av1VLCLockCallback,
            av1VLCUnlockCallback,
            av1VLCDisplayCallback,
            opaque
        )
        libvlc_video_set_format_callbacks(
            player,
            av1VLCFormatCallback,
            av1VLCCleanupCallback
        )
        if let audioContext, let audioOpaque {
            libvlc_audio_set_callbacks(
                player,
                taptionVLCAudioPlayCallback,
                nil,
                nil,
                taptionVLCAudioFlushCallback,
                taptionVLCAudioDrainCallback,
                audioOpaque
            )
            "S16N".withCString {
                libvlc_audio_set_format(
                    player,
                    $0,
                    UInt32(audioContext.sampleRate),
                    UInt32(audioContext.channelCount)
                )
            }
        }

        guard libvlc_media_player_play(player) == 0 else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -64,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the libVLC AV1 decoder."]
            )
        }

        let startUptime = ProcessInfo.processInfo.systemUptime
        var stopRequested = false
        var sawAnyFrame = false
        var lastObservedFrameCount = 0
        var lastObservedAudioSampleCount = 0
        var lastFrameProgressUptime = startUptime
        var lastMediaProgressUptime = startUptime
        var lastLoggedFrameCount = 0
        var didLogStallState = false

        while true {
            try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()

            if let error = context.snapshotError() {
                throw error
            }
            if let error = audioContext?.snapshotError() {
                throw error
            }

            let frameCount = context.currentFrameCount
            if frameCount > 0 {
                sawAnyFrame = true
            }
            if frameCount != lastObservedFrameCount {
                lastObservedFrameCount = frameCount
                lastFrameProgressUptime = ProcessInfo.processInfo.systemUptime
                lastMediaProgressUptime = lastFrameProgressUptime
                didLogStallState = false
            }
            let audioSampleCount = audioContext?.sampleCount ?? 0
            if audioSampleCount != lastObservedAudioSampleCount {
                lastObservedAudioSampleCount = audioSampleCount
                lastMediaProgressUptime = ProcessInfo.processInfo.systemUptime
            }
            if frameCount >= lastLoggedFrameCount + 180 {
                lastLoggedFrameCount = frameCount
                AutomationLogger.shared.log(
                    "av1_transcode_vlc_progress",
                    fields: [
                        "frame_count": .int(frameCount),
                        "expected_frame_count": .int(configuration.expectedFrameCount)
                    ]
                )
            }

            let audioIsComplete = audioContext == nil
                || audioContext?.didReachExpectedSampleCount == true
            if context.didReachExpectedFrameCount,
               audioIsComplete,
               !stopRequested {
                stopRequested = true
                _ = libvlc_media_player_stop_async(player)
            }

            let state = libvlc_media_player_get_state(player)
            let hasVout = libvlc_media_player_has_vout(player) > 0
            if sawAnyFrame {
                let playbackPosition = libvlc_media_player_get_position(player)
                let playbackTimeMilliseconds = libvlc_media_player_get_time(player)
                let playbackTimeSeconds = playbackTimeMilliseconds > 0
                    ? Double(playbackTimeMilliseconds) / 1000.0
                    : 0
                let idleDuration = ProcessInfo.processInfo.systemUptime - lastFrameProgressUptime
                let mediaIdleDuration = ProcessInfo.processInfo.systemUptime - lastMediaProgressUptime
                if (state == libvlc_Stopped || state == libvlc_Stopping),
                   mediaIdleDuration > max(0.5, configuration.frameDuration.seconds * 6) {
                    break
                }
                if stopRequested,
                   mediaIdleDuration > max(1.0, configuration.frameDuration.seconds * 12) {
                    break
                }
                let isNearPlaybackEnd = playbackPosition >= 0.995
                    || playbackTimeSeconds >= max(configuration.duration.seconds - 0.25, 0)
                if idleDuration > max(0.75, configuration.frameDuration.seconds * 10),
                   !didLogStallState {
                    didLogStallState = true
                    AutomationLogger.shared.log(
                        "av1_transcode_vlc_stall",
                        fields: [
                            "frame_count": .int(frameCount),
                            "expected_frame_count": .int(configuration.expectedFrameCount),
                            "state_raw": .int(Int(state.rawValue)),
                            "has_vout": .bool(hasVout),
                            "playback_position": .double(playbackPosition),
                            "playback_time_seconds": .double(playbackTimeSeconds),
                            "stop_requested": .bool(stopRequested)
                        ]
                    )
                }
                if isNearPlaybackEnd,
                   (audioContext == nil || audioContext?.didDrain == true),
                   mediaIdleDuration > max(0.5, configuration.frameDuration.seconds * 6) {
                    break
                }
            }

            if state == libvlc_Error {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -65,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC failed while decoding the AV1 source."]
                )
            }

            if !sawAnyFrame,
               ProcessInfo.processInfo.systemUptime - startUptime > 12 {
                throw NSError(
                    domain: "AV1Transcoder",
                    code: -66,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC did not produce any AV1 video frames."]
                )
            }

            try await Task.sleep(nanoseconds: 50_000_000)
        }

        if let error = context.snapshotError() {
            throw error
        }
        try await context.finishWriting()
        guard let audioContext, let audioConfiguration else {
            return nil
        }
        let sampleCount = try audioContext.finish()
        return VLCAudioPCMExtractionResult(
            outputURL: audioConfiguration.outputURL,
            sampleCount: sampleCount,
            sampleRate: audioConfiguration.resolvedSampleRate,
            channelCount: audioConfiguration.resolvedChannelCount
        )
    }

    private static func makeInstance() throws -> OpaquePointer {
        let arguments = [
            "--no-video-title-show",
            "--no-snapshot-preview",
            "--avcodec-hw=none"
        ]
        let cArguments = arguments.map { strdup($0) }
        defer {
            for pointer in cArguments {
                free(pointer)
            }
        }

        let opaqueArguments = cArguments.map { UnsafePointer<CChar>($0) }
        let instance = opaqueArguments.withUnsafeBufferPointer { buffer -> OpaquePointer? in
            libvlc_new(Int32(buffer.count), buffer.baseAddress)
        }
        guard let instance else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -66,
                userInfo: [NSLocalizedDescriptionKey: "Failed to initialize the libVLC software decoder."]
            )
        }
        return instance
    }

    private static func makeMedia(sourceURL: URL, includesAudio: Bool) throws -> OpaquePointer {
        let media: OpaquePointer? = if sourceURL.isFileURL {
            sourceURL.path.withCString { libvlc_media_new_path($0) }
        } else {
            sourceURL.absoluteString.withCString { libvlc_media_new_location($0) }
        }

        guard let media else {
            throw NSError(
                domain: "AV1Transcoder",
                code: -67,
                userInfo: [NSLocalizedDescriptionKey: "Failed to open the AV1 source in libVLC."]
            )
        }

        if !includesAudio {
            libvlc_media_add_option(media, ":no-audio")
        }
        libvlc_media_add_option(media, ":no-sub-autodetect-file")
        libvlc_media_add_option(media, ":no-snapshot-preview")
        libvlc_media_add_option(media, ":avcodec-hw=none")
        libvlc_media_add_option(media, ":no-drop-late-frames")
        libvlc_media_add_option(media, ":no-skip-frames")
        return media
    }

    private static func waitForVLCQuiescence(_ player: OpaquePointer) {
        let deadline = ProcessInfo.processInfo.systemUptime + 1.5
        while ProcessInfo.processInfo.systemUptime < deadline {
            let state = libvlc_media_player_get_state(player)
            if (state == libvlc_Stopped || state == libvlc_Stopping || state == libvlc_Error),
               libvlc_media_player_has_vout(player) == 0 {
                return
            }
            usleep(20_000)
        }
    }
}

private final class AV1VLCFrameWriterContext: @unchecked Sendable {
    nonisolated(unsafe) private let writer: AVAssetWriter
    nonisolated(unsafe) private let videoInput: AVAssetWriterInput
    nonisolated(unsafe) private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let targetSize: CGSize
    private let frameDuration: CMTime
    private let expectedFrameCount: Int
    private let progressFrameInterval: Int
    nonisolated(unsafe) private let progressHandler: (Double) async -> Void
    private let stateLock = NSLock()
    private let writerQueue = DispatchQueue(label: "com.taption.av1.vlc.writer")
    private let pendingFrameSlots = DispatchSemaphore(value: 8)

    nonisolated(unsafe) private var decodePool: CVPixelBufferPool?
    nonisolated(unsafe) private var currentFrameCountStorage = 0
    nonisolated(unsafe) private var lastProgressFrameStorage = 0
    nonisolated(unsafe) private var didWriteAnyFrame = false
    nonisolated(unsafe) private var pendingError: Error?
    nonisolated(unsafe) private var cancellationRequested = false

    init(
        writer: AVAssetWriter,
        videoInput: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        targetSize: CGSize,
        frameDuration: CMTime,
        expectedFrameCount: Int,
        progressHandler: @escaping (Double) async -> Void
    ) {
        self.writer = writer
        self.videoInput = videoInput
        self.adaptor = adaptor
        self.targetSize = targetSize
        self.frameDuration = frameDuration
        self.expectedFrameCount = expectedFrameCount
        self.progressFrameInterval = max(1, expectedFrameCount / 100)
        self.progressHandler = progressHandler
    }

    nonisolated var currentFrameCount: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return currentFrameCountStorage
    }

    nonisolated var didReachExpectedFrameCount: Bool {
        currentFrameCount >= expectedFrameCount
    }

    nonisolated func snapshotError() -> Error? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return pendingError
    }

    nonisolated func requestCancellation() {
        stateLock.lock()
        cancellationRequested = true
        stateLock.unlock()
    }

    nonisolated func clearDecodePool() {
        stateLock.lock()
        decodePool = nil
        stateLock.unlock()
    }

    nonisolated func prepareDecodePoolFormat() -> (width: UInt32, height: UInt32, pitch: UInt32)? {
        let width = Int(max(targetSize.width.rounded(), 2))
        let height = Int(max(targetSize.height.rounded(), 2))

        let pool: CVPixelBufferPool? = {
            stateLock.lock()
            defer { stateLock.unlock() }
            if let decodePool {
                return decodePool
            }
            let poolAttributes: [String: Any] = [
                kCVPixelBufferPoolMinimumBufferCountKey as String: 6
            ]
            let pixelBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
            ]

            var newPool: CVPixelBufferPool?
            let status = CVPixelBufferPoolCreate(
                kCFAllocatorDefault,
                poolAttributes as CFDictionary,
                pixelBufferAttributes as CFDictionary,
                &newPool
            )
            guard status == kCVReturnSuccess else {
                return nil
            }
            decodePool = newPool
            return newPool
        }()

        guard let pool else { return nil }
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
              let pixelBuffer else {
            return nil
        }
        let pitch = UInt32(CVPixelBufferGetBytesPerRow(pixelBuffer))
        return (width: UInt32(width), height: UInt32(height), pitch: pitch)
    }

    nonisolated func makeDecodePixelBuffer() -> CVPixelBuffer? {
        stateLock.lock()
        let pool = decodePool
        stateLock.unlock()
        guard let pool else { return nil }

        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess else {
            return nil
        }
        return pixelBuffer
    }

    nonisolated func appendDecodedPixelBuffer(_ pixelBuffer: CVPixelBuffer) {
        while pendingFrameSlots.wait(timeout: .now() + .milliseconds(50)) != .success {
            stateLock.lock()
            let shouldAbort = cancellationRequested || pendingError != nil
            stateLock.unlock()
            if shouldAbort { return }
        }
        let pixelBufferBox = AV1SendablePixelBufferBox(pixelBuffer)
        writerQueue.async { [self, pixelBufferBox] in
            defer { pendingFrameSlots.signal() }
            stateLock.lock()
            let shouldAbort = cancellationRequested || pendingError != nil || currentFrameCountStorage >= expectedFrameCount
            stateLock.unlock()
            guard !shouldAbort else { return }

            while !videoInput.isReadyForMoreMediaData {
                stateLock.lock()
                let cancelled = cancellationRequested || pendingError != nil
                stateLock.unlock()
                if cancelled {
                    return
                }
                usleep(2_000)
            }

            stateLock.lock()
            let frameIndex = currentFrameCountStorage
            stateLock.unlock()

            let presentationTime = CMTimeMultiply(frameDuration, multiplier: Int32(clamping: frameIndex))
            guard adaptor.append(pixelBuffer, withPresentationTime: presentationTime) else {
                let error = writer.error ?? NSError(
                    domain: "AV1Transcoder",
                    code: -68,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append a libVLC-decoded AV1 frame to the H.265 writer."]
                )
                stateLock.lock()
                pendingError = error
                stateLock.unlock()
                return
            }

            stateLock.lock()
            currentFrameCountStorage += 1
            didWriteAnyFrame = true
            let currentFrameCount = currentFrameCountStorage
            let shouldReportProgress = currentFrameCount >= expectedFrameCount
                || currentFrameCount - lastProgressFrameStorage >= progressFrameInterval
            if shouldReportProgress {
                lastProgressFrameStorage = currentFrameCount
            }
            let progress = shouldReportProgress
                ? Double(currentFrameCount) / Double(max(expectedFrameCount, 1))
                : nil
            stateLock.unlock()
            if let progress {
                Task {
                    await progressHandler(min(max(progress, 0), 1))
                }
            }
        }
    }

    nonisolated func finishWriting() async throws {
        let finishError: Error? = writerQueue.sync {
            stateLock.lock()
            let pending = pendingError
            let wroteAnyFrame = didWriteAnyFrame
            stateLock.unlock()

            if let pending {
                return pending
            }
            guard wroteAnyFrame else {
                return NSError(
                    domain: "AV1Transcoder",
                    code: -69,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC did not produce any AV1 frames for H.265 conversion."]
                )
            }
            videoInput.markAsFinished()
            return nil
        }

        if let finishError {
            writer.cancelWriting()
            throw finishError
        }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting {
                continuation.resume()
            }
        }

        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: writer.outputURL.path) else {
            throw writer.error ?? NSError(
                domain: "AV1Transcoder",
                code: -70,
                userInfo: [NSLocalizedDescriptionKey: "libVLC H.265 output file was not finalized."]
            )
        }
    }
}

nonisolated private func av1VLCFrameWriterContext(
    from opaque: UnsafeMutableRawPointer?
) -> AV1VLCFrameWriterContext? {
    guard let opaque else { return nil }
    return Unmanaged<AV1VLCFrameWriterContext>.fromOpaque(opaque).takeUnretainedValue()
}

nonisolated func av1VLCFormatCallback(
    opaque: UnsafeMutablePointer<UnsafeMutableRawPointer?>?,
    chroma: UnsafeMutablePointer<CChar>?,
    width: UnsafeMutablePointer<UInt32>?,
    height: UnsafeMutablePointer<UInt32>?,
    pitches: UnsafeMutablePointer<UInt32>?,
    lines: UnsafeMutablePointer<UInt32>?
) -> UInt32 {
    guard let opaque,
          let contextOpaque = opaque.pointee,
          let context = av1VLCFrameWriterContext(from: contextOpaque),
          let chroma,
          let width,
          let height,
          let pitches,
          let lines,
          let format = context.prepareDecodePoolFormat() else {
        return 0
    }

    width.pointee = format.width
    height.pointee = format.height
    pitches.pointee = format.pitch
    lines.pointee = format.height

    let bgra: (CChar, CChar, CChar, CChar) = (0x42, 0x47, 0x52, 0x41)
    chroma[0] = bgra.0
    chroma[1] = bgra.1
    chroma[2] = bgra.2
    chroma[3] = bgra.3
    return 6
}

nonisolated func av1VLCCleanupCallback(opaque: UnsafeMutableRawPointer?) {
    av1VLCFrameWriterContext(from: opaque)?.clearDecodePool()
}

nonisolated func av1VLCLockCallback(
    opaque: UnsafeMutableRawPointer?,
    planes: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
) -> UnsafeMutableRawPointer? {
    guard let context = av1VLCFrameWriterContext(from: opaque),
          let planes,
          let pixelBuffer = context.makeDecodePixelBuffer() else {
        return nil
    }

    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    planes[0] = CVPixelBufferGetBaseAddress(pixelBuffer)
    return Unmanaged.passRetained(pixelBuffer as AnyObject).toOpaque()
}

nonisolated func av1VLCUnlockCallback(
    opaque _: UnsafeMutableRawPointer?,
    picture: UnsafeMutableRawPointer?,
    planes _: UnsafePointer<UnsafeMutableRawPointer?>?
) {
    guard let picture else { return }
    let pixelBuffer = Unmanaged<AnyObject>.fromOpaque(picture).takeUnretainedValue() as! CVPixelBuffer
    CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
}

nonisolated func av1VLCDisplayCallback(
    opaque: UnsafeMutableRawPointer?,
    picture: UnsafeMutableRawPointer?
) {
    guard let picture,
          let context = av1VLCFrameWriterContext(from: opaque) else {
        return
    }
    let pixelBuffer = Unmanaged<AnyObject>.fromOpaque(picture).takeRetainedValue() as! CVPixelBuffer
    context.appendDecodedPixelBuffer(pixelBuffer)
}
