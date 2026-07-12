import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation

struct WebMHEVCTranscodeResult: Sendable {
    let outputURL: URL
    let sourceInspection: MediaCompatibilityInspection
    let outputInspection: MediaCompatibilityInspection
    let decodedAudioSampleCount: Int
    let durationSeconds: Double
}

final class WebMHEVCTranscodingService {
    func transcode(
        sourceURL: URL,
        outputDirectory: URL,
        progressHandler: @escaping @Sendable (Double) async -> Void = { _ in }
    ) async throws -> WebMHEVCTranscodeResult {
        let started = ProcessInfo.processInfo.systemUptime
        let source = try await MediaCompatibilityInspector.inspect(url: sourceURL)
        guard source.codec == .vp8 || source.codec == .vp9 else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "The source is not VP8 or VP9 WebM media."]
            )
        }
        guard source.hasAudio,
              let sampleRate = source.audioSampleRate,
              let channelCount = source.audioChannels else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "The WebM source does not contain usable audio."]
            )
        }

        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let token = UUID().uuidString
        let videoOnlyURL = outputDirectory.appendingPathComponent("webm-video-\(token).mp4")
        let decodedAudioURL = outputDirectory.appendingPathComponent("webm-audio-\(token).caf")
        let outputURL = outputDirectory.appendingPathComponent("webm-hevc-\(token).mov")
        defer {
            try? FileManager.default.removeItem(at: videoOnlyURL)
            try? FileManager.default.removeItem(at: decodedAudioURL)
        }
        do {
            let fps = FrameClockSync.normalizeFPS(source.framesPerSecond)
            let duration = CMTime(seconds: source.durationSeconds, preferredTimescale: 60_000)
            let frameDuration = CMTime(seconds: 1.0 / fps, preferredTimescale: 600)
            let targetSize = Self.evenSize(width: source.width, height: source.height)
            let configuration = AV1HEVCVLCConfiguration(
                targetSize: targetSize,
                frameDuration: frameDuration,
                fps: fps,
                expectedFrameCount: max(
                    1,
                    FrameClockSync.frameCount(duration: source.durationSeconds, fps: fps)
                ),
                duration: duration,
                includesAudio: false,
                videoOnlyOutputURL: videoOnlyURL,
                outputURL: videoOnlyURL,
                outputFileType: .mp4
            )

            let audioResult = try await AV1VLCVideoOnlyHEVCTranscoder.transcodeWithAudio(
                sourceURL: sourceURL,
                configuration: configuration,
                audioConfiguration: VLCAudioPCMExtractionConfiguration(
                    outputURL: decodedAudioURL,
                    durationSeconds: source.durationSeconds,
                    sampleRate: sampleRate,
                    channelCount: channelCount
                )
            ) { progress in
                await progressHandler(min(max(progress, 0), 1) * 0.75)
            }
            let videoDecodeDuration = try await AVURLAsset(url: videoOnlyURL).load(.duration).seconds
            let audioDecodeDuration = try await AVURLAsset(url: decodedAudioURL).load(.duration).seconds
            AutomationLogger.shared.log(
                "webm_transcode_decode_inspected",
                fields: [
                    "decoded_video_duration_sec": .double(videoDecodeDuration),
                    "decoded_audio_duration_sec": .double(audioDecodeDuration),
                    "decoded_audio_sample_count": .int(audioResult.sampleCount),
                    "expected_audio_sample_count": .int(
                        Int((source.durationSeconds * Double(sampleRate)).rounded(.up))
                    )
                ]
            )
            await progressHandler(0.8)

            try await Self.mux(
                videoURL: videoOnlyURL,
                audioURL: decodedAudioURL,
                outputURL: outputURL,
                targetDuration: duration
            )
            await progressHandler(0.95)
            let output = try await MediaCompatibilityInspector.inspect(url: outputURL)
            AutomationLogger.shared.log(
                "webm_transcode_output_inspected",
                fields: [
                    "source_codec": .string(source.codec.rawValue),
                    "output_codec": .string(output.codec.rawValue),
                    "output_fourcc": .string(output.codecFourCC),
                    "output_has_audio": .bool(output.hasAudio),
                    "output_audio_channels": .int(output.audioChannels ?? 0),
                    "output_audio_sample_rate": .int(output.audioSampleRate ?? 0),
                    "source_width": .int(source.width),
                    "source_height": .int(source.height),
                    "output_width": .int(output.width),
                    "output_height": .int(output.height),
                    "source_duration_sec": .double(source.durationSeconds),
                    "output_duration_sec": .double(output.durationSeconds),
                    "output_file_size_bytes": .int(
                        (try? outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
                    )
                ]
            )
            guard output.codec == .hevc,
                  output.hasAudio,
                  output.width == source.width,
                  output.height == source.height,
                  abs(output.durationSeconds - source.durationSeconds) <= 0.15 else {
                throw NSError(
                    domain: "TaptionWebMTranscoder",
                    code: -3,
                    userInfo: [
                        NSLocalizedDescriptionKey: "The HEVC output contract was not satisfied.",
                        "output_codec": output.codec.rawValue,
                        "output_has_audio": output.hasAudio,
                        "output_width": output.width,
                        "output_height": output.height,
                        "output_duration_seconds": output.durationSeconds,
                        "source_duration_seconds": source.durationSeconds
                    ]
                )
            }
            await progressHandler(1)
            return WebMHEVCTranscodeResult(
                outputURL: outputURL,
                sourceInspection: source,
                outputInspection: output,
                decodedAudioSampleCount: audioResult.sampleCount,
                durationSeconds: ProcessInfo.processInfo.systemUptime - started
            )
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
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
        targetDuration: CMTime
    ) async throws {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        guard let sourceVideoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let sourceAudioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -4,
                userInfo: [NSLocalizedDescriptionKey: "The decoded video or audio track is missing."]
            )
        }
        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let resolvedTargetDuration = targetDuration.isNumeric && targetDuration.seconds > 0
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
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -5,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the compatibility composition."]
            )
        }
        try videoTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: videoDuration),
            of: sourceVideoTrack,
            at: .zero
        )
        if abs(videoDuration.seconds - resolvedTargetDuration.seconds) > 0.001 {
            videoTrack.scaleTimeRange(
                CMTimeRange(start: .zero, duration: videoDuration),
                toDuration: resolvedTargetDuration
            )
        }
        videoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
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
        videoOutput.alwaysCopiesSampleData = false
        let audioOutput = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
        )
        audioOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput), reader.canAdd(audioOutput) else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -6,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create the compatibility reader outputs."]
            )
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
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: nil,
            sourceFormatHint: videoFormatHint
        )
        videoInput.expectsMediaDataInRealTime = false
        videoInput.transform = try await sourceVideoTrack.load(.preferredTransform)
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
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -7,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create HEVC/AAC writer inputs."]
            )
        }
        writer.add(videoInput)
        writer.add(audioInput)
        guard writer.startWriting(), reader.startReading() else {
            throw writer.error ?? reader.error ?? NSError(
                domain: "TaptionWebMTranscoder",
                code: -8,
                userInfo: [NSLocalizedDescriptionKey: "Failed to start the HEVC/AAC mux."]
            )
        }
        writer.startSession(atSourceTime: .zero)
        do {
            async let videoSampleCount = copySamplesAndFinish(
                from: videoOutput,
                to: videoInput
            )
            async let audioSampleCount = copySamplesAndFinish(
                from: audioOutput,
                to: audioInput
            )
            _ = try await (videoSampleCount, audioSampleCount)
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        if reader.status == .failed {
            writer.cancelWriting()
            throw reader.error ?? NSError(
                domain: "TaptionWebMTranscoder",
                code: -9,
                userInfo: [NSLocalizedDescriptionKey: "The compatibility reader failed."]
            )
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            throw writer.error ?? NSError(
                domain: "TaptionWebMTranscoder",
                code: -10,
                userInfo: [NSLocalizedDescriptionKey: "The HEVC/AAC output was not finalized."]
            )
        }
    }

    private static func copySamplesAndFinish(
        from output: AVAssetReaderTrackOutput,
        to input: AVAssetWriterInput
    ) async throws -> Int {
        var sampleCount = 0
        var lastProgressUptime = ProcessInfo.processInfo.systemUptime
        while true {
            try AV1ReaderWriterHEVCTranscoder.throwIfCancelled()
            guard input.isReadyForMoreMediaData else {
                if ProcessInfo.processInfo.systemUptime - lastProgressUptime > 15 {
                    throw NSError(
                        domain: "TaptionWebMTranscoder",
                        code: -13,
                        userInfo: [NSLocalizedDescriptionKey: "Timed out waiting for a compatibility writer input."]
                    )
                }
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard input.append(sample) else {
                throw NSError(
                    domain: "TaptionWebMTranscoder",
                    code: -11,
                    userInfo: [NSLocalizedDescriptionKey: "Failed to append a compatibility sample."]
                )
            }
            sampleCount += 1
            lastProgressUptime = ProcessInfo.processInfo.systemUptime
        }
        input.markAsFinished()
        guard sampleCount > 0 else {
            throw NSError(
                domain: "TaptionWebMTranscoder",
                code: -12,
                userInfo: [NSLocalizedDescriptionKey: "The compatibility track produced no samples."]
            )
        }
        return sampleCount
    }
}
