import Foundation
import TaptionSpeechRuntimeKit
import TaptionSubtitlePolicy

extension ContentViewModel {
    private static var didStartWhisperDeviceProof = false

    func runWhisperDeviceProofIfRequested(environment: [String: String]) {
        guard Self.environmentFlag("TAPTION_WHISPER_DEVICE_PROOF", in: environment) else { return }
        guard !Self.didStartWhisperDeviceProof else {
            logAutomation(
                "whisper_device_proof_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartWhisperDeviceProof = true

        let fileManager = FileManager.default
        let mediaURL = Self.whisperDeviceProofMediaURL(environment: environment, fileManager: fileManager)
        let proofLogURL = Self.whisperDeviceProofLogURL(environment: environment, fileManager: fileManager)
        let modelBaseURL = Self.whisperDeviceProofModelBaseURL(fileManager: fileManager)
        let audioScratchURL = TaptionTemporaryWorkspace
            .voiceDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperDeviceProof", isDirectory: true)
        let resourceProfile = DeviceResourceManager.currentProfile()
        let performanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
        let proofLogger = WhisperDeviceProofFileEventLogger(outputURL: proofLogURL)

        do {
            try proofLogger.reset()
        } catch {
            logAutomation(
                "whisper_device_proof_failed",
                fields: [
                    "stage": .string("proof_log_reset"),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
            return
        }

        let localeIdentifier =
            environment["TAPTION_WHISPER_DEVICE_PROOF_LOCALE"] ?? "ko-KR"
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            languageTag: localeIdentifier,
            requestedLoRA: true,
            requestedDL: true
        )
        let usesWordVADRefinement = true
        let request = WhisperDeviceProofRunRequest(
            mediaURL: mediaURL,
            modelDownloadBaseURL: modelBaseURL,
            audioScratchDirectory: audioScratchURL,
            localeIdentifier: localeIdentifier,
            sourceLabel: "WhisperKit Small Device Proof",
            performanceProfile: performanceProfile,
            verifiesDeleteAndRedownload: Self.environmentFlag(
                "TAPTION_WHISPER_DEVICE_PROOF_VERIFY_REDOWNLOAD",
                in: environment,
                defaultValue: true
            ),
            learnedPolicy: learnedPolicy,
            usesWordVADRefinement: usesWordVADRefinement
        )

        var requestedFields: [String: AutomationLogValue] = [
            "media_filename": .string(mediaURL.lastPathComponent),
            "proof_log_filename": .string(proofLogURL.lastPathComponent),
            "device_tier": .string(resourceProfile.performanceTier.rawValue),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "verify_redownload": .bool(request.verifiesDeleteAndRedownload),
            "status": .string("started")
        ]
        requestedFields.merge(
            WhisperDeviceProofPolicyFields.automationFields(
                learnedPolicy,
                usesWordVADRefinement: usesWordVADRefinement
            ),
            uniquingKeysWith: { _, new in new }
        )
        logAutomation(
            "whisper_device_proof_requested",
            fields: requestedFields
        )
        var proofRequestedFields: [String: AutomationLogValue] = [
            "media_path": .string(DiagnosticsUserContentMask.path(mediaURL)),
            "model_base_path": .string(modelBaseURL.path),
            "device_tier": .string(resourceProfile.performanceTier.rawValue),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "verify_redownload": .bool(request.verifiesDeleteAndRedownload),
            "status": .string("started")
        ]
        proofRequestedFields.merge(
            WhisperDeviceProofPolicyFields.automationFields(
                learnedPolicy,
                usesWordVADRefinement: usesWordVADRefinement
            ),
            uniquingKeysWith: { _, new in new }
        )
        proofLogger.log(
            "whisper_device_proof_requested",
            fields: proofRequestedFields
        )

        whisperDeviceProofTask = Task { [weak self] in
            await self?.performWhisperDeviceProof(
                request: request,
                proofLogger: proofLogger
            )
        }
    }

    private func performWhisperDeviceProof(
        request: WhisperDeviceProofRunRequest,
        proofLogger: WhisperDeviceProofFileEventLogger
    ) async {
        defer { whisperDeviceProofTask = nil }
        do {
            let result = try await WhisperDeviceProofRunner().run(
                request: request,
                eventLogger: proofLogger
            )
            try Task.checkCancellation()
            applySpeechAutoCaptionSegments(
                result.segments,
                sourceLabel: result.sourceLabel,
                provenances: [result.subtitlePolicyProvenance]
            )
            let fields = Self.whisperDeviceProofCompletionFields(
                result: result,
                proofLogURL: proofLogger.outputURL
            )
            logAutomation("whisper_device_proof_completed", fields: fields)
            proofLogger.log("whisper_device_proof_completed", fields: fields)
        } catch is CancellationError {
            return
        } catch {
            let fields: [String: AutomationLogValue] = [
                "error": .string(String(describing: error)),
                "status": .string("failed")
            ]
            statusMessage = "Whisper proof failed."
            logAutomation("whisper_device_proof_failed", fields: fields)
            proofLogger.log("whisper_device_proof_failed", fields: fields)
        }
    }

    private static func whisperDeviceProofCompletionFields(
        result: WhisperDeviceProofRunResult,
        proofLogURL: URL
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "source": .string(result.sourceLabel),
            "segment_count": .int(result.segmentCount),
            "first_start": .double(result.firstStart),
            "last_end": .double(result.lastEnd),
            "real_time_factor": .double(result.realTimeFactor ?? -1),
            "elapsed_sec": .double(result.elapsedSeconds),
            "model_folder": .string(result.modelFolderName),
            "model_checksum": .string(result.modelChecksum),
            "redownload_checksum": .string(result.redownloadChecksum ?? ""),
            "audio_filename": .string(result.audioFileName),
            "audio_sample_rate": .int(result.audioSampleRate),
            "audio_channel_count": .int(result.audioChannelCount),
            "audio_preprocessing_mode": .string(result.audioPreprocessingMetrics.mode.rawValue),
            "audio_preprocessing_input_rms_dbfs": .double(result.audioPreprocessingMetrics.inputRMSDBFS),
            "audio_preprocessing_output_rms_dbfs": .double(result.audioPreprocessingMetrics.outputRMSDBFS),
            "audio_preprocessing_input_peak_dbfs": .double(result.audioPreprocessingMetrics.inputPeakDBFS),
            "audio_preprocessing_output_peak_dbfs": .double(result.audioPreprocessingMetrics.outputPeakDBFS),
            "audio_preprocessing_gain_db": .double(result.audioPreprocessingMetrics.appliedGainDB),
            "audio_preprocessing_limiter_guard": .string(result.audioPreprocessingMetrics.limiterGuardApplied ? "true" : "false"),
            "proof_log_filename": .string(proofLogURL.lastPathComponent),
            "status": .string("ok")
        ]
        fields.merge(
            WhisperDeviceProofPolicyFields.automationFields(
                result.learnedPolicy,
                usesWordVADRefinement: result.usesWordVADRefinement
            ),
            uniquingKeysWith: { _, new in new }
        )
        return fields
    }

    private static func whisperDeviceProofMediaURL(
        environment: [String: String],
        fileManager: FileManager
    ) -> URL {
        if let path = environment["TAPTION_WHISPER_DEVICE_PROOF_MEDIA_PATH"],
           !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: path)
        }
        let filename = environment["TAPTION_WHISPER_DEVICE_PROOF_MEDIA_FILENAME"] ?? "taption-heydealer-first180s.mp4"
        return documentsDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperProof", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    private static func whisperDeviceProofLogURL(
        environment: [String: String],
        fileManager: FileManager
    ) -> URL {
        let filename = environment["TAPTION_WHISPER_DEVICE_PROOF_LOG_FILENAME"] ?? "whisper-device-proof.jsonl"
        return documentsDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperProof", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    private static func whisperDeviceProofModelBaseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL
            .appendingPathComponent("WhisperModels", isDirectory: true)
            .appendingPathComponent("DeviceProof", isDirectory: true)
    }

    private static func documentsDirectory(fileManager: FileManager) -> URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private static func environmentFlag(
        _ key: String,
        in environment: [String: String],
        defaultValue: Bool = false
    ) -> Bool {
        guard let value = environment[key] else { return defaultValue }
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "y", "on":
            return true
        case "0", "false", "no", "n", "off":
            return false
        default:
            return defaultValue
        }
    }
}
