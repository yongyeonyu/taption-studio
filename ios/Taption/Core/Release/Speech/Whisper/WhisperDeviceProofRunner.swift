import Foundation
import TaptionSubtitlePolicy

nonisolated struct WhisperDeviceProofRunRequest: Sendable {
    let mediaURL: URL
    let modelDownloadBaseURL: URL
    let audioScratchDirectory: URL
    let localeIdentifier: String
    let sourceLabel: String
    let performanceProfile: WhisperRecognitionPerformanceProfile
    let verifiesDeleteAndRedownload: Bool
    let learnedPolicy: LearnedSubtitlePolicyResolution
    let usesWordVADRefinement: Bool
}

nonisolated enum WhisperDeviceProofPolicyFields {
    static func automationFields(
        _ resolution: LearnedSubtitlePolicyResolution,
        usesWordVADRefinement: Bool
    ) -> [String: AutomationLogValue] {
        [
            "auto_caption_lora_requested": .bool(resolution.requestedLoRA),
            "auto_caption_lora_effective": .bool(resolution.effectiveLoRA),
            "auto_caption_lora_status": .string(resolution.loraStatus),
            "auto_caption_lora_profile_id": .string(resolution.loraProfileID ?? ""),
            "auto_caption_dl_requested": .bool(resolution.requestedDL),
            "auto_caption_dl_effective": .bool(resolution.effectiveDL),
            "auto_caption_dl_status": .string(resolution.dlStatus),
            "auto_caption_dl_profile_id": .string(resolution.dlProfileID ?? ""),
            "auto_caption_policy_requested_language": .string(
                resolution.requestedLanguageTag
            ),
            "auto_caption_policy_language_hint": .string(
                resolution.hintLanguageTag
            ),
            "auto_caption_policy_detected_language": .string(
                resolution.detectedLanguageTag ?? ""
            ),
            "auto_caption_policy_effective_language": .string(
                resolution.effectiveLanguageTag
            ),
            "auto_caption_policy_language_source": .string(
                resolution.languageResolutionSource
            ),
            "auto_caption_policy_resolved_language": .string(resolution.resolvedLanguage),
            "auto_caption_policy_version": .string(LanguageSubtitlePolicyLibrary.policyVersion),
            "auto_caption_policy_sha256": .string(LanguageSubtitlePolicyLibrary.bundleSHA256),
            "auto_caption_word_vad_refinement": .bool(usesWordVADRefinement)
        ]
    }
}

nonisolated struct WhisperDeviceProofRunResult: Sendable {
    let sourceLabel: String
    let segments: [SubtitleSegment]
    let segmentCount: Int
    let firstStart: TimeInterval
    let lastEnd: TimeInterval
    let realTimeFactor: Double?
    let elapsedSeconds: TimeInterval
    let modelChecksum: String
    let redownloadChecksum: String?
    let modelFolderName: String
    let audioFileName: String
    let audioSampleRate: Int
    let audioChannelCount: Int
    let audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics
    let learnedPolicy: LearnedSubtitlePolicyResolution
    let usesWordVADRefinement: Bool
    let subtitlePolicyProvenance: SpeechAnalysisProvenance
}

nonisolated enum WhisperDeviceProofRunError: Error, Equatable, Sendable {
    case missingModelURL
}

nonisolated protocol WhisperDeviceProofEventLogging: Sendable {
    func log(_ event: String, fields: [String: AutomationLogValue])
}

final class WhisperDeviceProofFileEventLogger: WhisperDeviceProofEventLogging, @unchecked Sendable {
    let outputURL: URL

    private let clock: @Sendable () -> Date
    private let lock = NSLock()
    private let encoder: JSONEncoder

    init(outputURL: URL, clock: @escaping @Sendable () -> Date = Date.init) {
        self.outputURL = outputURL
        self.clock = clock
        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.sortedKeys]
    }

    func reset() throws {
        lock.lock()
        defer { lock.unlock() }
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data().write(to: outputURL, options: .atomic)
    }

    func log(_ event: String, fields: [String: AutomationLogValue] = [:]) {
        lock.lock()
        defer { lock.unlock() }

        do {
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let record = AutomationLogRecord(
                event: event,
                timestamp: AutomationLogger.timestampString(from: clock()),
                fields: fields
            )
            var data = try encoder.encode(record)
            data.append(0x0A)

            if FileManager.default.fileExists(atPath: outputURL.path) {
                let handle = try FileHandle(forWritingTo: outputURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: outputURL, options: .atomic)
            }
        } catch {
            #if DEBUG
            print("Whisper device proof logger failed: \(error.localizedDescription)")
            #endif
        }
    }
}

