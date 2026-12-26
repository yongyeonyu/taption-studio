@preconcurrency import AVFoundation
import Foundation

public enum WhisperAudioPreprocessingMode: String, Codable, CaseIterable, Sendable {
    case filterOff = "filter_off"
    case denoiseOnly = "denoise_only"
    case clearVoiceOnly = "clear_voice_only"
    case denoisePlusClearVoice = "denoise_plus_clear_voice"

    public var appliesDenoise: Bool {
        self == .denoiseOnly || self == .denoisePlusClearVoice
    }

    public var appliesClearVoice: Bool {
        self == .clearVoiceOnly || self == .denoisePlusClearVoice
    }

    public var appliesProcessing: Bool {
        appliesDenoise || appliesClearVoice
    }
}

public struct WhisperAudioPreprocessingSettings: Equatable, Codable, Sendable {
    public let targetSpeechRMSDBFS: Double
    public let maxGainDB: Double
    public let peakCeilingDBFS: Double
    public let noiseGateRMSRatio: Double
    public let noiseGateMaximumAmplitude: Double
    public let noiseGateAttenuation: Double

    public static let conservative = WhisperAudioPreprocessingSettings(
        targetSpeechRMSDBFS: -21,
        maxGainDB: 9,
        peakCeilingDBFS: -1,
        noiseGateRMSRatio: 0.35,
        noiseGateMaximumAmplitude: 0.018,
        noiseGateAttenuation: 0.55
    )

    public init(
        targetSpeechRMSDBFS: Double,
        maxGainDB: Double,
        peakCeilingDBFS: Double,
        noiseGateRMSRatio: Double,
        noiseGateMaximumAmplitude: Double,
        noiseGateAttenuation: Double
    ) {
        self.targetSpeechRMSDBFS = targetSpeechRMSDBFS
        self.maxGainDB = maxGainDB
        self.peakCeilingDBFS = peakCeilingDBFS
        self.noiseGateRMSRatio = noiseGateRMSRatio
        self.noiseGateMaximumAmplitude = noiseGateMaximumAmplitude
        self.noiseGateAttenuation = noiseGateAttenuation
    }
}

public struct WhisperAudioPreprocessingPlan: Equatable, Sendable {
    public let mode: WhisperAudioPreprocessingMode
    public let outputSampleRate: Int
    public let channelCount: Int
    public let modifiesSourceMedia: Bool
    public let modifiesPlaybackAudio: Bool
    public let deletesTemporaryAudioOnClose: Bool
    public let settings: WhisperAudioPreprocessingSettings
}

