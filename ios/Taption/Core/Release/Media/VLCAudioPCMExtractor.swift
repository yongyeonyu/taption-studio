import AVFAudio
import CLibVLC
import Darwin
import Foundation

struct VLCAudioPCMExtractionResult: Sendable {
    let outputURL: URL
    let sampleCount: Int
    let sampleRate: Int
    let channelCount: Int
}

struct VLCAudioPCMExtractionConfiguration: Sendable {
    let outputURL: URL
    let durationSeconds: Double
    let sampleRate: Int
    let channelCount: Int

    var resolvedSampleRate: Int { max(8_000, sampleRate) }
    var resolvedChannelCount: Int { max(1, min(2, channelCount)) }
    var expectedSampleCount: Int {
        max(1, Int((durationSeconds * Double(resolvedSampleRate)).rounded(.up)))
    }
}

enum VLCAudioPCMExtractor {
    static func extract(
        sourceURL: URL,
        outputURL: URL,
        durationSeconds: Double,
        sampleRate: Int,
        channelCount: Int
    ) async throws -> VLCAudioPCMExtractionResult {
        let extractionConfiguration = VLCAudioPCMExtractionConfiguration(
            outputURL: outputURL,
            durationSeconds: durationSeconds,
            sampleRate: sampleRate,
            channelCount: channelCount
        )
        let resolvedSampleRate = extractionConfiguration.resolvedSampleRate
        let resolvedChannelCount = extractionConfiguration.resolvedChannelCount
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: outputURL)

        let context = try VLCAudioPCMWriterContext(
            outputURL: outputURL,
            sampleRate: resolvedSampleRate,
            channelCount: resolvedChannelCount,
            expectedSampleCount: extractionConfiguration.expectedSampleCount
        )
        let opaque = Unmanaged.passRetained(context).toOpaque()
        let instance = try makeInstance()
        let media = try makeMedia(sourceURL: sourceURL)
        guard let player = libvlc_media_player_new_from_media(instance, media) else {
            libvlc_media_release(media)
            libvlc_release(instance)
            Unmanaged<VLCAudioPCMWriterContext>.fromOpaque(opaque).release()
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the libVLC audio decoder."]
            )
        }

        defer {
            context.requestCancellation()
            _ = libvlc_media_player_stop_async(player)
            waitForVLCQuiescence(player)
            libvlc_media_player_release(player)
            libvlc_media_release(media)
            libvlc_release(instance)
            Unmanaged<VLCAudioPCMWriterContext>.fromOpaque(opaque).release()
        }

        libvlc_audio_set_callbacks(
            player,
            taptionVLCAudioPlayCallback,
            nil,
            nil,
            taptionVLCAudioFlushCallback,
            taptionVLCAudioDrainCallback,
            opaque
        )
        "S16N".withCString {
            libvlc_audio_set_format(
                player,
                $0,
                UInt32(resolvedSampleRate),
                UInt32(resolvedChannelCount)
            )
        }

        guard libvlc_media_player_play(player) == 0 else {
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the libVLC audio decoder."]
            )
        }

        let started = ProcessInfo.processInfo.systemUptime
        let timeout = max(15, durationSeconds * 3 + 10)
        var lastSampleCount = 0
        var lastProgressUptime = started
        var stopRequested = false

        while true {
            try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
            if let error = context.snapshotError() {
                throw error
            }

            let sampleCount = context.sampleCount
            if sampleCount != lastSampleCount {
                lastSampleCount = sampleCount
                lastProgressUptime = ProcessInfo.processInfo.systemUptime
            }
            if context.didReachExpectedSampleCount, !stopRequested {
                stopRequested = true
                _ = libvlc_media_player_stop_async(player)
            }

            let state = libvlc_media_player_get_state(player)
            let idleSeconds = ProcessInfo.processInfo.systemUptime - lastProgressUptime
            if sampleCount > 0,
               (state == libvlc_Stopped || state == libvlc_Stopping || context.didDrain),
               idleSeconds > 0.25 {
                break
            }
            if state == libvlc_Error {
                throw NSError(
                    domain: "TaptionVLCAudioExtractor",
                    code: -3,
                    userInfo: [NSLocalizedDescriptionKey: "libVLC failed while decoding audio."]
                )
            }
            if ProcessInfo.processInfo.systemUptime - started > timeout {
                throw NSError(
                    domain: "TaptionVLCAudioExtractor",
                    code: -4,
                    userInfo: [NSLocalizedDescriptionKey: "Timed out while decoding audio with libVLC."]
                )
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        let sampleCount = try context.finish()
        guard sampleCount > 0,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -5,
                userInfo: [NSLocalizedDescriptionKey: "libVLC produced no audio samples."]
            )
        }
        return VLCAudioPCMExtractionResult(
            outputURL: outputURL,
            sampleCount: sampleCount,
            sampleRate: resolvedSampleRate,
            channelCount: resolvedChannelCount
        )
    }

    private static func makeInstance() throws -> OpaquePointer {
        let arguments = ["--no-video-title-show", "--no-snapshot-preview", "--avcodec-hw=none"]
        let cArguments = arguments.map { strdup($0) }
        defer { cArguments.forEach { free($0) } }
        let pointers = cArguments.map { UnsafePointer<CChar>($0) }
        guard let instance = pointers.withUnsafeBufferPointer({
            libvlc_new(Int32($0.count), $0.baseAddress)
        }) else {
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -6,
                userInfo: [NSLocalizedDescriptionKey: "Failed to initialize libVLC for audio decoding."]
            )
        }
        return instance
    }

    private static func makeMedia(sourceURL: URL) throws -> OpaquePointer {
        let media: OpaquePointer? = if sourceURL.isFileURL {
            sourceURL.path.withCString { libvlc_media_new_path($0) }
        } else {
            sourceURL.absoluteString.withCString { libvlc_media_new_location($0) }
        }
        guard let media else {
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -7,
                userInfo: [NSLocalizedDescriptionKey: "Failed to open the audio source in libVLC."]
            )
        }
        libvlc_media_add_option(media, ":no-video")
        libvlc_media_add_option(media, ":no-sub-autodetect-file")
        libvlc_media_add_option(media, ":no-audio-time-stretch")
        return media
    }

    private static func waitForVLCQuiescence(_ player: OpaquePointer) {
        let deadline = ProcessInfo.processInfo.systemUptime + 1.5
        while ProcessInfo.processInfo.systemUptime < deadline {
            let state = libvlc_media_player_get_state(player)
            if state == libvlc_Stopped || state == libvlc_Stopping || state == libvlc_Error {
                return
            }
            usleep(20_000)
        }
    }
}

