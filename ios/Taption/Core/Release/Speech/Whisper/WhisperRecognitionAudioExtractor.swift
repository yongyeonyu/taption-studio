@preconcurrency import AVFoundation
import Foundation

nonisolated enum WhisperAudioPreprocessingMode: String, Codable, CaseIterable, Sendable {
    case filterOff = "filter_off"
    case denoiseOnly = "denoise_only"
    case clearVoiceOnly = "clear_voice_only"
    case denoisePlusClearVoice = "denoise_plus_clear_voice"

    var appliesDenoise: Bool {
        self == .denoiseOnly || self == .denoisePlusClearVoice
    }

    var appliesClearVoice: Bool {
        self == .clearVoiceOnly || self == .denoisePlusClearVoice
    }

    var appliesProcessing: Bool {
        appliesDenoise || appliesClearVoice
    }
}

nonisolated struct WhisperAudioPreprocessingSettings: Equatable, Codable, Sendable {
    let targetSpeechRMSDBFS: Double
    let maxGainDB: Double
    let peakCeilingDBFS: Double
    let noiseGateRMSRatio: Double
    let noiseGateMaximumAmplitude: Double
    let noiseGateAttenuation: Double

    static let conservative = WhisperAudioPreprocessingSettings(
        targetSpeechRMSDBFS: -21,
        maxGainDB: 9,
        peakCeilingDBFS: -1,
        noiseGateRMSRatio: 0.35,
        noiseGateMaximumAmplitude: 0.018,
        noiseGateAttenuation: 0.55
    )
}

nonisolated struct WhisperAudioPreprocessingPlan: Equatable, Sendable {
    let mode: WhisperAudioPreprocessingMode
    let outputSampleRate: Int
    let channelCount: Int
    let modifiesSourceMedia: Bool
    let modifiesPlaybackAudio: Bool
    let deletesTemporaryAudioOnClose: Bool
    let settings: WhisperAudioPreprocessingSettings
}

nonisolated enum WhisperAudioPreprocessor {
    static func plan(
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings = .conservative
    ) -> WhisperAudioPreprocessingPlan {
        WhisperAudioPreprocessingPlan(
            mode: mode,
            outputSampleRate: 16_000,
            channelCount: 1,
            modifiesSourceMedia: false,
            modifiesPlaybackAudio: false,
            deletesTemporaryAudioOnClose: true,
            settings: settings
        )
    }
}

nonisolated struct WhisperRecognitionAudioProcessingMetrics: Equatable, Codable, Sendable {
    let mode: WhisperAudioPreprocessingMode
    let denoiseApplied: Bool
    let clearVoiceApplied: Bool
    let inputRMSDBFS: Double
    let outputRMSDBFS: Double
    let inputPeakDBFS: Double
    let outputPeakDBFS: Double
    let targetSpeechRMSDBFS: Double
    let peakCeilingDBFS: Double
    let noiseGateThresholdDBFS: Double
    let appliedGainDB: Double
    let limiterGuardApplied: Bool
    let processedAudioChanged: Bool
}

nonisolated private struct WhisperRecognitionSampleMetrics: Equatable, Sendable {
    let rms: Double
    let peak: Double
    let sampleCount: Int
}

nonisolated struct WhisperRecognitionAudioExtractionRequest: Equatable, Sendable {
    let sourceMediaURL: URL
    let outputDirectory: URL
    let maximumDuration: TimeInterval?
    let startTime: TimeInterval
    let preprocessingMode: WhisperAudioPreprocessingMode
    let preprocessingSettings: WhisperAudioPreprocessingSettings

    init(
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval = 0,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        preprocessingSettings: WhisperAudioPreprocessingSettings = .conservative
    ) {
        self.sourceMediaURL = sourceMediaURL
        self.outputDirectory = outputDirectory
        self.maximumDuration = maximumDuration
        self.startTime = max(0, startTime)
        self.preprocessingMode = preprocessingMode
        self.preprocessingSettings = preprocessingSettings
    }
}

nonisolated struct WhisperRecognitionAudioAssetExtractionRequest: @unchecked Sendable {
    let sourceAsset: AVAsset
    let sourceMediaURL: URL
    let outputDirectory: URL
    let maximumDuration: TimeInterval?
    let startTime: TimeInterval
    let preprocessingMode: WhisperAudioPreprocessingMode
    let preprocessingSettings: WhisperAudioPreprocessingSettings

    init(
        sourceAsset: AVAsset,
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval = 0,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        preprocessingSettings: WhisperAudioPreprocessingSettings = .conservative
    ) {
        self.sourceAsset = sourceAsset
        self.sourceMediaURL = sourceMediaURL
        self.outputDirectory = outputDirectory
        self.maximumDuration = maximumDuration
        self.startTime = max(0, startTime)
        self.preprocessingMode = preprocessingMode
        self.preprocessingSettings = preprocessingSettings
    }
}