public enum WhisperAudioPreprocessor {
    public static func plan(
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

public struct WhisperRecognitionAudioProcessingMetrics: Equatable, Codable, Sendable {
    public let mode: WhisperAudioPreprocessingMode
    public let denoiseApplied: Bool
    public let clearVoiceApplied: Bool
    public let inputRMSDBFS: Double
    public let outputRMSDBFS: Double
    public let inputPeakDBFS: Double
    public let outputPeakDBFS: Double
    public let targetSpeechRMSDBFS: Double
    public let peakCeilingDBFS: Double
    public let noiseGateThresholdDBFS: Double
    public let appliedGainDB: Double
    public let limiterGuardApplied: Bool
    public let processedAudioChanged: Bool

    public init(
        mode: WhisperAudioPreprocessingMode,
        denoiseApplied: Bool,
        clearVoiceApplied: Bool,
        inputRMSDBFS: Double,
        outputRMSDBFS: Double,
        inputPeakDBFS: Double,
        outputPeakDBFS: Double,
        targetSpeechRMSDBFS: Double,
        peakCeilingDBFS: Double,
        noiseGateThresholdDBFS: Double,
        appliedGainDB: Double,
        limiterGuardApplied: Bool,
        processedAudioChanged: Bool
    ) {
        self.mode = mode
        self.denoiseApplied = denoiseApplied
        self.clearVoiceApplied = clearVoiceApplied
        self.inputRMSDBFS = inputRMSDBFS
        self.outputRMSDBFS = outputRMSDBFS
        self.inputPeakDBFS = inputPeakDBFS
        self.outputPeakDBFS = outputPeakDBFS
        self.targetSpeechRMSDBFS = targetSpeechRMSDBFS
        self.peakCeilingDBFS = peakCeilingDBFS
        self.noiseGateThresholdDBFS = noiseGateThresholdDBFS
        self.appliedGainDB = appliedGainDB
        self.limiterGuardApplied = limiterGuardApplied
        self.processedAudioChanged = processedAudioChanged
    }
}

nonisolated struct WhisperRecognitionSampleMetrics: Equatable, Sendable {
    let rms: Double
    let peak: Double
    let sampleCount: Int
}

public struct WhisperRecognitionAudioExtractionRequest: Equatable, Sendable {
    public let sourceMediaURL: URL
    public let outputDirectory: URL
    public let maximumDuration: TimeInterval?
    public let startTime: TimeInterval
    public let preprocessingMode: WhisperAudioPreprocessingMode
    public let preprocessingSettings: WhisperAudioPreprocessingSettings

    public init(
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

public struct WhisperRecognitionAudioAssetExtractionRequest: @unchecked Sendable {
    public let sourceAsset: AVAsset
    public let sourceMediaURL: URL
    public let outputDirectory: URL
    public let maximumDuration: TimeInterval?
    public let startTime: TimeInterval
    public let preprocessingMode: WhisperAudioPreprocessingMode
    public let preprocessingSettings: WhisperAudioPreprocessingSettings

    public init(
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

public enum WhisperRecognitionAudioExtractionRoute: String, Equatable, Sendable {
    case assetReaderWriter = "asset_reader_writer"
    case canonicalPCMWindow = "canonical_pcm_window"
}

public enum WhisperRecognitionAudioExtractionStage: String, Equatable, Sendable {
    case outputDirectory = "output_directory"
    case audioTrackLoad = "audio_track_load"
    case readerCreation = "reader_creation"
    case readerOutputAdmission = "reader_output_admission"
    case writerCreation = "writer_creation"
    case writerInputAdmission = "writer_input_admission"
    case writerStart = "writer_start"
    case readerStart = "reader_start"
    case sampleAppend = "sample_append"
    case readerCompletion = "reader_completion"
    case writerCompletion = "writer_completion"
    case audioFileOpen = "audio_file_open"
    case audioFileRange = "audio_file_range"
    case audioFileBufferAllocation = "audio_file_buffer_allocation"
    case audioFileRead = "audio_file_read"
    case audioFileWrite = "audio_file_write"
    case preprocessingMeasure = "preprocessing_measure"
    case preprocessingWrite = "preprocessing_write"
}

public struct WhisperRecognitionAudioExtractionFailure: Equatable, Sendable {
    public let stage: WhisperRecognitionAudioExtractionStage
    public let route: WhisperRecognitionAudioExtractionRoute
    public let sourceStartTime: TimeInterval
    public let requestedDuration: TimeInterval?
    public let attemptCount: Int
    public let readerStatusRawValue: Int?
    public let writerStatusRawValue: Int?
    public let errorDomain: String?
    public let errorCode: Int?
    public let underlyingErrorDomain: String?
    public let underlyingErrorCode: Int?

    public init(
        stage: WhisperRecognitionAudioExtractionStage,
        route: WhisperRecognitionAudioExtractionRoute,
        sourceStartTime: TimeInterval,
        requestedDuration: TimeInterval?,
        attemptCount: Int,
        readerStatusRawValue: Int? = nil,
        writerStatusRawValue: Int? = nil,
        errorDomain: String? = nil,
        errorCode: Int? = nil,
        underlyingErrorDomain: String? = nil,
        underlyingErrorCode: Int? = nil
    ) {
        self.stage = stage
        self.route = route
        self.sourceStartTime = max(0, sourceStartTime)
        self.requestedDuration = requestedDuration
        self.attemptCount = max(1, attemptCount)
        self.readerStatusRawValue = readerStatusRawValue
        self.writerStatusRawValue = writerStatusRawValue
        self.errorDomain = errorDomain
        self.errorCode = errorCode
        self.underlyingErrorDomain = underlyingErrorDomain
        self.underlyingErrorCode = underlyingErrorCode
    }

    public var isRetryable: Bool {
        let transientCodes: Set<Int> = [-11_818, -11_819, -11_839, -11_840, -11_847]
        if errorDomain == AVFoundationErrorDomain,
           errorCode.map(transientCodes.contains) == true {
            return true
        }
        if underlyingErrorDomain == AVFoundationErrorDomain,
           underlyingErrorCode.map(transientCodes.contains) == true {
            return true
        }
        guard errorDomain == nil,
              underlyingErrorDomain == nil,
              route == .assetReaderWriter
        else {
            return false
        }
        switch stage {
        case .writerStart, .readerStart, .sampleAppend, .readerCompletion, .writerCompletion:
            return true
        default:
            return false
        }
    }
}

public struct WhisperRecognitionAudioExtractionResult: Equatable, Sendable {
    public let sourceMediaURL: URL
    public let rawAudioURL: URL
    public let audioURL: URL
    public let sourceStartTime: TimeInterval
    public let requestedDuration: TimeInterval?
    public let outputFileType: String
    public let outputSampleRate: Int
    public let channelCount: Int
    public let preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics
    public let extractionRoute: WhisperRecognitionAudioExtractionRoute
    public let extractionAttemptCount: Int
    public let recoveredFailure: WhisperRecognitionAudioExtractionFailure?
    public let preparationMetrics: WhisperRecognitionAudioPreparationMetrics?

    public var temporaryAudioURLs: [URL] {
        if rawAudioURL == audioURL {
            return [audioURL]
        }
        return [rawAudioURL, audioURL]
    }

    public init(
        sourceMediaURL: URL,
        rawAudioURL: URL,
        audioURL: URL,
        sourceStartTime: TimeInterval,
        requestedDuration: TimeInterval?,
        outputFileType: String,
        outputSampleRate: Int,
        channelCount: Int,
        preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics,
        extractionRoute: WhisperRecognitionAudioExtractionRoute = .assetReaderWriter,
        extractionAttemptCount: Int = 1,
        recoveredFailure: WhisperRecognitionAudioExtractionFailure? = nil,
        preparationMetrics: WhisperRecognitionAudioPreparationMetrics? = nil
    ) {
        self.sourceMediaURL = sourceMediaURL
        self.rawAudioURL = rawAudioURL
        self.audioURL = audioURL
        self.sourceStartTime = sourceStartTime
        self.requestedDuration = requestedDuration
        self.outputFileType = outputFileType
        self.outputSampleRate = outputSampleRate
        self.channelCount = channelCount
        self.preprocessingMetrics = preprocessingMetrics
        self.extractionRoute = extractionRoute
        self.extractionAttemptCount = max(1, extractionAttemptCount)
        self.recoveredFailure = recoveredFailure
        self.preparationMetrics = preparationMetrics
    }
}

private extension WhisperRecognitionAudioExtractionResult {
    func withRetryMetadata(
        attemptCount: Int,
        recoveredFailure: WhisperRecognitionAudioExtractionFailure?
    ) -> Self {
        Self(
            sourceMediaURL: sourceMediaURL,
            rawAudioURL: rawAudioURL,
            audioURL: audioURL,
            sourceStartTime: sourceStartTime,
            requestedDuration: requestedDuration,
            outputFileType: outputFileType,
            outputSampleRate: outputSampleRate,
            channelCount: channelCount,
            preprocessingMetrics: preprocessingMetrics,
            extractionRoute: extractionRoute,
            extractionAttemptCount: attemptCount,
            recoveredFailure: recoveredFailure,
            preparationMetrics: preparationMetrics
        )
    }
}

public actor WhisperRecognitionMediaAudioExtractor {
    private static let audioProcessingChunkFrameCount: AVAudioFrameCount = 16_384

    public init() {}

    public func extractAudio(
        request: WhisperRecognitionAudioExtractionRequest,
        progress: (@Sendable (WhisperRecognitionAudioPreparationProgress) -> Void)? = nil
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try prepareOutputDirectory(
            request.outputDirectory,
            route: request.sourceMediaURL.pathExtension.lowercased() == "caf"
                ? .canonicalPCMWindow
                : .assetReaderWriter,
            startTime: request.startTime,
            maximumDuration: request.maximumDuration
        )
        return try await extractWithBoundedRetry { attempt in
            let reporter = WhisperRecognitionAudioPreparationReporter(attempt: attempt, receive: progress)
            if let result = try self.extractCanonicalPCMWindowIfAvailable(
                sourceMediaURL: request.sourceMediaURL,
                outputDirectory: request.outputDirectory,
                maximumDuration: request.maximumDuration,
                startTime: request.startTime,
                preprocessingMode: request.preprocessingMode,
                preprocessingSettings: request.preprocessingSettings,
                attempt: attempt,
                reporter: reporter
            ) {
                return result
            }
            return try await self.extractAudioUsingAssetReader(
                asset: AVURLAsset(url: request.sourceMediaURL),
                sourceMediaURL: request.sourceMediaURL,
                outputDirectory: request.outputDirectory,
                maximumDuration: request.maximumDuration,
                startTime: request.startTime,
                preprocessingMode: request.preprocessingMode,
                preprocessingSettings: request.preprocessingSettings,
                attempt: attempt,
                reporter: reporter
            )
        }
    }

    public func extractAudio(
        request: WhisperRecognitionAudioAssetExtractionRequest,
        progress: (@Sendable (WhisperRecognitionAudioPreparationProgress) -> Void)? = nil
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try prepareOutputDirectory(
            request.outputDirectory,
            route: .assetReaderWriter,
            startTime: request.startTime,
            maximumDuration: request.maximumDuration
        )
        return try await extractWithBoundedRetry { attempt in
            let reporter = WhisperRecognitionAudioPreparationReporter(attempt: attempt, receive: progress)
            return try await self.extractAudioUsingAssetReader(
                asset: request.sourceAsset,
                sourceMediaURL: request.sourceMediaURL,
                outputDirectory: request.outputDirectory,
                maximumDuration: request.maximumDuration,
                startTime: request.startTime,
                preprocessingMode: request.preprocessingMode,
                preprocessingSettings: request.preprocessingSettings,
                attempt: attempt,
                reporter: reporter
            )
        }
    }

    private func extractWithBoundedRetry(
        operation: (Int) async throws -> WhisperRecognitionAudioExtractionResult
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        var recoveredFailure: WhisperRecognitionAudioExtractionFailure?
        for attempt in 1...2 {
            try Task.checkCancellation()
            do {
                let result = try await operation(attempt)
                return result.withRetryMetadata(
                    attemptCount: attempt,
                    recoveredFailure: recoveredFailure
                )
            } catch let error as CancellationError {
                throw error
            } catch let error as WhisperRecognitionAudioExtractionError {
                guard case .exportFailed(let failure) = error,
                      attempt == 1,
                      failure.isRetryable
                else {
                    throw error
                }
                recoveredFailure = failure
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        preconditionFailure("Bounded extraction retry exhausted without a terminal result")
    }

    private func prepareOutputDirectory(
        _ outputDirectory: URL,
        route: WhisperRecognitionAudioExtractionRoute,
        startTime: TimeInterval,
        maximumDuration: TimeInterval?
    ) throws {
        do {
            try FileManager.default.createDirectory(
                at: outputDirectory,
                withIntermediateDirectories: true
            )
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .outputDirectory,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: 1,
                    error: error
                )
            )
        }
    }

    private func extractCanonicalPCMWindowIfAvailable(
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval,
        preprocessingMode: WhisperAudioPreprocessingMode,
        preprocessingSettings: WhisperAudioPreprocessingSettings,
        attempt: Int,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) throws -> WhisperRecognitionAudioExtractionResult? {
        guard sourceMediaURL.isFileURL,
              sourceMediaURL.pathExtension.lowercased() == "caf"
        else {
            return nil
        }

        let route = WhisperRecognitionAudioExtractionRoute.canonicalPCMWindow
        let inputFile: AVAudioFile
        do {
            inputFile = try AVAudioFile(forReading: sourceMediaURL)
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileOpen,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        let format = inputFile.processingFormat
        guard abs(format.sampleRate - 16_000) < 0.5,
              format.channelCount == 1
        else {
            return nil
        }

        let outputURL = outputDirectory.appendingPathComponent(
            "WhisperRecognition-\(UUID().uuidString).caf"
        )
        do {
            reporter.begin(.extracting)
            let actualStartTime = try writeCanonicalPCMWindow(
                inputFile: inputFile,
                outputURL: outputURL,
                maximumDuration: maximumDuration,
                startTime: startTime,
                attempt: attempt,
                reporter: reporter
            )
            reporter.finish()
            let plan = WhisperAudioPreprocessor.plan(
                mode: preprocessingMode,
                settings: preprocessingSettings
            )
            let processedAudioResult = try preprocessedAudio(
                rawAudioURL: outputURL,
                outputDirectory: outputDirectory,
                plan: plan,
                route: route,
                startTime: actualStartTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                reporter: reporter
            )
            return WhisperRecognitionAudioExtractionResult(
                sourceMediaURL: sourceMediaURL,
                rawAudioURL: outputURL,
                audioURL: processedAudioResult.audioURL,
                sourceStartTime: actualStartTime,
                requestedDuration: maximumDuration,
                outputFileType: "caf",
                outputSampleRate: 16_000,
                channelCount: 1,
                preprocessingMetrics: processedAudioResult.metrics,
                extractionRoute: route,
                preparationMetrics: reporter.metrics(reusedMeasurements: false)
            )
        } catch {
            removeTemporaryFile(at: outputURL)
            throw error
        }
    }

    private func writeCanonicalPCMWindow(
        inputFile: AVAudioFile,
        outputURL: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval,
        attempt: Int,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) throws -> TimeInterval {
        let route = WhisperRecognitionAudioExtractionRoute.canonicalPCMWindow
        let sampleRate = inputFile.processingFormat.sampleRate
        let startFrameValue = startTime * sampleRate
        let requestedFrameValue = maximumDuration.map { $0 * sampleRate }
        guard startTime.isFinite,
              startTime >= 0,
              startFrameValue.isFinite,
              startFrameValue < Double(Int64.max),
              maximumDuration.map({ $0.isFinite && $0 > 0 }) ?? true,
              requestedFrameValue.map({ $0.isFinite && $0 < Double(Int64.max) }) ?? true
        else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileRange,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt
                )
            )
        }
        let startFrame = AVAudioFramePosition(startFrameValue.rounded(.down))
        let availableFrameCount = max(0, inputFile.length - startFrame)
        let requestedFrameCount = requestedFrameValue.map {
            AVAudioFramePosition($0.rounded(.up))
        } ?? availableFrameCount
        let frameCount = min(availableFrameCount, requestedFrameCount)
        guard startFrame >= 0,
              startFrame < inputFile.length,
              frameCount > 0
        else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileRange,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt
                )
            )
        }

        let outputFile: AVAudioFile
        do {
            outputFile = try AVAudioFile(
                forWriting: outputURL,
                settings: recognitionPCMSettings(),
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileOpen,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: inputFile.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileBufferAllocation,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt
                )
            )
        }

        inputFile.framePosition = startFrame
        var remainingFrameCount = frameCount
        while remainingFrameCount > 0 {
            try Task.checkCancellation()
            let chunkFrameCount = AVAudioFrameCount(
                min(
                    AVAudioFramePosition(Self.audioProcessingChunkFrameCount),
                    remainingFrameCount
                )
            )
            do {
                try inputFile.read(into: buffer, frameCount: chunkFrameCount)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .audioFileRead,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        error: error
                    )
                )
            }
            guard buffer.frameLength > 0 else {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .audioFileRead,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt
                    )
                )
            }
            do {
                try outputFile.write(from: buffer)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .audioFileWrite,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        error: error
                    )
                )
            }
            remainingFrameCount -= AVAudioFramePosition(buffer.frameLength)
            reporter.advance(completed: Double(frameCount - remainingFrameCount), total: Double(frameCount))
        }
        return Double(startFrame) / sampleRate
    }

    private func extractAudioUsingAssetReader(
        asset: AVAsset,
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval,
        preprocessingMode: WhisperAudioPreprocessingMode,
        preprocessingSettings: WhisperAudioPreprocessingSettings,
        attempt: Int,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        let route = WhisperRecognitionAudioExtractionRoute.assetReaderWriter
        reporter.begin(.extracting)
        var decodedMeasurement = WhisperRecognitionDecodedPCMMeasurement()
        let outputURL = outputDirectory.appendingPathComponent(
            "WhisperRecognition-\(UUID().uuidString).caf"
        )
        let audioTracks: [AVAssetTrack]
        do {
            audioTracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioTrackLoad,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        guard let audioTrack = audioTracks.first else {
            throw WhisperRecognitionAudioExtractionError.noAudioTrack
        }
        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .readerCreation,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        if let maximumDuration {
            reader.timeRange = CMTimeRange(
                start: Self.cmTime(seconds: startTime),
                duration: Self.cmTime(seconds: maximumDuration)
            )
        } else if startTime > 0 {
            let duration: CMTime
            do {
                duration = try await asset.load(.duration)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .audioTrackLoad,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        reader: reader,
                        error: error
                    )
                )
            }
            reader.timeRange = CMTimeRange(
                start: Self.cmTime(seconds: startTime),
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
        // REVFIX1128 #4: a multisource composition with a transition or a
        // filler puts every other clip's audio on a second lane track; read
        // the mix of all of them, or that clip's range comes back silent. A
        // plain media file keeps its first track (an extra track there may be
        // a commentary or spatial-audio stream).
        let readerOutput: AVAssetReaderOutput
        if asset is AVComposition, audioTracks.count > 1 {
            readerOutput = AVAssetReaderAudioMixOutput(
                audioTracks: audioTracks,
                audioSettings: pcmSettings
            )
        } else {
            readerOutput = AVAssetReaderTrackOutput(
                track: audioTrack,
                outputSettings: pcmSettings
            )
        }
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .readerOutputAdmission,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    reader: reader
                )
            )
        }
        reader.add(readerOutput)

        guard let pcmFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .writerCreation,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    reader: reader
                )
            )
        }
        var outputFile: AVAudioFile?
        do {
            outputFile = try AVAudioFile(
                forWriting: outputURL,
                settings: pcmSettings,
                commonFormat: .pcmFormatInt16,
                interleaved: true
            )
        } catch {
            removeTemporaryFile(at: outputURL)
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .writerCreation,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    reader: reader,
                    error: error
                )
            )
        }
        guard let silenceBuffer = AVAudioPCMBuffer(
            pcmFormat: pcmFormat,
            frameCapacity: 16_384
        ) else {
            outputFile = nil
            removeTemporaryFile(at: outputURL)
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .audioFileBufferAllocation,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    reader: reader
                )
            )
        }
        if let silencePtr = silenceBuffer.int16ChannelData?[0] {
            silencePtr.initialize(repeating: 0, count: Int(silenceBuffer.frameCapacity))
        }

        guard reader.startReading() else {
            outputFile = nil
            let failure = extractionFailure(
                stage: .readerStart,
                route: route,
                startTime: startTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                reader: reader
            )
            reader.cancelReading()
            removeTemporaryFile(at: outputURL)
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                failure
            )
        }

        // PTS-exact 16 kHz mono Int16 extraction: align every decoded buffer
        // onto `sampleIndex = round(pts * 16_000) - baseSampleIndex`, padding
        // leading offsets and mid-stream gaps with silence and trimming
        // pre-roll/overlapping samples so sample time never drifts from CMTime.
        let baseSampleIndex = Int64((max(0, startTime) * 16_000).rounded())
        let actualStartTime = Double(baseSampleIndex) / 16_000.0
        let maxOutputSamples: Int64? = maximumDuration.map {
            max(1, Int64(($0 * 16_000).rounded(.up)))
        }
        var writtenSamples: Int64 = 0
        var scratchBuffer: AVAudioPCMBuffer?

        func writeSilence(frames count: Int64) throws {
            guard let writerFile = outputFile, count > 0 else { return }
            var remaining = count
            let capacity = Int64(silenceBuffer.frameCapacity)
            while remaining > 0 {
                try Task.checkCancellation()
                let chunk = Int(min(remaining, capacity))
                silenceBuffer.frameLength = AVAudioFrameCount(chunk)
                do {
                    try writerFile.write(from: silenceBuffer)
                } catch {
                    throw WhisperRecognitionAudioExtractionError.exportFailed(
                        extractionFailure(
                            stage: .sampleAppend,
                            route: route,
                            startTime: actualStartTime,
                            maximumDuration: maximumDuration,
                            attempt: attempt,
                            reader: reader,
                            error: error
                        )
                    )
                }
                writtenSamples += Int64(chunk)
                remaining -= Int64(chunk)
            }
        }

        do {
            var didReadAllSamples = false
            while reader.status == .reading, !didReadAllSamples {
                try Task.checkCancellation()
                if let maxOutputSamples, writtenSamples >= maxOutputSamples {
                    reader.cancelReading()
                    didReadAllSamples = true
                    break
                }
                guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                    didReadAllSamples = true
                    break
                }
                let numSamples = CMSampleBufferGetNumSamples(sampleBuffer)
                guard numSamples > 0 else { continue }
                decodedMeasurement.append(sampleBuffer)

                let ptsSeconds = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
                var skipSamples = 0
                if ptsSeconds.isFinite {
                    let targetSampleIndex = Int64((ptsSeconds * 16_000).rounded()) - baseSampleIndex
                    let delta = targetSampleIndex - writtenSamples
                    // Pad any leading offset (delta > 0 at start) or mid-stream gap (>= 2 samples).
                    if delta >= 2 || (writtenSamples == 0 && delta > 0) {
                        let gapFrames: Int64
                        if let maxOutputSamples {
                            gapFrames = min(delta, max(0, maxOutputSamples - writtenSamples))
                        } else {
                            gapFrames = delta
                        }
                        try writeSilence(frames: gapFrames)
                        if let maxOutputSamples, writtenSamples >= maxOutputSamples {
                            reader.cancelReading()
                            didReadAllSamples = true
                            break
                        }
                    } else if delta <= -2 {
                        let overlap = min(Int64(numSamples), -delta)
                        skipSamples = Int(overlap)
                        if skipSamples >= numSamples {
                            continue
                        }
                    }
                }

                let availableSamples = numSamples - skipSamples
                let writeCount: Int
                if let maxOutputSamples {
                    let room = max(0, maxOutputSamples - writtenSamples)
                    writeCount = Int(min(Int64(availableSamples), room))
                } else {
                    writeCount = availableSamples
                }
                guard writeCount > 0,
                      let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer),
                      let writerFile = outputFile else {
                    continue
                }

                if scratchBuffer == nil || Int(scratchBuffer!.frameCapacity) < writeCount {
                    scratchBuffer = AVAudioPCMBuffer(
                        pcmFormat: pcmFormat,
                        frameCapacity: AVAudioFrameCount(max(writeCount, 4_096))
                    )
                }
                guard let writeBuffer = scratchBuffer,
                      let dstPtr = writeBuffer.int16ChannelData?[0] else {
                    throw WhisperRecognitionAudioExtractionError.exportFailed(
                        extractionFailure(
                            stage: .audioFileBufferAllocation,
                            route: route,
                            startTime: actualStartTime,
                            maximumDuration: maximumDuration,
                            attempt: attempt,
                            reader: reader
                        )
                    )
                }
                let byteOffset = skipSamples * 2
                let byteCount = writeCount * 2
                let copyStatus = CMBlockBufferCopyDataBytes(
                    dataBuffer,
                    atOffset: byteOffset,
                    dataLength: byteCount,
                    destination: UnsafeMutableRawPointer(dstPtr)
                )
                guard copyStatus == kCMBlockBufferNoErr else {
                    throw WhisperRecognitionAudioExtractionError.exportFailed(
                        extractionFailure(
                            stage: .sampleAppend,
                            route: route,
                            startTime: actualStartTime,
                            maximumDuration: maximumDuration,
                            attempt: attempt,
                            reader: reader
                        )
                    )
                }
                writeBuffer.frameLength = AVAudioFrameCount(writeCount)
                do {
                    try writerFile.write(from: writeBuffer)
                } catch {
                    throw WhisperRecognitionAudioExtractionError.exportFailed(
                        extractionFailure(
                            stage: .sampleAppend,
                            route: route,
                            startTime: actualStartTime,
                            maximumDuration: maximumDuration,
                            attempt: attempt,
                            reader: reader,
                            error: error
                        )
                    )
                }
                writtenSamples += Int64(writeCount)
                if let maximumDuration {
                    reporter.advance(completed: Double(writtenSamples), total: maximumDuration * 16_000)
                }
            }
        } catch {
            outputFile = nil
            reader.cancelReading()
            removeTemporaryFile(at: outputURL)
            throw error
        }

        // Flush CAF header before closing and reading back metrics.
        outputFile = nil

        guard reader.status == .completed || reader.status == .reading || reader.status == .cancelled else {
            let failure = extractionFailure(
                stage: .readerCompletion,
                route: route,
                startTime: actualStartTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                reader: reader
            )
            removeTemporaryFile(at: outputURL)
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                failure
            )
        }
        reporter.finish()
        let decodedMetrics = decodedMeasurement.validatedMetrics(at: outputURL)
        let processedAudioResult: (audioURL: URL, metrics: WhisperRecognitionAudioProcessingMetrics)
        do {
            let plan = WhisperAudioPreprocessor.plan(
                mode: preprocessingMode,
                settings: preprocessingSettings
            )
            processedAudioResult = try preprocessedAudio(
                rawAudioURL: outputURL,
                outputDirectory: outputDirectory,
                plan: plan,
                route: route,
                startTime: actualStartTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                measuredInput: decodedMetrics,
                reporter: reporter
            )
        } catch {
            removeTemporaryFile(at: outputURL)
            throw error
        }

        return WhisperRecognitionAudioExtractionResult(
            sourceMediaURL: sourceMediaURL,
            rawAudioURL: outputURL,
            audioURL: processedAudioResult.audioURL,
            sourceStartTime: actualStartTime,
            requestedDuration: maximumDuration,
            outputFileType: "caf",
            outputSampleRate: 16_000,
            channelCount: 1,
            preprocessingMetrics: processedAudioResult.metrics,
            extractionRoute: route,
            preparationMetrics: reporter.metrics(reusedMeasurements: decodedMetrics != nil)
        )
    }

    private nonisolated static func cmTime(seconds: TimeInterval) -> CMTime {
        guard seconds.isFinite else { return .zero }
        return CMTime(seconds: seconds, preferredTimescale: 16_000)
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
        plan: WhisperAudioPreprocessingPlan,
        route: WhisperRecognitionAudioExtractionRoute,
        startTime: TimeInterval,
        maximumDuration: TimeInterval?,
        attempt: Int,
        measuredInput: WhisperRecognitionSampleMetrics? = nil,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) throws -> (audioURL: URL, metrics: WhisperRecognitionAudioProcessingMetrics) {
        let inputMetrics: WhisperRecognitionSampleMetrics
        if let measuredInput {
            inputMetrics = measuredInput
        } else {
            reporter.begin(.measuring)
            inputMetrics = try measureSamples(
                at: rawAudioURL,
                route: route,
                startTime: startTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                reporter: reporter
            )
            reporter.finish()
        }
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

        let outputMetrics: WhisperRecognitionSampleMetrics
        do {
            reporter.begin(.processing)
            outputMetrics = try writeProcessedAudio(
                from: rawAudioURL,
                to: processedURL,
                mode: plan.mode,
                settings: plan.settings,
                denoiseThreshold: threshold,
                gain: clearVoiceGain,
                route: route,
                startTime: startTime,
                maximumDuration: maximumDuration,
                attempt: attempt,
                reporter: reporter
            )
            reporter.finish()
        } catch {
            removeTemporaryFile(at: processedURL)
            throw error
        }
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

    private func measureSamples(
        at url: URL,
        route: WhisperRecognitionAudioExtractionRoute,
        startTime: TimeInterval,
        maximumDuration: TimeInterval?,
        attempt: Int,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) throws -> WhisperRecognitionSampleMetrics {
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .preprocessingMeasure,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .preprocessingMeasure,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt
                )
            )
        }

        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while file.framePosition < file.length {
            try Task.checkCancellation()
            let remaining = file.length - file.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            do {
                try file.read(into: buffer, frameCount: frameCount)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .preprocessingMeasure,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        error: error
                    )
                )
            }
            accumulateSamples(
                in: buffer,
                sumSquares: &sumSquares,
                peak: &peak,
                sampleCount: &sampleCount
            )
            reporter.advance(completed: Double(file.framePosition), total: Double(file.length))
        }
        return sampleMetrics(sumSquares: sumSquares, peak: peak, sampleCount: sampleCount)
    }

    private func writeProcessedAudio(
        from inputURL: URL,
        to outputURL: URL,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        denoiseThreshold: Double,
        gain: Double,
        route: WhisperRecognitionAudioExtractionRoute,
        startTime: TimeInterval,
        maximumDuration: TimeInterval?,
        attempt: Int,
        reporter: WhisperRecognitionAudioPreparationReporter
    ) throws -> WhisperRecognitionSampleMetrics {
        let inputFile: AVAudioFile
        let outputFile: AVAudioFile
        do {
            inputFile = try AVAudioFile(forReading: inputURL)
            outputFile = try AVAudioFile(
                forWriting: outputURL,
                settings: recognitionPCMSettings(),
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
        } catch {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .preprocessingWrite,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt,
                    error: error
                )
            )
        }
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: inputFile.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed(
                extractionFailure(
                    stage: .preprocessingWrite,
                    route: route,
                    startTime: startTime,
                    maximumDuration: maximumDuration,
                    attempt: attempt
                )
            )
        }

        let ceiling = amplitude(fromDBFS: settings.peakCeilingDBFS)
        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while inputFile.framePosition < inputFile.length {
            try Task.checkCancellation()
            let remaining = inputFile.length - inputFile.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            do {
                try inputFile.read(into: buffer, frameCount: frameCount)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .preprocessingWrite,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        error: error
                    )
                )
            }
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
            do {
                try outputFile.write(from: buffer)
            } catch {
                throw WhisperRecognitionAudioExtractionError.exportFailed(
                    extractionFailure(
                        stage: .preprocessingWrite,
                        route: route,
                        startTime: startTime,
                        maximumDuration: maximumDuration,
                        attempt: attempt,
                        error: error
                    )
                )
            }
            reporter.advance(completed: Double(inputFile.framePosition), total: Double(inputFile.length))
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

    private func extractionFailure(
        stage: WhisperRecognitionAudioExtractionStage,
        route: WhisperRecognitionAudioExtractionRoute,
        startTime: TimeInterval,
        maximumDuration: TimeInterval?,
        attempt: Int,
        reader: AVAssetReader? = nil,
        writer: AVAssetWriter? = nil,
        error: Error? = nil
    ) -> WhisperRecognitionAudioExtractionFailure {
        let stateError: Error?
        switch stage {
        case .writerCreation, .writerInputAdmission, .writerStart,
             .sampleAppend, .writerCompletion:
            stateError = writer?.error ?? reader?.error
        default:
            stateError = reader?.error ?? writer?.error
        }
        let nsError = (error ?? stateError).map { $0 as NSError }
        let underlyingError = nsError?.userInfo[NSUnderlyingErrorKey] as? NSError
        return WhisperRecognitionAudioExtractionFailure(
            stage: stage,
            route: route,
            sourceStartTime: startTime,
            requestedDuration: maximumDuration,
            attemptCount: attempt,
            readerStatusRawValue: reader.map { $0.status.rawValue },
            writerStatusRawValue: writer.map { $0.status.rawValue },
            errorDomain: nsError?.domain,
            errorCode: nsError?.code,
            underlyingErrorDomain: underlyingError?.domain,
            underlyingErrorCode: underlyingError?.code
        )
    }

    private func removeTemporaryFile(at url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.removeItem(at: url)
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

public enum WhisperRecognitionAudioExtractionError:
    Error, Equatable, Sendable, CustomStringConvertible
{
    case noAudioTrack
    case exportFailed(WhisperRecognitionAudioExtractionFailure)

    public var description: String {
        switch self {
        case .noAudioTrack:
            return "noAudioTrack"
        case .exportFailed(let failure):
            var fields = [
                "stage=\(failure.stage.rawValue)",
                "route=\(failure.route.rawValue)",
                "attempt=\(failure.attemptCount)"
            ]
            if let readerStatus = failure.readerStatusRawValue {
                fields.append("reader_status=\(readerStatus)")
            }
            if let writerStatus = failure.writerStatusRawValue {
                fields.append("writer_status=\(writerStatus)")
            }
            if let domain = failure.errorDomain {
                fields.append("error_domain=\(domain)")
            }
            if let code = failure.errorCode {
                fields.append("error_code=\(code)")
            }
            if let domain = failure.underlyingErrorDomain {
                fields.append("underlying_error_domain=\(domain)")
            }
            if let code = failure.underlyingErrorCode {
                fields.append("underlying_error_code=\(code)")
            }
            return "exportFailed(\(fields.joined(separator: ",")))"
        }
    }
}