final class VLCAudioPCMWriterContext: @unchecked Sendable {
    private let stateLock = NSLock()
    private let writerQueue = DispatchQueue(label: "com.taption.vlc.audio-pcm-writer")
    private let format: AVAudioFormat
    let channelCount: Int
    let sampleRate: Int
    private let expectedSampleCount: Int
    nonisolated(unsafe) private var audioFile: AVAudioFile?
    nonisolated(unsafe) private var sampleCountStorage = 0
    nonisolated(unsafe) private var pendingError: Error?
    nonisolated(unsafe) private var cancellationRequested = false
    nonisolated(unsafe) private var drained = false

    init(
        outputURL: URL,
        sampleRate: Int,
        channelCount: Int,
        expectedSampleCount: Int
    ) throws {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(sampleRate),
            channels: AVAudioChannelCount(channelCount),
            interleaved: true
        ) else {
            throw NSError(
                domain: "TaptionVLCAudioExtractor",
                code: -8,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the PCM audio format."]
            )
        }
        self.format = format
        self.channelCount = channelCount
        self.sampleRate = sampleRate
        self.expectedSampleCount = expectedSampleCount
        self.audioFile = try AVAudioFile(
            forWriting: outputURL,
            settings: format.settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
    }

    nonisolated var sampleCount: Int {
        stateLock.lock()
        defer { stateLock.unlock() }
        return sampleCountStorage
    }

    nonisolated var didReachExpectedSampleCount: Bool {
        sampleCount >= expectedSampleCount
    }

    nonisolated var didDrain: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return drained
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

    nonisolated func append(samples: UnsafeRawPointer, frameCount: UInt32) {
        writerQueue.sync {
            stateLock.lock()
            let remaining = expectedSampleCount - sampleCountStorage
            let shouldAbort = cancellationRequested || pendingError != nil || remaining <= 0
            stateLock.unlock()
            guard !shouldAbort else { return }

            let framesToWrite = min(Int(frameCount), remaining)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(framesToWrite)
            ) else { return }
            buffer.frameLength = AVAudioFrameCount(framesToWrite)
            guard let destination = buffer.mutableAudioBufferList.pointee.mBuffers.mData else {
                return
            }
            memcpy(
                destination,
                samples,
                framesToWrite * channelCount * MemoryLayout<Int16>.size
            )
            do {
                try audioFile?.write(from: buffer)
                stateLock.lock()
                sampleCountStorage += framesToWrite
                stateLock.unlock()
            } catch {
                stateLock.lock()
                pendingError = error
                stateLock.unlock()
            }
        }
    }

    nonisolated func markDrained() {
        stateLock.lock()
        drained = true
        stateLock.unlock()
    }

    nonisolated func finish() throws -> Int {
        try writerQueue.sync {
            stateLock.lock()
            let error = pendingError
            let count = sampleCountStorage
            stateLock.unlock()
            if let error { throw error }
            audioFile = nil
            return count
        }
    }
}

nonisolated private func taptionVLCAudioContext(
    from opaque: UnsafeMutableRawPointer?
) -> VLCAudioPCMWriterContext? {
    guard let opaque else { return nil }
    return Unmanaged<VLCAudioPCMWriterContext>.fromOpaque(opaque).takeUnretainedValue()
}

nonisolated func taptionVLCAudioPlayCallback(
    opaque: UnsafeMutableRawPointer?,
    samples: UnsafeRawPointer?,
    count: UInt32,
    pts _: Int64
) {
    guard let samples else { return }
    taptionVLCAudioContext(from: opaque)?.append(samples: samples, frameCount: count)
}

nonisolated func taptionVLCAudioFlushCallback(
    opaque _: UnsafeMutableRawPointer?,
    pts _: Int64
) {}

nonisolated func taptionVLCAudioDrainCallback(opaque: UnsafeMutableRawPointer?) {
    taptionVLCAudioContext(from: opaque)?.markDrained()
}