nonisolated struct WhisperRecognitionAudioExtractionResult: Equatable, Sendable {
    let sourceMediaURL: URL
    let rawAudioURL: URL
    let audioURL: URL
    let sourceStartTime: TimeInterval
    let requestedDuration: TimeInterval?
    let outputFileType: String
    let outputSampleRate: Int
    let channelCount: Int
    let preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics

    var temporaryAudioURLs: [URL] {
        if rawAudioURL == audioURL {
            return [audioURL]
        }
        return [rawAudioURL, audioURL]
    }
}

actor WhisperRecognitionMediaAudioExtractor {
    private static let audioProcessingChunkFrameCount: AVAudioFrameCount = 16_384

    func extractAudio(
        request: WhisperRecognitionAudioExtractionRequest
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try await extractAudio(
            asset: AVURLAsset(url: request.sourceMediaURL),
            sourceMediaURL: request.sourceMediaURL,
            outputDirectory: request.outputDirectory,
            maximumDuration: request.maximumDuration,
            startTime: request.startTime,
            preprocessingMode: request.preprocessingMode,
            preprocessingSettings: request.preprocessingSettings
        )
    }

    func extractAudio(
        request: WhisperRecognitionAudioAssetExtractionRequest
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try await extractAudio(
            asset: request.sourceAsset,
            sourceMediaURL: request.sourceMediaURL,
            outputDirectory: request.outputDirectory,
            maximumDuration: request.maximumDuration,
            startTime: request.startTime,
            preprocessingMode: request.preprocessingMode,
            preprocessingSettings: request.preprocessingSettings
        )
    }

    private func extractAudio(
        asset: AVAsset,
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval,
        preprocessingMode: WhisperAudioPreprocessingMode,
        preprocessingSettings: WhisperAudioPreprocessingSettings
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )
        let outputURL = outputDirectory.appendingPathComponent(
            "WhisperRecognition-\(UUID().uuidString).caf"
        )
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else {
            throw WhisperRecognitionAudioExtractionError.noAudioTrack
        }
        let reader = try AVAssetReader(asset: asset)
        if let maximumDuration {
            reader.timeRange = CMTimeRange(
                start: FrameTimeQuantizer.cmTime(seconds: startTime, preferredTimescale: 600),
                duration: FrameTimeQuantizer.cmTime(
                    seconds: maximumDuration,
                    preferredTimescale: 600
                )
            )
        } else if startTime > 0 {
            let duration = try await asset.load(.duration)
            reader.timeRange = CMTimeRange(
                start: FrameTimeQuantizer.cmTime(seconds: startTime, preferredTimescale: 600),
                end: duration
            )
        }
        let pcmSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let readerOutput = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: pcmSettings
        )
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        reader.add(readerOutput)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .caf)
        let writerInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: pcmSettings
        )
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writer.add(writerInput)

        guard writer.startWriting(), reader.startReading() else {
            reader.cancelReading()
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writer.startSession(atSourceTime: .zero)

        var didReadAllSamples = false
        while reader.status == .reading, !didReadAllSamples {
            if writerInput.isReadyForMoreMediaData {
                guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                    didReadAllSamples = true
                    break
                }
                guard writerInput.append(sampleBuffer) else {
                    reader.cancelReading()
                    throw WhisperRecognitionAudioExtractionError.exportFailed
                }
            } else {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }

        guard reader.status == .completed || reader.status == .reading else {
            writer.cancelWriting()
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writerInput.markAsFinished()
        guard await finishWriting(writer) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        let plan = WhisperAudioPreprocessor.plan(
            mode: preprocessingMode,
            settings: preprocessingSettings
        )
        let preprocessedAudio = try preprocessedAudio(
            rawAudioURL: outputURL,
            outputDirectory: outputDirectory,
            plan: plan
        )

        return WhisperRecognitionAudioExtractionResult(
            sourceMediaURL: sourceMediaURL,
            rawAudioURL: outputURL,
            audioURL: preprocessedAudio.audioURL,
            sourceStartTime: startTime,
            requestedDuration: maximumDuration,
            outputFileType: "caf",
            outputSampleRate: 16_000,
            channelCount: 1,
            preprocessingMetrics: preprocessedAudio.metrics
        )
    }

    private func finishWriting(_ writer: AVAssetWriter) async -> Bool {
        let writerBox = WhisperRecognitionAssetWriterBox(writer)
        return await withCheckedContinuation { continuation in
            writerBox.writer.finishWriting {
                continuation.resume(returning: writerBox.writer.status == .completed)
            }
        }
    }

    private func preprocessedAudio(
        rawAudioURL: URL,
        outputDirectory: URL,
        plan: WhisperAudioPreprocessingPlan
    ) throws -> (audioURL: URL, metrics: WhisperRecognitionAudioProcessingMetrics) {
        let inputMetrics = try measureSamples(at: rawAudioURL)
        let threshold = denoiseThreshold(for: inputMetrics.rms, settings: plan.settings)
        let clearVoiceGain = clearVoiceGain(
            inputRMS: inputMetrics.rms,
            inputPeak: inputMetrics.peak,
            mode: plan.mode,
            settings: plan.settings
        )
        let needsProcessedFile = plan.mode.appliesProcessing || clearVoiceGain != 1

        guard needsProcessedFile else {
            let metrics = audioProcessingMetrics(
                mode: plan.mode,
                settings: plan.settings,
                inputMetrics: inputMetrics,
                outputMetrics: inputMetrics,
                threshold: threshold,
                appliedGain: 1,
                processedAudioChanged: false
            )
            return (rawAudioURL, metrics)
        }

        let processedURL = outputDirectory.appendingPathComponent(
            "WhisperRecognitionProcessed-\(UUID().uuidString).caf"
        )
        if FileManager.default.fileExists(atPath: processedURL.path) {
            try FileManager.default.removeItem(at: processedURL)
        }

        let outputMetrics = try writeProcessedAudio(
            from: rawAudioURL,
            to: processedURL,
            mode: plan.mode,
            settings: plan.settings,
            denoiseThreshold: threshold,
            gain: clearVoiceGain
        )
        let metrics = audioProcessingMetrics(
            mode: plan.mode,
            settings: plan.settings,
            inputMetrics: inputMetrics,
            outputMetrics: outputMetrics,
            threshold: threshold,
            appliedGain: clearVoiceGain,
            processedAudioChanged: true
        )
        return (processedURL, metrics)
    }

    private func measureSamples(at url: URL) throws -> WhisperRecognitionSampleMetrics {
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }

        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while file.framePosition < file.length {
            let remaining = file.length - file.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            try file.read(into: buffer, frameCount: frameCount)
            accumulateSamples(
                in: buffer,
                sumSquares: &sumSquares,
                peak: &peak,
                sampleCount: &sampleCount
            )
        }
        return sampleMetrics(sumSquares: sumSquares, peak: peak, sampleCount: sampleCount)
    }

    private func writeProcessedAudio(
        from inputURL: URL,
        to outputURL: URL,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        denoiseThreshold: Double,
        gain: Double
    ) throws -> WhisperRecognitionSampleMetrics {
        let inputFile = try AVAudioFile(forReading: inputURL)
        let outputFile = try AVAudioFile(
            forWriting: outputURL,
            settings: recognitionPCMSettings(),
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: inputFile.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }

        let ceiling = amplitude(fromDBFS: settings.peakCeilingDBFS)
        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while inputFile.framePosition < inputFile.length {
            let remaining = inputFile.length - inputFile.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            try inputFile.read(into: buffer, frameCount: frameCount)
            processSamples(
                in: buffer,
                mode: mode,
                settings: settings,
                denoiseThreshold: denoiseThreshold,
                gain: gain,
                peakCeiling: ceiling
            )
            accumulateSamples(
                in: buffer,
                sumSquares: &sumSquares,
                peak: &peak,
                sampleCount: &sampleCount
            )
            try outputFile.write(from: buffer)
        }
        return sampleMetrics(sumSquares: sumSquares, peak: peak, sampleCount: sampleCount)
    }

    private func processSamples(
        in buffer: AVAudioPCMBuffer,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        denoiseThreshold: Double,
        gain: Double,
        peakCeiling: Double
    ) {
        guard let channelData = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        let frameLength = Int(buffer.frameLength)
        for channelIndex in 0..<channelCount {
            let samples = channelData[channelIndex]
            for frameIndex in 0..<frameLength {
                var sample = Double(samples[frameIndex])
                if mode.appliesDenoise, abs(sample) < denoiseThreshold {
                    sample *= settings.noiseGateAttenuation
                }
                sample *= gain
                sample = min(max(sample, -peakCeiling), peakCeiling)
                samples[frameIndex] = Float(sample)
            }
        }
    }

    private func accumulateSamples(
        in buffer: AVAudioPCMBuffer,
        sumSquares: inout Double,
        peak: inout Double,
        sampleCount: inout Int
    ) {
        guard let channelData = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        let frameLength = Int(buffer.frameLength)
        for channelIndex in 0..<channelCount {
            let samples = channelData[channelIndex]
            for frameIndex in 0..<frameLength {
                let sample = Double(samples[frameIndex])
                sumSquares += sample * sample
                peak = max(peak, abs(sample))
            }
        }
        sampleCount += frameLength * channelCount
    }

    private func sampleMetrics(
        sumSquares: Double,
        peak: Double,
        sampleCount: Int
    ) -> WhisperRecognitionSampleMetrics {
        guard sampleCount > 0 else {
            return WhisperRecognitionSampleMetrics(rms: 0, peak: 0, sampleCount: 0)
        }
        return WhisperRecognitionSampleMetrics(
            rms: sqrt(sumSquares / Double(sampleCount)),
            peak: peak,
            sampleCount: sampleCount
        )
    }

    private func clearVoiceGain(
        inputRMS: Double,
        inputPeak: Double,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings
    ) -> Double {
        guard mode.appliesProcessing else { return 1 }

        var gain = 1.0
        if mode.appliesClearVoice, inputRMS > 0 {
            let target = amplitude(fromDBFS: settings.targetSpeechRMSDBFS)
            let maxGain = amplitude(fromDBFS: settings.maxGainDB)
            gain = min(max(target / inputRMS, 1), maxGain)
        }
        let ceiling = amplitude(fromDBFS: settings.peakCeilingDBFS)
        if inputPeak > 0, inputPeak * gain > ceiling {
            gain = min(gain, ceiling / inputPeak)
        }
        return max(0, gain)
    }

    private func denoiseThreshold(
        for rms: Double,
        settings: WhisperAudioPreprocessingSettings
    ) -> Double {
        min(settings.noiseGateMaximumAmplitude, max(0.001, rms * settings.noiseGateRMSRatio))
    }

    private func audioProcessingMetrics(
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        inputMetrics: WhisperRecognitionSampleMetrics,
        outputMetrics: WhisperRecognitionSampleMetrics,
        threshold: Double,
        appliedGain: Double,
        processedAudioChanged: Bool
    ) -> WhisperRecognitionAudioProcessingMetrics {
        WhisperRecognitionAudioProcessingMetrics(
            mode: mode,
            denoiseApplied: mode.appliesDenoise,
            clearVoiceApplied: mode.appliesClearVoice,
            inputRMSDBFS: dbfs(from: inputMetrics.rms),
            outputRMSDBFS: dbfs(from: outputMetrics.rms),
            inputPeakDBFS: dbfs(from: inputMetrics.peak),
            outputPeakDBFS: dbfs(from: outputMetrics.peak),
            targetSpeechRMSDBFS: settings.targetSpeechRMSDBFS,
            peakCeilingDBFS: settings.peakCeilingDBFS,
            noiseGateThresholdDBFS: dbfs(from: threshold),
            appliedGainDB: dbfs(fromGain: appliedGain),
            limiterGuardApplied: appliedGain < 1 || outputMetrics.peak >= amplitude(fromDBFS: settings.peakCeilingDBFS),
            processedAudioChanged: processedAudioChanged
        )
    }

    private func amplitude(fromDBFS value: Double) -> Double {
        pow(10, value / 20)
    }

    private func dbfs(from amplitude: Double) -> Double {
        guard amplitude > 0 else { return -120 }
        return max(-120, 20 * log10(amplitude))
    }

    private func dbfs(fromGain gain: Double) -> Double {
        guard gain > 0 else { return -120 }
        return 20 * log10(gain)
    }

    private func recognitionPCMSettings() -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }
}

nonisolated private struct WhisperRecognitionAssetWriterBox: @unchecked Sendable {
    let writer: AVAssetWriter

    init(_ writer: AVAssetWriter) {
        self.writer = writer
    }
}

nonisolated enum WhisperRecognitionAudioExtractionError: Error, Equatable, Sendable {
    case noAudioTrack
    case exportFailed
    case exportCancelled
}