actor WhisperDeviceProofRunner {
    func run(
        request: WhisperDeviceProofRunRequest,
        eventLogger: (any WhisperDeviceProofEventLogging)? = nil
    ) async throws -> WhisperDeviceProofRunResult {
        let startedAt = DiagnosticsClock.now()
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: request.modelDownloadBaseURL,
            withIntermediateDirectories: true
        )
        try fileManager.createDirectory(
            at: request.audioScratchDirectory,
            withIntermediateDirectories: true
        )

        eventLogger?.log(
            "whisper_device_proof_audio_extract_started",
            fields: [
                "media_filename": .string(DiagnosticsUserContentMask.filename(request.mediaURL.lastPathComponent)),
                "clip_limit_sec": .double(request.performanceProfile.firstProofClipLimit),
                "status": .string("started")
            ]
        )

        let extractor = WhisperRecognitionMediaAudioExtractor()
        let audioResult = try await extractor.extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: request.mediaURL,
                outputDirectory: request.audioScratchDirectory,
                maximumDuration: request.performanceProfile.firstProofClipLimit
            )
        )
        defer {
            removeTemporaryRecognitionAudio(audioResult)
        }
        eventLogger?.log(
            "whisper_device_proof_audio_extracted",
            fields: [
                "audio_filename": .string(DiagnosticsUserContentMask.filename(audioResult.audioURL.lastPathComponent)),
                "raw_audio_filename": .string(DiagnosticsUserContentMask.filename(audioResult.rawAudioURL.lastPathComponent)),
                "audio_file_type": .string(audioResult.outputFileType),
                "audio_sample_rate": .int(audioResult.outputSampleRate),
                "audio_channel_count": .int(audioResult.channelCount),
                "audio_preprocessing_mode": .string(audioResult.preprocessingMetrics.mode.rawValue),
                "audio_preprocessing_input_rms_dbfs": .double(audioResult.preprocessingMetrics.inputRMSDBFS),
                "audio_preprocessing_output_rms_dbfs": .double(audioResult.preprocessingMetrics.outputRMSDBFS),
                "audio_preprocessing_input_peak_dbfs": .double(audioResult.preprocessingMetrics.inputPeakDBFS),
                "audio_preprocessing_output_peak_dbfs": .double(audioResult.preprocessingMetrics.outputPeakDBFS),
                "audio_preprocessing_gain_db": .double(audioResult.preprocessingMetrics.appliedGainDB),
                "audio_preprocessing_limiter_guard": .string(audioResult.preprocessingMetrics.limiterGuardApplied ? "true" : "false"),
                "status": .string("ok")
            ]
        )

        let runtime = WhisperKitRecognitionRuntime()
        let firstRecord = try await runtime.downloadSmallModel(
            downloadBase: request.modelDownloadBaseURL
        )
        guard let firstModelURL = firstRecord.localURL else {
            throw WhisperDeviceProofRunError.missingModelURL
        }
        eventLogger?.log(
            "whisper_device_proof_model_downloaded",
            fields: modelFields(record: firstRecord, pass: 1)
        )

        _ = try await runtime.loadSmallModel(from: firstModelURL)
        eventLogger?.log(
            "whisper_device_proof_model_loaded",
            fields: [
                "download_pass": .int(1),
                "model_folder": .string(firstModelURL.lastPathComponent),
                "status": .string("ok")
            ]
        )

        let finalRecord: WhisperRecognitionModelRecord
        let redownloadChecksum: String?
        if request.verifiesDeleteAndRedownload {
            try await runtime.deleteSmallModelArtifact(firstRecord)
            eventLogger?.log(
                "whisper_device_proof_model_deleted",
                fields: [
                    "download_pass": .int(1),
                    "model_folder": .string(firstModelURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )

            finalRecord = try await runtime.downloadSmallModel(
                downloadBase: request.modelDownloadBaseURL
            )
            redownloadChecksum = finalRecord.checksum
            eventLogger?.log(
                "whisper_device_proof_model_downloaded",
                fields: modelFields(record: finalRecord, pass: 2)
            )
        } else {
            finalRecord = firstRecord
            redownloadChecksum = nil
        }

        guard let finalModelURL = finalRecord.localURL else {
            throw WhisperDeviceProofRunError.missingModelURL
        }
        let learnedPolicy = request.learnedPolicy
        let usesWordVADRefinement = request.usesWordVADRefinement
        var transcriptionStartedFields: [String: AutomationLogValue] = [
            "worker_count": .int(request.performanceProfile.transcriptionWorkerCount),
            "device_tier": .string(request.performanceProfile.deviceTier.rawValue),
            "locale": .string(request.localeIdentifier),
            "status": .string("started")
        ]
        transcriptionStartedFields.merge(
            WhisperDeviceProofPolicyFields.automationFields(
                learnedPolicy,
                usesWordVADRefinement: usesWordVADRefinement
            ),
            uniquingKeysWith: { _, new in new }
        )
        eventLogger?.log(
            "whisper_device_proof_transcription_started",
            fields: transcriptionStartedFields
        )
        let output = try await runtime.transcribeSmallModelAudio(
            audioURL: audioResult.audioURL,
            modelFolder: finalModelURL,
            localeIdentifier: request.localeIdentifier,
            sourceLabel: request.sourceLabel,
            performanceProfile: request.performanceProfile
        )
        let segments = output.finalizedSegments(
            usesLoRA: learnedPolicy.effectiveLoRA,
            usesDL: learnedPolicy.effectiveDL
        )
        let elapsedSeconds = DiagnosticsClock.elapsedSeconds(since: startedAt)
        var transcriptionCompletedFields: [String: AutomationLogValue] = [
            "segment_count": .int(segments.count),
            "first_start": .double(segments.first?.start ?? 0),
            "last_end": .double(segments.last?.end ?? 0),
            "real_time_factor": .double(output.realTimeFactor ?? -1),
            // D-4: monotonic delta plus the absolute sample it started from.
            "started_at_ms": .double(DiagnosticsClock.startedAtMilliseconds(startedAt)),
            "elapsed_sec": .double(elapsedSeconds),
            "status": .string("ok")
        ]
        transcriptionCompletedFields.merge(
            WhisperDeviceProofPolicyFields.automationFields(
                learnedPolicy,
                usesWordVADRefinement: usesWordVADRefinement
            ),
            uniquingKeysWith: { _, new in new }
        )
        eventLogger?.log(
            "whisper_device_proof_transcription_completed",
            fields: transcriptionCompletedFields
        )

        let subtitlePolicyProvenance = SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
            learnedPolicy,
            usesWordVADRefinement: usesWordVADRefinement
        )

        return WhisperDeviceProofRunResult(
            sourceLabel: request.sourceLabel,
            segments: segments,
            segmentCount: segments.count,
            firstStart: segments.first?.start ?? 0,
            lastEnd: segments.last?.end ?? 0,
            realTimeFactor: output.realTimeFactor,
            elapsedSeconds: elapsedSeconds,
            modelChecksum: finalRecord.checksum ?? "",
            redownloadChecksum: redownloadChecksum,
            modelFolderName: finalModelURL.lastPathComponent,
            audioFileName: audioResult.audioURL.lastPathComponent,
            audioSampleRate: audioResult.outputSampleRate,
            audioChannelCount: audioResult.channelCount,
            audioPreprocessingMetrics: audioResult.preprocessingMetrics,
            learnedPolicy: learnedPolicy,
            usesWordVADRefinement: usesWordVADRefinement,
            subtitlePolicyProvenance: subtitlePolicyProvenance
        )
    }

    private func removeTemporaryRecognitionAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    private func modelFields(
        record: WhisperRecognitionModelRecord,
        pass: Int
    ) -> [String: AutomationLogValue] {
        [
            "download_pass": .int(pass),
            "model_id": .string(record.modelID.rawValue),
            "model_state": .string(record.state.rawValue),
            "model_folder": .string(record.localURL?.lastPathComponent ?? ""),
            "checksum_algorithm": .string(WhisperRecognitionModelChecksum.algorithm),
            "checksum": .string(record.checksum ?? ""),
            "status": .string(record.state == .installed ? "ok" : "failed")
        ]
    }
}
