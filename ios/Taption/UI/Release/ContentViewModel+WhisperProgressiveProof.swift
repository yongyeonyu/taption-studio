import AVFoundation
import CryptoKit
import CoreGraphics
import Foundation
import TaptionSpeechRuntimeKit
import UIKit

nonisolated enum WhisperProgressiveProofMetricPolicy {
    static func oneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    static func subtitleDurationStats(in segments: [SubtitleSegment]) -> WhisperProgressiveSubtitleDurationStats {
        let durations = segments
            .filter { !$0.isGap }
            .map { max(0, $0.end - $0.start) }
            .sorted()
        guard !durations.isEmpty else {
            return WhisperProgressiveSubtitleDurationStats(
                rowCount: 0,
                total: 0,
                minimum: 0,
                p50: 0,
                p95: 0,
                maximum: 0,
                shortRowCount: 0,
                longRowCount: 0
            )
        }
        let minimumDuration = WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec
        let maximumDuration = WhisperSubtitlePackagingProfile.koreanInitial.hardMaxDurationSec
        return WhisperProgressiveSubtitleDurationStats(
            rowCount: durations.count,
            total: durations.reduce(0, +),
            minimum: durations.first ?? 0,
            p50: percentile(durations, 0.50),
            p95: percentile(durations, 0.95),
            maximum: durations.last ?? 0,
            shortRowCount: durations.filter { $0 < minimumDuration - 0.001 }.count,
            longRowCount: durations.filter { $0 > maximumDuration + 0.001 }.count
        )
    }

    static func progressIsVisible(fraction: Double) -> Bool {
        fraction.isFinite && fraction >= 0 && fraction <= 1
    }

    static func progressiveUpdateCount(visibleDraftSnapshotCount: Int) -> Int {
        max(0, visibleDraftSnapshotCount - 1)
    }

    static func percentile(_ sortedValues: [Double], _ percentile: Double) -> Double {
        guard !sortedValues.isEmpty else { return 0 }
        let clamped = max(0, min(1, percentile))
        let index = min(
            sortedValues.count - 1,
            max(0, Int(ceil(clamped * Double(sortedValues.count))) - 1)
        )
        return sortedValues[index]
    }
}

nonisolated struct WhisperProgressiveSubtitleDurationStats: Equatable {
    let rowCount: Int
    let total: TimeInterval
    let minimum: TimeInterval
    let p50: TimeInterval
    let p95: TimeInterval
    let maximum: TimeInterval
    let shortRowCount: Int
    let longRowCount: Int
}

nonisolated enum WhisperProgressiveProofAuditPolicy {
    static let editedTextHashAlgorithm = "sha256_utf8"

    static func textHash(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func dataHash(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func utf8ByteCount(_ text: String) -> Int {
        Data(text.utf8).count
    }

    static func normalizedLocaleIdentifier(_ identifier: String?, defaultValue: String = "ko-KR") -> String {
        let trimmed = identifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? defaultValue : trimmed
    }

    static func languageCode(localeIdentifier: String, override: String? = nil) -> String {
        let trimmedOverride = override?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedOverride.isEmpty {
            return trimmedOverride.lowercased()
        }
        let trimmedLocale = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = trimmedLocale.split(whereSeparator: { $0 == "-" || $0 == "_" }).first
        return head.map { String($0).lowercased() } ?? "unknown"
    }

    static func identityFields(
        environment: [String: String],
        mediaURL: URL,
        localeIdentifier: String
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "locale": .string(localeIdentifier),
            "language_code": .string(languageCode(
                localeIdentifier: localeIdentifier,
                override: environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LANGUAGE_CODE"]
                    ?? environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LANGUAGE"]
            )),
            "media_filename": .string(mediaURL.lastPathComponent)
        ]

        appendStringField(
            "media_sha256",
            environmentKey: "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_SHA256",
            environment: environment,
            fields: &fields
        )
        appendStringField(
            "media_ownership",
            environmentKey: "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_OWNERSHIP",
            environment: environment,
            fields: &fields
        )
        appendStringField(
            "clip_id",
            environmentKey: "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CLIP_ID",
            environment: environment,
            fields: &fields
        )
        appendStringField(
            "proof_run_id",
            environmentKey: "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_RUN_ID",
            environment: environment,
            fields: &fields
        )
        appendIntField(
            "media_byte_count",
            environmentKeys: [
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_BYTE_COUNT",
                "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_BYTES"
            ],
            environment: environment,
            fields: &fields
        )
        return fields
    }

    private static func appendStringField(
        _ field: String,
        environmentKey: String,
        environment: [String: String],
        fields: inout [String: AutomationLogValue]
    ) {
        let value = environment[environmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !value.isEmpty {
            fields[field] = .string(value)
        }
    }

    private static func appendIntField(
        _ field: String,
        environmentKeys: [String],
        environment: [String: String],
        fields: inout [String: AutomationLogValue]
    ) {
        for key in environmentKeys {
            let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let count = Int(value) {
                fields[field] = .int(count)
                return
            }
        }
    }
}

private struct WhisperProgressiveProofEditAudit {
    let segmentID: UUID
    let editedTextHash: String
    let editedTextUTF8ByteCount: Int
}

private struct WhisperProgressiveProofInteractiveSample {
    let editAudit: WhisperProgressiveProofEditAudit
    let fields: [String: AutomationLogValue]
    let editElapsedMilliseconds: Double
    let seekElapsedMilliseconds: Double
    let playbackToggleElapsedMilliseconds: Double
    let playbackToggleStartCommandElapsedMilliseconds: Double
    let playbackFrameProgressWaitElapsedMilliseconds: Double
    let mainActorHeartbeat: WhisperProgressiveProofMainActorHeartbeatSummary
    let playbackWasReady: Bool
    let playbackFrameDelta: Int
    let playbackTimeDeltaSeconds: Double
    let playbackProgressed: Bool
}

private struct WhisperProgressiveProofMainActorHeartbeatSummary {
    let sampleCount: Int
    let intervalMs: Double
    let samplesMS: [Double]
    let p50Ms: Double
    let p95Ms: Double
    let maxMs: Double
}

private struct WhisperProgressiveProofResourceSample {
    let resource: PlaybackResourceSample
    let batteryLevel: Double?
    let batteryState: UIDevice.BatteryState
    let thermalState: ProcessInfo.ThermalState
}

private struct WhisperProgressiveProofSTT2BenchmarkResult {
    let fields: [String: AutomationLogValue]
    let rows: [WhisperRecognitionDraftRow]
}

private struct WhisperProgressiveProofSTT2PrewarmResult {
    let modelURL: URL
    let downloadElapsed: TimeInterval
    let prepareElapsed: TimeInterval
    let whisperKitPrepareElapsed: TimeInterval
    let cacheHit: Bool
}

private struct WhisperProgressiveProofTranscriptArtifact {
    let textURL: URL
    let timedURL: URL
    let rowCount: Int
    let textByteCount: Int
    let textSHA256: String
    let timedByteCount: Int
    let timedSHA256: String
}

extension ContentViewModel {
    private static var didStartWhisperProgressiveProof = false

    func runWhisperProgressiveProofIfRequested(environment: [String: String]) {
        guard Self.progressiveEnvironmentFlag("TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF", in: environment) else { return }
        guard !Self.didStartWhisperProgressiveProof else {
            logAutomation(
                "whisper_progressive_proof_ignored",
                fields: ["reason": .string("already_started")]
            )
            return
        }
        Self.didStartWhisperProgressiveProof = true

        let fileManager = FileManager.default
        let proofLogURL = Self.whisperProgressiveProofLogURL(environment: environment, fileManager: fileManager)
        let proofLogger = WhisperDeviceProofFileEventLogger(outputURL: proofLogURL)
        do {
            try proofLogger.reset()
        } catch {
            logAutomation(
                "whisper_progressive_proof_failed",
                fields: [
                    "stage": .string("proof_log_reset"),
                    "error": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
            return
        }

        let mediaURL = Self.whisperProgressiveProofMediaURL(environment: environment, fileManager: fileManager)
        let modelBaseURL = Self.whisperProgressiveProofModelBaseURL(fileManager: fileManager)
        let scratchURL = TaptionTemporaryWorkspace
            .voiceDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperProgressiveProof", isDirectory: true)
        let windowStrategy = WhisperRecognitionWindowStrategyID.normalized(
            environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_WINDOW_STRATEGY"]
        ) ?? .defaultStrategy
        let duration = Self.environmentDouble(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_DURATION",
            in: environment,
            defaultValue: 60
        )
        let windowDuration = Self.environmentDouble(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_WINDOW",
            in: environment,
            defaultValue: windowStrategy.defaultWindowDuration
        )
        let proofModelID = Self.whisperProgressiveProofModelID(environment: environment)
        let proofModelDescriptor = WhisperRecognitionModelCatalog.descriptor(for: proofModelID)
        let proofSTT2ModelID = Self.whisperProgressiveProofSTT2ModelID(environment: environment)
        let profile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: DeviceResourceManager.currentProfile(),
            modelID: proofModelID,
            duration: duration
        )
        let shouldSimulateEdit = Self.progressiveEnvironmentFlag(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_SIMULATE_EDIT",
            in: environment,
            defaultValue: true
        )
        let prewarmBeforeTimer = Self.progressiveEnvironmentFlag(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_PREWARM_BEFORE_TIMER",
            in: environment,
            defaultValue: false
        )
        let cancelAfterVisibleDraft = Self.progressiveEnvironmentFlag(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_CANCEL_AFTER_VISIBLE_DRAFT",
            in: environment,
            defaultValue: false
        )
        let stt2CandidateEnabled = Self.progressiveEnvironmentFlag(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_CANDIDATE_ENABLED",
            in: environment,
            defaultValue: false
        )
        let executeSTT2CandidateBenchmark = Self.progressiveEnvironmentFlag(
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_EXECUTE_STT2_CANDIDATE",
            in: environment,
            defaultValue: false
        )
        let vadWindowPolicy = Self.whisperProgressiveProofVADWindowPolicy(environment: environment)
        let preprocessingMode = Self.whisperProgressiveProofPreprocessingMode(environment: environment)
        let locale = WhisperProgressiveProofAuditPolicy.normalizedLocaleIdentifier(
            environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LOCALE"]
        )
        let auditFields = WhisperProgressiveProofAuditPolicy.identityFields(
            environment: environment,
            mediaURL: mediaURL,
            localeIdentifier: locale
        )
        whisperProgressiveProtectedRanges.removeAll()
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        pendingWhisperProgressiveSnapshot = nil
        pendingSpeechAutoCaptionReplacement = nil
        prepareWhisperProgressiveProofMediaPreview(mediaURL: mediaURL, duration: duration)

        var startedFields: [String: AutomationLogValue] = [
            "media_filename": .string(mediaURL.lastPathComponent),
            "proof_log_filename": .string(proofLogURL.lastPathComponent),
            "duration_sec": .double(duration),
            "window_sec": .double(windowDuration),
            "window_strategy": .string(windowStrategy.rawValue),
            "first_stable_window_sec": .double(profile.firstStableWindowDuration),
            "worker_count": .int(profile.transcriptionWorkerCount),
            "model_id": .string(proofModelID.rawValue),
            "runtime_variant": .string(proofModelDescriptor?.runtimeVariant ?? ""),
            "runtime_download_supported": .bool(proofModelDescriptor?.isRuntimeDownloadSupported == true),
            "proof_allows_unsupported_runtime_variant": .bool(true),
            "audio_preprocessing_mode_requested": .string(preprocessingMode.rawValue),
            "simulate_user_edit": .bool(shouldSimulateEdit),
            "proof_prewarm_before_timer": .bool(prewarmBeforeTimer),
            "proof_cancel_after_visible_draft": .bool(cancelAfterVisibleDraft),
            "stt2_execute_candidate_benchmark": .bool(executeSTT2CandidateBenchmark),
            "playback_preview_ready": .bool(player != nil),
            "idle_timer_disabled_for_proof": .bool(true),
            "status": .string("started")
        ]
        startedFields.merge(auditFields, uniquingKeysWith: { _, new in new })
        startedFields.merge(
            Self.whisperProgressiveProofVADPolicyFields(vadWindowPolicy),
            uniquingKeysWith: { _, new in new }
        )
        startedFields.merge(
            Self.whisperProgressiveProofSTT2Fields(
                candidateEnabled: stt2CandidateEnabled,
                stt1Status: "running",
                stt2ModelID: proofSTT2ModelID
            ),
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_progressive_proof_requested", fields: startedFields)
        proofLogger.log("whisper_progressive_proof_requested", fields: startedFields)

        whisperProgressiveProofTask = Task { [weak self] in
            let previousIdleTimerDisabled = await MainActor.run {
                let previous = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
                return previous
            }
            defer {
                Task { @MainActor [weak self] in
                    UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
                    self?.whisperProgressiveProofTask = nil
                }
            }
            await self?.performWhisperProgressiveProof(
                mediaURL: mediaURL,
                modelBaseURL: modelBaseURL,
                modelID: proofModelID,
                scratchURL: scratchURL,
                duration: duration,
                windowDuration: windowDuration,
                windowStrategy: windowStrategy,
                localeIdentifier: locale,
                auditFields: auditFields,
                performanceProfile: profile,
                preprocessingMode: preprocessingMode,
                shouldSimulateEdit: shouldSimulateEdit,
                prewarmBeforeTimer: prewarmBeforeTimer,
                cancelAfterVisibleDraft: cancelAfterVisibleDraft,
                vadWindowPolicy: vadWindowPolicy,
                stt2CandidateEnabled: stt2CandidateEnabled,
                executeSTT2CandidateBenchmark: executeSTT2CandidateBenchmark,
                stt2ModelID: proofSTT2ModelID,
                proofLogURL: proofLogURL,
                proofLogger: proofLogger
            )
        }
    }

    private func performWhisperProgressiveProof(
        mediaURL: URL,
        modelBaseURL: URL,
        modelID: WhisperRecognitionModelID,
        scratchURL: URL,
        duration: TimeInterval,
        windowDuration: TimeInterval,
        windowStrategy: WhisperRecognitionWindowStrategyID,
        localeIdentifier: String,
        auditFields: [String: AutomationLogValue],
        performanceProfile: WhisperRecognitionPerformanceProfile,
        preprocessingMode: WhisperAudioPreprocessingMode,
        shouldSimulateEdit: Bool,
        prewarmBeforeTimer: Bool,
        cancelAfterVisibleDraft: Bool,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID,
        stt2CandidateEnabled: Bool,
        executeSTT2CandidateBenchmark: Bool,
        stt2ModelID: WhisperRecognitionModelID,
        proofLogURL: URL,
        proofLogger: WhisperDeviceProofFileEventLogger
    ) async {
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            languageTag: localeIdentifier,
            requestedLoRA: true,
            requestedDL: true
        )
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveInteractiveEditActiveUntilUptime = nil
        defer {
            whisperProgressiveInteractiveEditActiveUntilUptime = nil
        }
        do {
            try Task.checkCancellation()
            let proofResourceStart = Self.whisperProgressiveProofResourceSample()
            let coldStartedUptime = prewarmBeforeTimer ? nil : ProcessInfo.processInfo.systemUptime
            let runtime = WhisperKitRecognitionRuntime()
            let install = try await runtime.downloadModelForProgressiveProof(
                modelID,
                downloadBase: modelBaseURL
            )
            try Task.checkCancellation()
            guard let modelURL = install.localURL else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            let stt2DedicatedRuntime = WhisperKitRecognitionRuntime()
            let stt2DedicatedPrewarmTask = startWhisperProgressiveProofSTT2CandidatePrewarm(
                runtime: stt2DedicatedRuntime,
                modelBaseURL: modelBaseURL,
                enabled: stt2CandidateEnabled && executeSTT2CandidateBenchmark,
                modelID: stt2ModelID,
                proofLogger: proofLogger
            )
            defer { stt2DedicatedPrewarmTask?.cancel() }
            let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
            let startedUptime: TimeInterval
            let modelPreparedUptime: TimeInterval
            let modelPrepareElapsed: TimeInterval
            let proofTimingBaseline: String
            let prestartPrepareElapsed: TimeInterval?
            let whisperKitPrepare: WhisperKitRecognitionPreparationResult
            if prewarmBeforeTimer {
                let prestartPrepareStarted = ProcessInfo.processInfo.systemUptime
                whisperKitPrepare = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                prestartPrepareElapsed = max(
                    0,
                    ProcessInfo.processInfo.systemUptime - prestartPrepareStarted
                )
                let prewarmFields: [String: AutomationLogValue] = [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(descriptor?.runtimeVariant ?? ""),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "prestart_prepare_elapsed_sec": .double(prestartPrepareElapsed ?? 0),
                    "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                    "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                    "proof_timing_baseline": .string("post_prepare_start"),
                    "status": .string("ok")
                ]
                logAutomation("whisper_progressive_proof_prewarm_completed", fields: prewarmFields)
                proofLogger.log("whisper_progressive_proof_prewarm_completed", fields: prewarmFields)
                startedUptime = ProcessInfo.processInfo.systemUptime
                modelPreparedUptime = startedUptime
                modelPrepareElapsed = 0
                proofTimingBaseline = "post_prepare_start"
                let placeholderFields = installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "proof_started",
                    startedUptime: startedUptime
                )
                proofLogger.log("whisper_progressive_placeholder_timeline_installed", fields: placeholderFields)
            } else {
                prestartPrepareElapsed = nil
                proofTimingBaseline = "cold_start"
                startedUptime = coldStartedUptime ?? ProcessInfo.processInfo.systemUptime
                let placeholderFields = installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "proof_started",
                    startedUptime: startedUptime
                )
                proofLogger.log("whisper_progressive_placeholder_timeline_installed", fields: placeholderFields)
                whisperKitPrepare = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                modelPreparedUptime = ProcessInfo.processInfo.systemUptime
                modelPrepareElapsed = modelPreparedUptime - startedUptime
            }
            if shouldSimulateEdit {
                markWhisperProgressiveInteractiveEditActive(
                    duration: max(10, windowDuration + 5)
                )
            }
            let sharedClipAudioCache = try await Self.prepareWhisperRecognitionSharedClipAudioCache(
                mediaURL: mediaURL,
                duration: duration,
                scratchDirectory: scratchURL,
                preprocessingMode: preprocessingMode
            )
            try Task.checkCancellation()
            defer { Self.removeWhisperRecognitionTemporaryAudio(sharedClipAudioCache.audioResult) }
            let vadPlan = vadWindowPolicy == .disabled
                ? Self.whisperRecognitionDisabledVADWindowPlan(duration: duration)
                : await prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: mediaURL,
                    duration: duration,
                    sharedClipAudioCache: sharedClipAudioCache,
                    vadWindowPolicy: vadWindowPolicy
                )
            try Task.checkCancellation()
            let stream = await runtime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: scratchURL,
                duration: duration,
                windowDuration: windowDuration,
                localeIdentifier: localeIdentifier,
                decoderLanguageCode: localeIdentifier
                    .split(separator: "-")
                    .first
                    .map(String.init),
                modelID: modelID,
                sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
                performanceProfile: performanceProfile,
                windowStrategy: windowStrategy,
                preprocessingMode: preprocessingMode,
                vadSpeechRanges: vadPlan.speechRanges,
                vadWindowPolicy: vadWindowPolicy,
                vadElapsed: vadPlan.elapsed,
                cachedClipAudioResult: sharedClipAudioCache.audioResult,
                cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
                usesLanguagePackagingPolicy: learnedPolicy.effectiveLoRA,
                usesLearnedDLTiming: learnedPolicy.effectiveDL,
                usesWordVADRefinement: true,
                resourceGovernorStateProvider: { [weak self] in
                    guard let self else { return .idle }
                    let editActive = self.timelineDragSession != nil
                        || self.whisperProgressiveInteractiveEditIsActiveForProof()
                    return WhisperRecognitionResourceGovernorState(
                        playbackActive: self.isPlaying || self.playbackController.isPlaying,
                        editActive: editActive,
                        memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
                    )
                }
            )
            var didSimulateEdit = false
            var snapshotCount = 0
            var visibleDraftSnapshotCount = 0
            var maxOneLineViolationCount = 0
            var previousSnapshotUptime: TimeInterval?
            var firstStableLatency: TimeInterval?
            var recognitionFirstStableLatency: TimeInterval?
            var firstVisibleDraftLatency: TimeInterval?
            var recognitionFirstVisibleDraftLatency: TimeInterval?
            var lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
            var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
            var editAudit: WhisperProgressiveProofEditAudit?
            var editElapsedSamples: [Double] = []
            var seekElapsedSamples: [Double] = []
            var playbackToggleElapsedSamples: [Double] = []
            var playbackToggleStartCommandElapsedSamples: [Double] = []
            var playbackFrameProgressWaitElapsedSamples: [Double] = []
            var mainActorHeartbeatP95Samples: [Double] = []
            var mainActorHeartbeatMaxSamples: [Double] = []
            var mainActorHeartbeatSampleCountMax = 0
            var playbackReadySamples: [Bool] = []
            var playbackFrameDeltaSamples: [Int] = []
            var playbackTimeDeltaSamples: [Double] = []
            var playbackProgressedSamples: [Bool] = []
            for try await packet in stream {
                try Task.checkCancellation()
                snapshotCount += 1
                lastPacket = packet
                lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
                let subtitlesBeforeApply = subtitles
                let snapshotMainActorPublishStarted = ProcessInfo.processInfo.systemUptime
                applyWhisperProgressiveSnapshot(packet)
                let snapshotMainActorPublishElapsedMS = max(
                    0,
                    (ProcessInfo.processInfo.systemUptime - snapshotMainActorPublishStarted) * 1_000
                )
                let subtitlePatchFields = Self.whisperProgressiveProofSubtitlePatchFields(
                    previous: subtitlesBeforeApply,
                    current: subtitles
                )
                let snapshotUptime = ProcessInfo.processInfo.systemUptime
                let proofElapsed = snapshotUptime - startedUptime
                let recognitionElapsed = snapshotUptime - modelPreparedUptime
                let publishInterval = snapshotUptime - (previousSnapshotUptime ?? startedUptime)
                previousSnapshotUptime = snapshotUptime
                let oneLineViolationCount = WhisperProgressiveProofMetricPolicy.oneLineViolationCount(in: subtitles)
                let progressVisible = WhisperProgressiveProofMetricPolicy.progressIsVisible(
                    fraction: packet.progress.fraction
                )
                let recognizedSubtitleCount = subtitles.filter { !$0.isGap }.count
                let placeholderGapCount = subtitles.filter {
                    $0.isGap && $0.source == Self.whisperProgressivePlaceholderSourceLabel
                }.count
                let placeholderGapCoverage = subtitles
                    .filter { $0.isGap && $0.source == Self.whisperProgressivePlaceholderSourceLabel }
                    .reduce(0) { partial, segment in partial + max(0, segment.end - segment.start) }
                let hasVisibleDraft = recognizedSubtitleCount > 0
                let hasStableDraft = packet.snapshot.rows.contains { row in
                    switch row.state {
                    case .stableDraft, .userEdited, .finalized:
                        return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    case .pending, .recognizing, .failedRange:
                        return false
                    }
                }
                maxOneLineViolationCount = max(maxOneLineViolationCount, oneLineViolationCount)
                if hasVisibleDraft {
                    visibleDraftSnapshotCount += 1
                    if firstVisibleDraftLatency == nil {
                        firstVisibleDraftLatency = proofElapsed
                        recognitionFirstVisibleDraftLatency = recognitionElapsed
                    }
                }
                if hasStableDraft, firstStableLatency == nil {
                    firstStableLatency = proofElapsed
                    recognitionFirstStableLatency = recognitionElapsed
                }
                if shouldSimulateEdit,
                   !didSimulateEdit,
                   let first = subtitles.first(where: { !$0.isGap }) {
                    let sample = try await performWhisperProgressiveInteractiveProofSample(
                        segment: first,
                        packet: packet
                    )
                    try Task.checkCancellation()
                    editAudit = sample.editAudit
                    editElapsedSamples.append(sample.editElapsedMilliseconds)
                    seekElapsedSamples.append(sample.seekElapsedMilliseconds)
                    playbackToggleElapsedSamples.append(sample.playbackToggleElapsedMilliseconds)
                    playbackReadySamples.append(sample.playbackWasReady)
                    if sample.playbackWasReady {
                        playbackToggleStartCommandElapsedSamples.append(
                            sample.playbackToggleStartCommandElapsedMilliseconds
                        )
                        playbackFrameProgressWaitElapsedSamples.append(
                            sample.playbackFrameProgressWaitElapsedMilliseconds
                        )
                    }
                    if sample.mainActorHeartbeat.sampleCount > 0 {
                        mainActorHeartbeatP95Samples.append(sample.mainActorHeartbeat.p95Ms)
                        mainActorHeartbeatMaxSamples.append(sample.mainActorHeartbeat.maxMs)
                        mainActorHeartbeatSampleCountMax = max(
                            mainActorHeartbeatSampleCountMax,
                            sample.mainActorHeartbeat.sampleCount
                        )
                    }
                    playbackFrameDeltaSamples.append(sample.playbackFrameDelta)
                    playbackTimeDeltaSamples.append(sample.playbackTimeDeltaSeconds)
                    playbackProgressedSamples.append(sample.playbackProgressed)
                    didSimulateEdit = true
                    logAutomation("whisper_progressive_proof_user_edit_simulated", fields: sample.fields)
                    proofLogger.log("whisper_progressive_proof_user_edit_simulated", fields: sample.fields)
                }
                var fields = Self.whisperProgressiveProofSnapshotFields(
                    packet: packet,
                    subtitleCount: subtitles.count,
                    protectedCount: whisperProgressiveProtectedRanges.count,
                    proofElapsed: proofElapsed,
                    recognitionElapsed: recognitionElapsed,
                    stablePublishInterval: publishInterval,
                    visibleDraftSnapshotCount: visibleDraftSnapshotCount,
                    oneLineViolationCount: oneLineViolationCount,
                    progressVisible: progressVisible,
                    firstStableLatency: firstStableLatency,
                    recognitionFirstStableLatency: recognitionFirstStableLatency,
                    firstVisibleDraftLatency: firstVisibleDraftLatency,
                    recognitionFirstVisibleDraftLatency: recognitionFirstVisibleDraftLatency,
                    recognizedSubtitleCount: recognizedSubtitleCount,
                    placeholderGapCount: placeholderGapCount,
                    placeholderGapCoverage: placeholderGapCoverage,
                    placeholderLatency: whisperProgressivePlaceholderLatency()
                )
                fields.merge(subtitlePatchFields, uniquingKeysWith: { _, new in new })
                fields.merge(whisperProgressiveLatestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
                fields["snapshot_main_actor_publish_elapsed_ms"] = .double(snapshotMainActorPublishElapsedMS)
                if let editAudit {
                    fields.merge(
                        whisperProgressiveProofEditAuditFields(editAudit),
                        uniquingKeysWith: { _, new in new }
                    )
                }
                proofLogger.log("whisper_progressive_review_snapshot", fields: fields)
                if cancelAfterVisibleDraft, hasVisibleDraft, !packet.isFinal {
                    let cancelledAt = ProcessInfo.processInfo.systemUptime
                    let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "proof_cancelled")
                    let proofResourceBeforeCacheRelease = Self.whisperProgressiveProofResourceSample()
                    let runtimeCacheReleaseFields = await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                        modelURL: modelURL,
                        memoryPressureStage: proofResourceBeforeCacheRelease.resource.pressureStage,
                        trigger: "progressive_proof_cancelled",
                        runtime: runtime
                    )
                    let runtimeCacheReleased: Bool
                    if case let .bool(value)? = runtimeCacheReleaseFields["whisperkit_runtime_cache_released"] {
                        runtimeCacheReleased = value
                    } else {
                        runtimeCacheReleased = false
                    }
                    let proofResourceEnd = runtimeCacheReleased
                        ? Self.whisperProgressiveProofResourceSample()
                        : proofResourceBeforeCacheRelease
                    var cancelFields: [String: AutomationLogValue] = [
                        "model_id": .string(modelID.rawValue),
                        "runtime_variant": .string(descriptor?.runtimeVariant ?? ""),
                        "snapshot_count": .int(snapshotCount),
                        "visible_draft_snapshot_count": .int(visibleDraftSnapshotCount),
                        "recognized_subtitle_count": .int(recognizedSubtitleCount),
                        "subtitle_count_before_cleanup": .int(subtitles.count + removedTemporaryRows),
                        "removed_temporary_row_count": .int(removedTemporaryRows),
                        "proof_elapsed_sec": .double(max(0, cancelledAt - startedUptime)),
                        "recognition_elapsed_sec": .double(max(0, cancelledAt - modelPreparedUptime)),
                        "first_visible_draft_latency_sec": .double(firstVisibleDraftLatency ?? 0),
                        "recognition_first_visible_draft_latency_sec": .double(recognitionFirstVisibleDraftLatency ?? 0),
                        "proof_prewarm_before_timer": .bool(prewarmBeforeTimer),
                        "proof_timing_baseline": .string(proofTimingBaseline),
                        "prestart_prepare_elapsed_sec": .double(prestartPrepareElapsed ?? 0),
                        "model_prepare_elapsed_sec": .double(modelPrepareElapsed),
                        "cancellation_status": .string("measured_ok"),
                        "cancellation_trigger": .string("visible_draft"),
                        "recognition_stream_active_at_cancel": .bool(true),
                        "cancelled_packet_sequence": .int(packet.sequence),
                        "cancelled_packet_is_final": .bool(packet.isFinal),
                        "status": .string("cancelled")
                    ]
                    cancelFields.merge(
                        Self.whisperProgressiveProofSTT2Fields(
                            candidateEnabled: stt2CandidateEnabled,
                            stt1Status: "cancelled",
                            stt2ModelID: stt2ModelID
                        ),
                        uniquingKeysWith: { _, new in new }
                    )
                    cancelFields.merge(
                        Self.whisperProgressiveProofResourceFields(
                            start: proofResourceStart,
                            end: proofResourceEnd
                        ),
                        uniquingKeysWith: { _, new in new }
                    )
                    cancelFields.merge(runtimeCacheReleaseFields, uniquingKeysWith: { _, new in new })
                    cancelFields["whisperkit_runtime_cache_release_memory_pressure_stage_before"] =
                        .string(proofResourceBeforeCacheRelease.resource.pressureStage)
                    cancelFields.merge(auditFields, uniquingKeysWith: { _, new in new })
                    statusMessage = "Auto Caption proof cancelled."
                    logAutomation("whisper_progressive_proof_cancelled", fields: cancelFields)
                    proofLogger.log("whisper_progressive_proof_cancelled", fields: cancelFields)
                    return
                }
            }
            let progressiveUpdateCount = WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(
                visibleDraftSnapshotCount: visibleDraftSnapshotCount
            )
            let stt2BenchmarkResult: WhisperProgressiveProofSTT2BenchmarkResult
            if stt2CandidateEnabled && executeSTT2CandidateBenchmark {
                stt2BenchmarkResult = try await performWhisperProgressiveProofSTT2CandidateBenchmark(
                    runtime: stt2DedicatedRuntime,
                    dedicatedPrewarmTask: stt2DedicatedPrewarmTask,
                    mediaURL: mediaURL,
                    modelBaseURL: modelBaseURL,
                    scratchURL: scratchURL,
                    duration: duration,
                    windowDuration: windowDuration,
                    localeIdentifier: localeIdentifier,
                    performanceProfile: performanceProfile,
                    preprocessingMode: preprocessingMode,
                    vadSpeechRanges: vadPlan.speechRanges,
                    vadElapsed: vadPlan.elapsed,
                    vadWindowPolicy: vadWindowPolicy,
                    cachedClipAudioResult: sharedClipAudioCache.audioResult,
                    cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
                    modelID: stt2ModelID,
                    proofLogger: proofLogger
                )
                try Task.checkCancellation()
            } else {
                stt2BenchmarkResult = WhisperProgressiveProofSTT2BenchmarkResult(fields: [:], rows: [])
            }
            let hypothesisTranscriptArtifact = try? Self.writeWhisperProgressiveProofTranscriptArtifacts(
                rows: lastPacket?.snapshot.rows ?? [],
                proofLogURL: proofLogURL
            )
            // D-4: one monotonic baseline for the whole proof run. The wall
            // clock duplicate that used to produce this number could step
            // independently of every other elapsed field in the same record.
            let elapsed = max(0, ProcessInfo.processInfo.systemUptime - startedUptime)
            let proofResourceBeforeCacheRelease = Self.whisperProgressiveProofResourceSample()
            let runtimeCacheReleaseFields = await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                modelURL: modelURL,
                memoryPressureStage: proofResourceBeforeCacheRelease.resource.pressureStage,
                trigger: "progressive_proof_completed",
                runtime: runtime
            )
            try Task.checkCancellation()
            let runtimeCacheReleased: Bool
            if case let .bool(value)? = runtimeCacheReleaseFields["whisperkit_runtime_cache_released"] {
                runtimeCacheReleased = value
            } else {
                runtimeCacheReleased = false
            }
            let proofResourceEnd = runtimeCacheReleased
                ? Self.whisperProgressiveProofResourceSample()
                : proofResourceBeforeCacheRelease
            let modelInstallActualByteCount = try? WhisperRecognitionModelChecksum.byteCount(
                for: modelURL,
                excludingRelativePaths: [WhisperKitRecognitionRuntime.modelInstallInfoFilename]
            )
            var fields: [String: AutomationLogValue] = [
                "snapshot_count": .int(snapshotCount),
                "visible_draft_snapshot_count": .int(visibleDraftSnapshotCount),
                "progressive_update_count": .int(progressiveUpdateCount),
                "subtitle_count": .int(subtitles.count),
                "recognized_subtitle_count": .int(subtitles.filter { !$0.isGap }.count),
                "placeholder_gap_count": .int(subtitles.filter { $0.isGap && $0.source == Self.whisperProgressivePlaceholderSourceLabel }.count),
                "protected_row_count": .int(whisperProgressiveProtectedRanges.count),
                "one_line_violation_count": .int(maxOneLineViolationCount),
                "progress_visible": .bool(snapshotCount > 0),
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(descriptor?.runtimeVariant ?? ""),
                "model_prepare_elapsed_sec": .double(modelPrepareElapsed),
                "model_install_checksum_source": .string(install.checksumSource ?? ""),
                "model_install_checksum_algorithm": .string(WhisperRecognitionModelChecksum.algorithm),
                "model_install_actual_checksum": .string(install.checksum ?? ""),
                "model_install_actual_byte_count": .int(modelInstallActualByteCount ?? 0),
                "model_install_local_path": .string(modelURL.path),
                "model_install_local_path_tail": .string(modelURL.lastPathComponent),
                "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                "model_prepare_includes_whisperkit_load": .bool(!prewarmBeforeTimer),
                "prestart_prepare_includes_whisperkit_load": .bool(prewarmBeforeTimer),
                "proof_prewarm_before_timer": .bool(prewarmBeforeTimer),
                "proof_timing_baseline": .string(proofTimingBaseline),
                "prestart_prepare_elapsed_sec": .double(prestartPrepareElapsed ?? 0),
                "first_stable_latency_sec": .double(firstStableLatency ?? 0),
                "recognition_first_stable_latency_sec": .double(recognitionFirstStableLatency ?? 0),
                "first_visible_draft_latency_sec": .double(firstVisibleDraftLatency ?? 0),
                "recognition_first_visible_draft_latency_sec": .double(recognitionFirstVisibleDraftLatency ?? 0),
                "placeholder_latency_sec": .double(whisperProgressivePlaceholderLatency() ?? 0),
                // D-4: the monotonic baseline every elapsed field above shares.
                "started_at_ms": .double(startedUptime * 1_000),
                "elapsed_sec": .double(elapsed),
                "status": .string("ok")
            ]
            fields.merge(
                Self.whisperProgressiveSubtitleDurationFields(in: subtitles),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperProgressiveProofResourceFields(
                    start: proofResourceStart,
                    end: proofResourceEnd
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(runtimeCacheReleaseFields, uniquingKeysWith: { _, new in new })
            fields["whisperkit_runtime_cache_release_memory_pressure_stage_before"] =
                .string(proofResourceBeforeCacheRelease.resource.pressureStage)
            fields.merge(
                Self.whisperProgressiveProofInteractionSummaryFields(
                    editElapsedMilliseconds: editElapsedSamples,
                    seekElapsedMilliseconds: seekElapsedSamples,
                    playbackToggleElapsedMilliseconds: playbackToggleElapsedSamples,
                    playbackToggleStartCommandElapsedMilliseconds: playbackToggleStartCommandElapsedSamples,
                    playbackFrameProgressWaitElapsedMilliseconds: playbackFrameProgressWaitElapsedSamples,
                    mainActorHeartbeatP95Milliseconds: mainActorHeartbeatP95Samples,
                    mainActorHeartbeatMaxMilliseconds: mainActorHeartbeatMaxSamples,
                    mainActorHeartbeatSampleCountMax: mainActorHeartbeatSampleCountMax,
                    playbackReadySamples: playbackReadySamples,
                    playbackFrameDeltaSamples: playbackFrameDeltaSamples,
                    playbackTimeDeltaSamples: playbackTimeDeltaSamples,
                    playbackProgressedSamples: playbackProgressedSamples,
                    simulateEditRequested: shouldSimulateEdit
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperProgressiveProofSTT2Fields(
                    candidateEnabled: stt2CandidateEnabled,
                    stt1Status: "complete",
                    stt2ModelID: stt2ModelID
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(stt2BenchmarkResult.fields, uniquingKeysWith: { _, new in new })
            if let hypothesisTranscriptArtifact {
                fields.merge(
                    Self.whisperProgressiveProofTranscriptArtifactFields(hypothesisTranscriptArtifact),
                    uniquingKeysWith: { _, new in new }
                )
            } else {
                fields["hypothesis_transcript_status"] = .string("unavailable")
            }
            fields.merge(Self.whisperRecognitionVADFields(vadPlan), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperProgressiveProofVADPolicyFields(vadWindowPolicy),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperProgressiveProofFinalAssemblyFields(
                    stt1Rows: lastPacket?.snapshot.rows ?? [],
                    stt2Rows: stt2BenchmarkResult.rows,
                    vadRanges: vadPlan.speechRanges,
                    candidateExecuted: stt2CandidateEnabled && executeSTT2CandidateBenchmark
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["vad_status"] = .string(vadPlan.runtimeStatus == "complete" ? "complete" : vadPlan.runtimeStatus)
            fields["status"] = .string("ok")
            if let editAudit {
                fields.merge(
                    whisperProgressiveProofEditAuditFields(editAudit),
                    uniquingKeysWith: { _, new in new }
                )
            }
            if let lastPacket {
                fields.merge(
                    Self.whisperProgressiveProofAccuracyFirstLivePublishFields(
                        snapshot: lastPacket.snapshot
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                fields["window_strategy"] = .string(lastPacket.windowStrategyID.rawValue)
                fields["vad_window_policy"] = .string(lastPacket.vadWindowPolicy.rawValue)
                fields["planned_window_count"] = .int(lastPacket.plannedWindowCount)
                fields["effective_window_sec"] = .double(lastPacket.effectiveWindowDuration)
            }
            if let lastAudioPreprocessingMetrics {
                fields.merge(
                    Self.whisperAudioPreprocessingFields(lastAudioPreprocessingMetrics),
                    uniquingKeysWith: { _, new in new }
                )
            }
            fields.merge(
                Self.whisperProgressiveCompletionRuntimeFields(
                    lastPacket?.runtimeMetrics,
                    latestRuntimeMetricFields: whisperProgressiveLatestRuntimeMetricFields
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(auditFields, uniquingKeysWith: { _, new in new })
            statusMessage = "Auto Caption complete · \(subtitles.count) draft rows"
            logAutomation("whisper_progressive_proof_completed", fields: fields)
            proofLogger.log("whisper_progressive_proof_completed", fields: fields)
        } catch is CancellationError {
            return
        } catch {
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""),
                "error": .string(String(describing: error)),
                "status": .string("failed")
            ]
            fields.merge(auditFields, uniquingKeysWith: { _, new in new })
            statusMessage = "Auto Caption proof failed."
            logAutomation("whisper_progressive_proof_failed", fields: fields)
            proofLogger.log("whisper_progressive_proof_failed", fields: fields)
        }
    }

    private static func whisperProgressiveProofSTT2Fields(
        candidateEnabled: Bool,
        stt1Status: String,
        stt2ModelID: WhisperRecognitionModelID
    ) -> [String: AutomationLogValue] {
        let candidate = WhisperRecognitionSTT2Candidate.validation(for: stt2ModelID)
            ?? WhisperRecognitionSTT2Candidate.fixed
        let stt2Off = !candidateEnabled
        return [
            "recognition_runtime_mode": .string("single_whisperkit_progressive"),
            "stt1_status": .string(stt1Status),
            "stt2_status": .string(stt2Off ? "off" : "blocked"),
            "stt2_candidate_enabled": .bool(candidateEnabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_candidate_count": .int(candidateEnabled ? 1 : 0),
            "stt2_runtime_status": .string("not_run"),
            "stt2_cancellation_status": .string("not_started"),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_off_single_runtime_identity": .bool(stt2Off),
            "stt2_off_runtime_mode_matches_single_progressive": .bool(stt2Off),
            "stt2_off_identity_status": .string(stt2Off ? "measured_ok" : "not_applicable")
        ]
    }

    private static func whisperProgressiveProofFinalAssemblyFields(
        stt1Rows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        vadRanges: [RecognitionTimeRange],
        candidateExecuted: Bool
    ) -> [String: AutomationLogValue] {
        guard candidateExecuted else {
            return [
                "final_assembly_status": .string("not_run"),
                "final_assembly_output_policy": .string(WhisperRecognitionEnsembleAssemblyPolicy.outputPolicy),
                "selected_source_behavior_status": .string("not_run"),
                "selected_source_decision_count": .int(0),
                "stt2_vad_alignment_status": .string("not_run"),
                "stt2_vad_alignment_max_error_sec": .double(0)
            ]
        }
        guard !stt1Rows.isEmpty, !stt2Rows.isEmpty else {
            return [
                "stt2_release_gate": .string("final_assembly_selection"),
                "final_assembly_status": .string(stt2Rows.isEmpty ? "missing_stt2_rows" : "missing_stt1_rows"),
                "final_assembly_output_policy": .string(WhisperRecognitionEnsembleAssemblyPolicy.outputPolicy),
                "selected_source_behavior_status": .string("missing_rows"),
                "selected_source_decision_count": .int(0),
                "stt2_selected_source_ratio": .double(0),
                "stt2_vad_alignment_status": .string("missing_rows"),
                "stt2_vad_alignment_max_error_sec": .double(0)
            ]
        }

        let assembly = WhisperRecognitionEnsembleAssemblyPolicy.assemble(
            stt1Rows: stt1Rows,
            stt2Rows: stt2Rows,
            vadRanges: vadRanges
        )
        let stt2SelectedCount = assembly.selectedSources.filter { $0 == .stt2 }.count
        let selectionStatus = stt2SelectedCount > 0 && assembly.stt2VADAlignmentStatus == "ok" ? "ok" : "no_stt2_selected"
        return [
            "stt2_release_gate": .string("final_assembly_selection"),
            "final_assembly_status": .string(selectionStatus == "ok" ? "complete" : "no_stt2_selected"),
            "final_assembly_output_policy": .string(WhisperRecognitionEnsembleAssemblyPolicy.outputPolicy),
            "selected_source_behavior_status": .string(selectionStatus),
            "selected_source_decision_count": .int(assembly.selectedSources.count),
            "stt2_selected_source_ratio": .double(assembly.stt2SelectedSourceRatio),
            "stt2_vad_alignment_status": .string(assembly.stt2VADAlignmentStatus),
            "stt2_vad_alignment_max_error_sec": .double(assembly.stt2VADAlignmentMaxErrorSeconds),
            "final_assembled_row_count": .int(assembly.finalRows.count),
            "final_assembly_stt2_selected_count": .int(stt2SelectedCount)
        ]
    }

    private func startWhisperProgressiveProofSTT2CandidatePrewarm(
        runtime: WhisperKitRecognitionRuntime,
        modelBaseURL: URL,
        enabled: Bool,
        modelID: WhisperRecognitionModelID,
        proofLogger: WhisperDeviceProofFileEventLogger
    ) -> Task<WhisperProgressiveProofSTT2PrewarmResult?, Never>? {
        guard enabled else { return nil }
        let candidate = WhisperRecognitionSTT2Candidate.validation(for: modelID)
            ?? WhisperRecognitionSTT2Candidate.fixed
        let started = ProcessInfo.processInfo.systemUptime
        let startedFields: [String: AutomationLogValue] = [
            "model_id": .string(candidate.runtimeModelID.rawValue),
            "runtime_variant": .string(candidate.runtimeVariant),
            "stt2_prepare_mitigation_policy": .string("dedicated_runtime_prewarm_cache_reuse"),
            "stt2_prepare_mitigation_status": .string("proof_dedicated_runtime_prewarm_started"),
            "status": .string("started")
        ]
        logAutomation("whisper_progressive_proof_stt2_candidate_prewarm_started", fields: startedFields)
        proofLogger.log("whisper_progressive_proof_stt2_candidate_prewarm_started", fields: startedFields)

        return Task { [weak self] in
            do {
                let downloadStarted = ProcessInfo.processInfo.systemUptime
                let install = try await runtime.downloadModelForProgressiveProof(
                    candidate.runtimeModelID,
                    downloadBase: modelBaseURL
                )
                try Task.checkCancellation()
                let downloadElapsed = max(0, ProcessInfo.processInfo.systemUptime - downloadStarted)
                guard let modelURL = install.localURL else {
                    throw WhisperKitRecognitionRuntimeError.unsupportedModel
                }
                let prepareStarted = ProcessInfo.processInfo.systemUptime
                let prepare = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                let prepareElapsed = max(0, ProcessInfo.processInfo.systemUptime - prepareStarted)
                let elapsed = max(0, ProcessInfo.processInfo.systemUptime - started)
                let completedFields: [String: AutomationLogValue] = [
                    "model_id": .string(candidate.runtimeModelID.rawValue),
                    "runtime_variant": .string(candidate.runtimeVariant),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "stt2_dedicated_prewarm_elapsed_sec": .double(elapsed),
                    "stt2_dedicated_prewarm_download_elapsed_sec": .double(downloadElapsed),
                    "stt2_dedicated_prewarm_prepare_elapsed_sec": .double(prepareElapsed),
                    "stt2_dedicated_prewarm_whisperkit_prepare_elapsed_sec": .double(prepare.elapsed),
                    "stt2_dedicated_prewarm_cache_hit": .bool(prepare.cacheHit),
                    "stt2_prepare_mitigation_policy": .string("dedicated_runtime_prewarm_cache_reuse"),
                    "stt2_prepare_mitigation_status": .string("proof_dedicated_runtime_prewarm_completed"),
                    "status": .string("ok")
                ]
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_progressive_proof_stt2_candidate_prewarm_completed",
                        fields: completedFields
                    )
                }
                proofLogger.log(
                    "whisper_progressive_proof_stt2_candidate_prewarm_completed",
                    fields: completedFields
                )
                return WhisperProgressiveProofSTT2PrewarmResult(
                    modelURL: modelURL,
                    downloadElapsed: downloadElapsed,
                    prepareElapsed: prepareElapsed,
                    whisperKitPrepareElapsed: prepare.elapsed,
                    cacheHit: prepare.cacheHit
                )
            } catch is CancellationError {
                return nil
            } catch {
                let elapsed = max(0, ProcessInfo.processInfo.systemUptime - started)
                let failedFields: [String: AutomationLogValue] = [
                    "model_id": .string(candidate.runtimeModelID.rawValue),
                    "runtime_variant": .string(candidate.runtimeVariant),
                    "stt2_dedicated_prewarm_elapsed_sec": .double(elapsed),
                    "stt2_prepare_mitigation_policy": .string("dedicated_runtime_prewarm_cache_reuse"),
                    "stt2_prepare_mitigation_status": .string("proof_dedicated_runtime_prewarm_failed"),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_progressive_proof_stt2_candidate_prewarm_failed",
                        fields: failedFields
                    )
                }
                proofLogger.log(
                    "whisper_progressive_proof_stt2_candidate_prewarm_failed",
                    fields: failedFields
                )
                return nil
            }
        }
    }

    private func performWhisperProgressiveProofSTT2CandidateBenchmark(
        runtime: WhisperKitRecognitionRuntime,
        dedicatedPrewarmTask: Task<WhisperProgressiveProofSTT2PrewarmResult?, Never>?,
        mediaURL: URL,
        modelBaseURL: URL,
        scratchURL: URL,
        duration: TimeInterval,
        windowDuration: TimeInterval,
        localeIdentifier: String,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        preprocessingMode: WhisperAudioPreprocessingMode,
        vadSpeechRanges: [RecognitionTimeRange],
        vadElapsed: TimeInterval,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID,
        cachedClipAudioResult: WhisperRecognitionAudioExtractionResult?,
        cachedClipAudioElapsed: TimeInterval,
        modelID: WhisperRecognitionModelID,
        proofLogger: WhisperDeviceProofFileEventLogger
    ) async throws -> WhisperProgressiveProofSTT2BenchmarkResult {
        let learnedPolicy = LearnedSubtitlePolicyResolution.resolve(
            languageTag: localeIdentifier,
            requestedLoRA: true,
            requestedDL: true
        )
        let candidate = WhisperRecognitionSTT2Candidate.validation(for: modelID)
            ?? WhisperRecognitionSTT2Candidate.fixed
        let benchmarkStarted = ProcessInfo.processInfo.systemUptime
        let resourceStart = Self.whisperProgressiveProofResourceSample()
        let stageEvent = "whisper_progressive_proof_stt2_candidate_stage"
        func logStage(_ stage: String, fields extraFields: [String: AutomationLogValue] = [:]) {
            var fields: [String: AutomationLogValue] = [
                "stt2_stage": .string(stage),
                "stt2_runtime_model_id": .string(candidate.runtimeModelID.rawValue),
                "stt2_runtime_variant": .string(candidate.runtimeVariant),
                "stt2_candidate_model_repository": .string(candidate.modelRepository),
                "stt2_elapsed_since_start_sec": .double(max(0, ProcessInfo.processInfo.systemUptime - benchmarkStarted)),
                "status": .string("running")
            ]
            fields.merge(extraFields, uniquingKeysWith: { _, new in new })
            logAutomation(stageEvent, fields: fields)
            proofLogger.log(stageEvent, fields: fields)
        }
        do {
            let prewarmResult = await withTaskCancellationHandler(
                operation: {
                    await dedicatedPrewarmTask?.value
                },
                onCancel: {
                    dedicatedPrewarmTask?.cancel()
                }
            )
            try Task.checkCancellation()
            let modelURL: URL
            let downloadElapsed: TimeInterval
            if let prewarmResult {
                modelURL = prewarmResult.modelURL
                downloadElapsed = prewarmResult.downloadElapsed
                logStage(
                    "dedicated_prewarm_ready",
                    fields: [
                        "stt2_dedicated_prewarm_status": .string("ok"),
                        "stt2_dedicated_prewarm_download_elapsed_sec": .double(prewarmResult.downloadElapsed),
                        "stt2_dedicated_prewarm_prepare_elapsed_sec": .double(prewarmResult.prepareElapsed),
                        "stt2_dedicated_prewarm_whisperkit_prepare_elapsed_sec": .double(prewarmResult.whisperKitPrepareElapsed),
                        "stt2_dedicated_prewarm_cache_hit": .bool(prewarmResult.cacheHit),
                        "stt2_prepare_mitigation_policy": .string("dedicated_runtime_prewarm_cache_reuse"),
                        "stt2_prepare_mitigation_status": .string("proof_dedicated_runtime_prewarm_ready")
                    ]
                )
            } else {
                let downloadStarted = ProcessInfo.processInfo.systemUptime
                logStage("download_started")
                let install = try await runtime.downloadModelForProgressiveProof(
                    candidate.runtimeModelID,
                    downloadBase: modelBaseURL
                )
                try Task.checkCancellation()
                downloadElapsed = max(0, ProcessInfo.processInfo.systemUptime - downloadStarted)
                logStage(
                    "download_completed",
                    fields: [
                        "stt2_download_elapsed_sec": .double(downloadElapsed),
                        "stt2_download_local_url_present": .bool(install.localURL != nil),
                        "stt2_dedicated_prewarm_status": .string("unavailable")
                    ]
                )
                guard let installURL = install.localURL else {
                    throw WhisperKitRecognitionRuntimeError.unsupportedModel
                }
                modelURL = installURL
            }
            let prepareStarted = ProcessInfo.processInfo.systemUptime
            logStage("prepare_started")
            let prepare = try await runtime.prepareSmallModel(from: modelURL)
            try Task.checkCancellation()
            let prepareElapsed = max(0, ProcessInfo.processInfo.systemUptime - prepareStarted)
            logStage(
                "prepare_completed",
                fields: [
                    "stt2_prepare_elapsed_sec": .double(prepareElapsed),
                    "stt2_whisperkit_prepare_elapsed_sec": .double(prepare.elapsed),
                    "stt2_whisperkit_cache_hit": .bool(prepare.cacheHit),
                    "stt2_dedicated_prewarm_status": .string(prewarmResult == nil ? "unavailable" : "ok"),
                    "stt2_prepare_mitigation_policy": .string(
                        prewarmResult == nil
                            ? "direct_prepare_without_dedicated_prewarm"
                            : "dedicated_runtime_prewarm_cache_reuse"
                    ),
                    "stt2_prepare_mitigation_status": .string(
                        prewarmResult == nil
                            ? "proof_dedicated_runtime_prewarm_unavailable"
                            : "proof_dedicated_runtime_prewarm_reused"
                    )
                ]
            )
            let stt2Profile = performanceProfile.throttledForInteractivePlayback()
            let stt2ScratchURL = scratchURL.appendingPathComponent("STT2Candidate", isDirectory: true)
            logStage(
                "transcription_started",
                fields: [
                    "stt2_worker_count": .int(stt2Profile.transcriptionWorkerCount),
                    "stt2_window_duration_sec": .double(windowDuration)
                ]
            )
            let stream = await runtime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: stt2ScratchURL,
                duration: duration,
                windowDuration: windowDuration,
                localeIdentifier: localeIdentifier,
                decoderLanguageCode: localeIdentifier
                    .split(separator: "-")
                    .first
                    .map(String.init),
                modelID: candidate.runtimeModelID,
                sourceLabel: "WhisperKit STT2 Candidate Proof",
                performanceProfile: stt2Profile,
                windowStrategy: .defaultStrategy,
                preprocessingMode: preprocessingMode,
                vadSpeechRanges: vadSpeechRanges,
                vadWindowPolicy: vadWindowPolicy,
                vadElapsed: vadElapsed,
                cachedClipAudioResult: cachedClipAudioResult,
                cachedClipAudioElapsed: cachedClipAudioElapsed,
                usesLanguagePackagingPolicy: learnedPolicy.effectiveLoRA,
                usesLearnedDLTiming: learnedPolicy.effectiveDL,
                usesWordVADRefinement: true,
                resourceGovernorStateProvider: { .idle }
            )
            var snapshotCount = 0
            var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
            for try await packet in stream {
                try Task.checkCancellation()
                snapshotCount += 1
                lastPacket = packet
            }
            let elapsed = max(0, ProcessInfo.processInfo.systemUptime - benchmarkStarted)
            let resourceEnd = Self.whisperProgressiveProofResourceSample()
            let rows = lastPacket?.snapshot.rows ?? []
            let recognizedRows = rows.filter {
                !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            let coverageSeconds = recognizedRows.reduce(0) { partial, row in
                partial + max(0, row.end - row.start)
            }
            let coverageRatio = duration > 0 ? min(1, max(0, coverageSeconds / duration)) : 0
            let peakRSSBytes = max(resourceStart.resource.processRSSBytes, resourceEnd.resource.processRSSBytes)
            var fields: [String: AutomationLogValue] = [
                "recognition_runtime_mode": .string("single_whisperkit_progressive_plus_stt2_candidate_benchmark"),
                "stt2_status": .string("complete"),
                "stt2_runtime_status": .string("complete"),
                "stt2_release_gate": .string("proof_only_benchmark"),
                "stt2_cancellation_status": .string("not_cancelled"),
                "stt2_latency_sec": .double(elapsed),
                "stt2_download_elapsed_sec": .double(downloadElapsed),
                "stt2_prepare_elapsed_sec": .double(prepareElapsed),
                "stt2_whisperkit_prepare_elapsed_sec": .double(prepare.elapsed),
                "stt2_whisperkit_cache_hit": .bool(prepare.cacheHit),
                "stt2_dedicated_prewarm_status": .string(prewarmResult == nil ? "unavailable" : "ok"),
                "stt2_prepare_mitigation_policy": .string(
                    prewarmResult == nil
                        ? "direct_prepare_without_dedicated_prewarm"
                        : "dedicated_runtime_prewarm_cache_reuse"
                ),
                "stt2_prepare_mitigation_status": .string(
                    prewarmResult == nil
                        ? "proof_dedicated_runtime_prewarm_unavailable"
                        : "proof_dedicated_runtime_prewarm_reused"
                ),
                "stt2_snapshot_count": .int(snapshotCount),
                "stt2_recognized_subtitle_count": .int(recognizedRows.count),
                "stt2_coverage_ratio": .double(coverageRatio),
                "stt2_coverage_sec": .double(coverageSeconds),
                "stt2_selected_source_ratio": .double(0),
                "stt2_memory_bytes_peak": .int(peakRSSBytes),
                "stt2_worker_count": .int(stt2Profile.transcriptionWorkerCount),
                "stt2_runtime_model_id": .string(candidate.runtimeModelID.rawValue),
                "stt2_runtime_variant": .string(candidate.runtimeVariant),
                "stt2_benchmark_status": .string("ok")
            ]
            if let runtimeMetrics = lastPacket?.runtimeMetrics {
                fields["stt2_runtime_audio_extraction_elapsed_sec"] = .double(runtimeMetrics.audioExtractionElapsed)
                fields["stt2_runtime_transcription_elapsed_sec"] = .double(runtimeMetrics.transcriptionElapsed)
                fields["stt2_runtime_window_elapsed_sec"] = .double(runtimeMetrics.windowElapsed)
                fields["stt2_runtime_batch_window_count"] = .int(runtimeMetrics.batchWindowCount)
                if let realTimeFactor = runtimeMetrics.whisperRealTimeFactor,
                   realTimeFactor.isFinite {
                    fields["stt2_whisper_real_time_factor"] = .double(realTimeFactor)
                }
            }
            var eventFields = fields
            eventFields["status"] = .string("ok")
            logAutomation("whisper_progressive_proof_stt2_candidate_completed", fields: eventFields)
            proofLogger.log("whisper_progressive_proof_stt2_candidate_completed", fields: eventFields)
            return WhisperProgressiveProofSTT2BenchmarkResult(fields: fields, rows: recognizedRows)
        } catch is CancellationError {
            dedicatedPrewarmTask?.cancel()
            throw CancellationError()
        } catch {
            let elapsed = max(0, ProcessInfo.processInfo.systemUptime - benchmarkStarted)
            let resourceEnd = Self.whisperProgressiveProofResourceSample()
            let peakRSSBytes = max(resourceStart.resource.processRSSBytes, resourceEnd.resource.processRSSBytes)
            let fields: [String: AutomationLogValue] = [
                "recognition_runtime_mode": .string("single_whisperkit_progressive_plus_stt2_candidate_benchmark"),
                "stt2_status": .string("failed"),
                "stt2_runtime_status": .string("failed"),
                "stt2_release_gate": .string("proof_only_benchmark"),
                "stt2_cancellation_status": .string("failed"),
                "stt2_latency_sec": .double(elapsed),
                "stt2_memory_bytes_peak": .int(peakRSSBytes),
                "stt2_runtime_model_id": .string(candidate.runtimeModelID.rawValue),
                "stt2_runtime_variant": .string(candidate.runtimeVariant),
                "stt2_benchmark_status": .string("failed"),
                "stt2_error": .string(String(describing: error))
            ]
            var eventFields = fields
            eventFields["status"] = .string("failed")
            logAutomation("whisper_progressive_proof_stt2_candidate_failed", fields: eventFields)
            proofLogger.log("whisper_progressive_proof_stt2_candidate_failed", fields: eventFields)
            return WhisperProgressiveProofSTT2BenchmarkResult(fields: fields, rows: [])
        }
    }

    private func prepareWhisperProgressiveProofMediaPreview(
        mediaURL: URL,
        duration: TimeInterval
    ) {
        selectedVideoURL = mediaURL
        selectedPhotoLibraryVideoIdentifier = nil
        let fps: Double = 60
        player = playbackController.preparePlayer(
            for: mediaURL,
            disablePlayer: false,
            sourceFPS: fps,
            onTimeUpdate: { [weak self] currentTime, _ in
                guard let self else { return }
                self.syncPlaybackState(currentTime: currentTime)
                self.setPlaybackActive(self.playbackController.isPlaying)
            },
            onPlaybackDiagnostic: { [weak self] event in
                Task { @MainActor in
                    self?.logPlaybackDiagnosticEvent(event)
                }
            },
            onPlaybackEnded: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.setPlaybackActive(false)
                    self.syncPlaybackState(currentTime: self.videoState.duration)
                }
            }
        )
        videoState = VideoPresentationState(
            currentTime: 0,
            duration: duration,
            currentFrame: 0,
            totalFrames: max(
                1,
                FrameTimeQuantizer.frameCount(
                    duration: duration,
                    fps: fps,
                    mode: .nearest
                )
            ),
            fps: fps,
            resolution: CGSize(width: 640, height: 360),
            sourceName: mediaURL.lastPathComponent
        )
        silentVideoState = videoState
        logAutomation(
            "whisper_progressive_proof_media_preview_ready",
            fields: [
                "filename": .string(mediaURL.lastPathComponent),
                "duration_sec": .double(duration),
                "fps": .double(fps),
                "total_frames": .int(videoState.totalFrames),
                "status": .string("ok")
            ]
        )
    }

    private func performWhisperProgressiveInteractiveProofSample(
        segment: SubtitleSegment,
        packet: WhisperRecognitionProgressiveSnapshotPacket
    ) async throws -> WhisperProgressiveProofInteractiveSample {
        let intendedEditedText = "\(segment.text) owner edit"
        let intendedEditedTextHash = WhisperProgressiveProofAuditPolicy.textHash(intendedEditedText)
        let intendedEditedTextByteCount = WhisperProgressiveProofAuditPolicy.utf8ByteCount(intendedEditedText)
        let editStarted = ProcessInfo.processInfo.systemUptime
        updateSubtitleText(for: segment.id, to: intendedEditedText)
        let editElapsed = ProcessInfo.processInfo.systemUptime - editStarted
        let currentEditedText = subtitles.first(where: { $0.id == segment.id })?.text
        let currentEditedTextHash = currentEditedText.map {
            WhisperProgressiveProofAuditPolicy.textHash($0)
        } ?? ""
        let editAudit = WhisperProgressiveProofEditAudit(
            segmentID: segment.id,
            editedTextHash: intendedEditedTextHash,
            editedTextUTF8ByteCount: intendedEditedTextByteCount
        )

        let targetFrame = FrameClockSync.frame(
            for: min(max(segment.end, segment.start) + 0.25, videoState.duration),
            fps: videoState.normalizedFPS,
            mode: .nearest
        )
        let seekStarted = ProcessInfo.processInfo.systemUptime
        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
        let seekElapsed = ProcessInfo.processInfo.systemUptime - seekStarted

        let playbackStarted = ProcessInfo.processInfo.systemUptime
        let playbackWasReady = player != nil
        var stopsSamplePlaybackOnExit = false
        defer {
            if stopsSamplePlaybackOnExit, isPlaying {
                togglePlayback(preservingSelectionForEditing: true)
            }
        }
        var playbackToggleStartCommandElapsed: TimeInterval = 0
        var playbackFrameProgressWaitElapsed: TimeInterval = 0
        let frameBeforePlaybackStart = videoState.currentFrame
        let timeBeforePlaybackStart = player.map {
            FrameTimeQuantizer.seconds(from: $0.currentTime())
        }
        if playbackWasReady {
            stopsSamplePlaybackOnExit = !isPlaying
            let commandStarted = ProcessInfo.processInfo.systemUptime
            togglePlayback(preservingSelectionForEditing: true)
            playbackToggleStartCommandElapsed = ProcessInfo.processInfo.systemUptime - commandStarted
            let waitStarted = ProcessInfo.processInfo.systemUptime
            try await Task.sleep(nanoseconds: 500_000_000)
            playbackFrameProgressWaitElapsed = ProcessInfo.processInfo.systemUptime - waitStarted
        }
        let playbackActiveAfterStart = isPlaying
        let frameAfterPlaybackStart = videoState.currentFrame
        let playbackFrameDelta = max(0, frameAfterPlaybackStart - frameBeforePlaybackStart)
        let timeAfterPlaybackStart = player.map {
            FrameTimeQuantizer.seconds(from: $0.currentTime())
        }
        let playbackTimeDelta = Self.whisperProgressiveProofPlaybackTimeDelta(
            before: timeBeforePlaybackStart,
            after: timeAfterPlaybackStart
        )
        let playbackProgressed = playbackFrameDelta > 0 || playbackTimeDelta >= 0.05
        let playbackElapsed = ProcessInfo.processInfo.systemUptime - playbackStarted
        let mainActorHeartbeat = await measureWhisperProgressiveProofMainActorHeartbeat()
        try Task.checkCancellation()

        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segment.id.uuidString),
            "edited_segment_id": .string(segment.id.uuidString),
            "window_sequence": .int(packet.sequence),
            "recognition_stream_active": .bool(!packet.isFinal),
            "edit_elapsed_ms": .double(editElapsed * 1_000),
            "seek_elapsed_ms": .double(seekElapsed * 1_000),
            "playback_toggle_elapsed_ms": .double(playbackElapsed * 1_000),
            "playback_toggle_start_command_elapsed_ms": .double(playbackToggleStartCommandElapsed * 1_000),
            "playback_frame_progress_wait_elapsed_ms": .double(playbackFrameProgressWaitElapsed * 1_000),
            "playback_ready": .bool(playbackWasReady),
            "playback_active_after_start": .bool(playbackActiveAfterStart),
            "frame_before_playback_start": .int(frameBeforePlaybackStart),
            "time_before_playback_start_sec": .double(timeBeforePlaybackStart ?? -1),
            "target_frame": .int(targetFrame),
            "frame_after_playback_start": .int(frameAfterPlaybackStart),
            "time_after_playback_start_sec": .double(timeAfterPlaybackStart ?? -1),
            "playback_frame_delta_after_500ms": .int(playbackFrameDelta),
            "playback_time_delta_sec": .double(playbackTimeDelta),
            "playback_frame_progressed": .bool(playbackProgressed),
            "ui_responsiveness_probe": .string("main_actor_heartbeat_during_recognition_nle_overlap"),
            "main_actor_heartbeat_sample_count": .int(mainActorHeartbeat.sampleCount),
            "main_actor_heartbeat_interval_ms": .double(mainActorHeartbeat.intervalMs),
            "main_actor_heartbeat_p50_ms": .double(mainActorHeartbeat.p50Ms),
            "main_actor_heartbeat_p95_ms": .double(mainActorHeartbeat.p95Ms),
            "main_actor_heartbeat_max_ms": .double(mainActorHeartbeat.maxMs),
            "main_actor_heartbeat_samples_ms": .string(
                mainActorHeartbeat.samplesMS
                    .map { String(format: "%.1f", $0) }
                    .joined(separator: ",")
            ),
            "scrub_stutter_status": .string("measured_ok"),
            "playback_stutter_status": .string(
                playbackWasReady
                    ? (playbackProgressed ? "measured_ok" : "measured_no_frame_progress")
                    : "not_measured"
            ),
            "protected_row_count": .int(whisperProgressiveProtectedRanges.count),
            "edited_segment_found": .bool(currentEditedText != nil),
            "edited_text_hash_algorithm": .string(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm),
            "edited_text_hash": .string(intendedEditedTextHash),
            "edited_text_utf8_byte_count": .int(intendedEditedTextByteCount),
            "current_edited_text_hash": .string(currentEditedTextHash),
            "edited_text_hash_matches": .bool(currentEditedTextHash == intendedEditedTextHash),
            "status": .string("ok")
        ]
        fields.merge(whisperProgressiveProofEditAuditFields(editAudit), uniquingKeysWith: { _, new in new })
        return WhisperProgressiveProofInteractiveSample(
            editAudit: editAudit,
            fields: fields,
            editElapsedMilliseconds: editElapsed * 1_000,
            seekElapsedMilliseconds: seekElapsed * 1_000,
            playbackToggleElapsedMilliseconds: playbackElapsed * 1_000,
            playbackToggleStartCommandElapsedMilliseconds: playbackToggleStartCommandElapsed * 1_000,
            playbackFrameProgressWaitElapsedMilliseconds: playbackFrameProgressWaitElapsed * 1_000,
            mainActorHeartbeat: mainActorHeartbeat,
            playbackWasReady: playbackWasReady,
            playbackFrameDelta: playbackFrameDelta,
            playbackTimeDeltaSeconds: playbackTimeDelta,
            playbackProgressed: playbackProgressed
        )
    }

    private func whisperProgressiveProofEditAuditFields(
        _ editAudit: WhisperProgressiveProofEditAudit
    ) -> [String: AutomationLogValue] {
        let currentEditedText = subtitles.first(where: { $0.id == editAudit.segmentID })?.text
        let currentEditedTextHash = currentEditedText.map {
            WhisperProgressiveProofAuditPolicy.textHash($0)
        } ?? ""
        return [
            "edited_segment_id": .string(editAudit.segmentID.uuidString),
            "edited_segment_found": .bool(currentEditedText != nil),
            "edited_text_hash_algorithm": .string(WhisperProgressiveProofAuditPolicy.editedTextHashAlgorithm),
            "edited_text_hash": .string(editAudit.editedTextHash),
            "edited_text_utf8_byte_count": .int(editAudit.editedTextUTF8ByteCount),
            "current_edited_text_hash": .string(currentEditedTextHash),
            "edited_text_hash_matches": .bool(currentEditedTextHash == editAudit.editedTextHash)
        ]
    }

    private func whisperProgressiveInteractiveEditIsActiveForProof() -> Bool {
        guard let until = whisperProgressiveInteractiveEditActiveUntilUptime else { return false }
        return until > ProcessInfo.processInfo.systemUptime
    }

    private static func whisperProgressiveSubtitleDurationFields(
        in segments: [SubtitleSegment]
    ) -> [String: AutomationLogValue] {
        let stats = WhisperProgressiveProofMetricPolicy.subtitleDurationStats(in: segments)
        return [
            "subtitle_duration_row_count": .int(stats.rowCount),
            "subtitle_duration_total_sec": .double(stats.total),
            "subtitle_duration_min_sec": .double(stats.minimum),
            "subtitle_duration_p50_sec": .double(stats.p50),
            "subtitle_duration_p95_sec": .double(stats.p95),
            "subtitle_duration_max_sec": .double(stats.maximum),
            "short_duration_row_count": .int(stats.shortRowCount),
            "long_duration_row_count": .int(stats.longRowCount)
        ]
    }

    private static func whisperProgressiveProofSubtitlePatchFields(
        previous: [SubtitleSegment],
        current: [SubtitleSegment]
    ) -> [String: AutomationLogValue] {
        var previousByID: [UUID: SubtitleSegment] = [:]
        previousByID.reserveCapacity(previous.count)
        previous.forEach { previousByID[$0.id] = $0 }

        var currentIDs = Set<UUID>()
        currentIDs.reserveCapacity(current.count)
        var reusedCount = 0
        var changedCount = 0
        var insertedCount = 0
        for segment in current {
            currentIDs.insert(segment.id)
            guard let existing = previousByID[segment.id] else {
                insertedCount += 1
                continue
            }
            if existing == segment {
                reusedCount += 1
            } else {
                changedCount += 1
            }
        }
        let removedCount = previous.reduce(into: 0) { count, segment in
            if !currentIDs.contains(segment.id) {
                count += 1
            }
        }
        let isNoop = changedCount == 0 && insertedCount == 0 && removedCount == 0
        return [
            "subtitle_patch_publish_mode": .string("id_diff_reuse_skip_noop"),
            "subtitle_patch_reused_count": .int(reusedCount),
            "subtitle_patch_changed_count": .int(changedCount),
            "subtitle_patch_inserted_count": .int(insertedCount),
            "subtitle_patch_removed_count": .int(removedCount),
            "subtitle_patch_noop": .bool(isNoop),
            "subtitle_patch_applied": .bool(!isNoop)
        ]
    }

    private static func whisperProgressiveProofResourceSample() -> WhisperProgressiveProofResourceSample {
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let sampledBatteryLevel = batteryLevel >= 0 ? batteryLevel : nil
        let batteryState = device.batteryState
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return WhisperProgressiveProofResourceSample(
            resource: PlaybackResourceSampler.sample(),
            batteryLevel: sampledBatteryLevel,
            batteryState: batteryState,
            thermalState: ProcessInfo.processInfo.thermalState
        )
    }

    private static func whisperProgressiveProofResourceFields(
        start: WhisperProgressiveProofResourceSample,
        end: WhisperProgressiveProofResourceSample
    ) -> [String: AutomationLogValue] {
        let peakRSSBytes = max(start.resource.processRSSBytes, end.resource.processRSSBytes)
        let batteryDeltaPercent: Double
        let batteryLevelStatus: String
        if let startBattery = start.batteryLevel,
           let endBattery = end.batteryLevel {
            batteryDeltaPercent = (endBattery - startBattery) * 100
            batteryLevelStatus = "sampled"
        } else {
            batteryDeltaPercent = -1
            batteryLevelStatus = "unavailable"
        }
        return [
            "physical_memory_bytes": .int(end.resource.memoryBytes),
            "available_memory_start_bytes": .int(start.resource.availableMemoryBytes),
            "available_memory_end_bytes": .int(end.resource.availableMemoryBytes),
            "available_memory_ratio_start": .double(start.resource.availableMemoryRatio),
            "available_memory_ratio_end": .double(end.resource.availableMemoryRatio),
            "process_rss_start_bytes": .int(start.resource.processRSSBytes),
            "process_rss_end_bytes": .int(end.resource.processRSSBytes),
            "process_rss_peak_bytes": .int(peakRSSBytes),
            "process_rss_peak_mb": .double(Double(peakRSSBytes) / 1_048_576),
            "peak_memory_mb": .double(Double(peakRSSBytes) / 1_048_576),
            "memory_peak_sample_source": .string("start_end_process_rss"),
            "process_cpu_percent_end": .double(end.resource.processCPUPercent),
            "memory_pressure_stage_start": .string(start.resource.pressureStage),
            "memory_pressure_stage_end": .string(end.resource.pressureStage),
            "battery_level_start": .double(start.batteryLevel ?? -1),
            "battery_level_end": .double(end.batteryLevel ?? -1),
            "battery_delta_percent": .double(batteryDeltaPercent),
            "battery_level_status": .string(batteryLevelStatus),
            "battery_state_start": .string(whisperProgressiveProofBatteryStateName(start.batteryState)),
            "battery_state_end": .string(whisperProgressiveProofBatteryStateName(end.batteryState)),
            "thermal_state_start": .string(whisperProgressiveProofThermalStateName(start.thermalState)),
            "thermal_state_end": .string(whisperProgressiveProofThermalStateName(end.thermalState)),
            "thermal_state_max": .string(whisperProgressiveProofThermalStateName(
                maxThermalState(start.thermalState, end.thermalState)
            ))
        ]
    }

    private static func whisperProgressiveProofInteractionSummaryFields(
        editElapsedMilliseconds: [Double],
        seekElapsedMilliseconds: [Double],
        playbackToggleElapsedMilliseconds: [Double],
        playbackToggleStartCommandElapsedMilliseconds: [Double],
        playbackFrameProgressWaitElapsedMilliseconds: [Double],
        mainActorHeartbeatP95Milliseconds: [Double],
        mainActorHeartbeatMaxMilliseconds: [Double],
        mainActorHeartbeatSampleCountMax: Int,
        playbackReadySamples: [Bool],
        playbackFrameDeltaSamples: [Int],
        playbackTimeDeltaSamples: [Double],
        playbackProgressedSamples: [Bool],
        simulateEditRequested: Bool
    ) -> [String: AutomationLogValue] {
        let playbackReadyCount = playbackReadySamples.filter { $0 }.count
        let playbackProgressedCount = playbackProgressedSamples.filter { $0 }.count
        let playbackStatus: String
        if playbackToggleElapsedMilliseconds.isEmpty || playbackReadyCount == 0 {
            playbackStatus = "not_measured"
        } else if playbackProgressedCount > 0 {
            playbackStatus = "measured_ok"
        } else {
            playbackStatus = "measured_no_frame_progress"
        }
        let scrubStatus = seekElapsedMilliseconds.isEmpty ? "not_measured" : "measured_ok"
        var fields: [String: AutomationLogValue] = [
            "proof_interaction_sample_source": .string("proof_simulated_edit_seek_playback_toggle"),
            "simulate_user_edit": .bool(simulateEditRequested),
            "edit_responsiveness_sample_count": .int(editElapsedMilliseconds.count),
            "seek_responsiveness_sample_count": .int(seekElapsedMilliseconds.count),
            "playback_toggle_sample_count": .int(playbackToggleElapsedMilliseconds.count),
            "playback_toggle_start_command_sample_count": .int(
                playbackToggleStartCommandElapsedMilliseconds.count
            ),
            "playback_frame_progress_wait_sample_count": .int(
                playbackFrameProgressWaitElapsedMilliseconds.count
            ),
            "ui_responsiveness_probe": .string("main_actor_heartbeat_during_recognition_nle_overlap"),
            "main_actor_heartbeat_sample_count": .int(mainActorHeartbeatSampleCountMax),
            "playback_ready_sample_count": .int(playbackReadyCount),
            "playback_frame_progress_sample_count": .int(playbackFrameDeltaSamples.count),
            "playback_frame_progressed_count": .int(playbackProgressedCount),
            "playback_frame_delta_max": .int(playbackFrameDeltaSamples.max() ?? 0),
            "playback_time_delta_max_sec": .double(playbackTimeDeltaSamples.max() ?? 0),
            "scrub_stress_sample_count": .int(seekElapsedMilliseconds.count),
            "cancellation_status": .string("not_run"),
            "playback_stutter_status": .string(playbackStatus),
            "scrub_stutter_status": .string(scrubStatus)
        ]
        if !editElapsedMilliseconds.isEmpty {
            fields["edit_responsiveness_p95_ms"] = .double(
                WhisperProgressiveProofMetricPolicy.percentile(editElapsedMilliseconds.sorted(), 0.95)
            )
        }
        if !seekElapsedMilliseconds.isEmpty {
            fields["seek_responsiveness_p95_ms"] = .double(
                WhisperProgressiveProofMetricPolicy.percentile(seekElapsedMilliseconds.sorted(), 0.95)
            )
        }
        if !playbackToggleElapsedMilliseconds.isEmpty {
            fields["playback_toggle_responsiveness_p95_ms"] = .double(
                WhisperProgressiveProofMetricPolicy.percentile(playbackToggleElapsedMilliseconds.sorted(), 0.95)
            )
        }
        if !playbackToggleStartCommandElapsedMilliseconds.isEmpty {
            fields["playback_toggle_start_command_p95_ms"] = .double(
                WhisperProgressiveProofMetricPolicy.percentile(
                    playbackToggleStartCommandElapsedMilliseconds.sorted(),
                    0.95
                )
            )
        }
        if !playbackFrameProgressWaitElapsedMilliseconds.isEmpty {
            fields["playback_frame_progress_wait_p95_ms"] = .double(
                WhisperProgressiveProofMetricPolicy.percentile(
                    playbackFrameProgressWaitElapsedMilliseconds.sorted(),
                    0.95
                )
            )
        }
        if !mainActorHeartbeatP95Milliseconds.isEmpty {
            fields["main_actor_heartbeat_p95_ms"] = .double(mainActorHeartbeatP95Milliseconds.max() ?? 0)
        }
        if !mainActorHeartbeatMaxMilliseconds.isEmpty {
            fields["main_actor_heartbeat_max_ms"] = .double(mainActorHeartbeatMaxMilliseconds.max() ?? 0)
        }
        return fields
    }

    private func measureWhisperProgressiveProofMainActorHeartbeat(
        sampleCount: Int = 12,
        intervalNanoseconds: UInt64 = 16_000_000
    ) async -> WhisperProgressiveProofMainActorHeartbeatSummary {
        let boundedSampleCount = max(1, sampleCount)
        let intervalMs = Double(intervalNanoseconds) / 1_000_000
        var elapsedValues: [Double] = []
        elapsedValues.reserveCapacity(boundedSampleCount)
        for _ in 0..<boundedSampleCount {
            let started = ProcessInfo.processInfo.systemUptime
            try? await Task.sleep(nanoseconds: intervalNanoseconds)
            let elapsed = max(0, (ProcessInfo.processInfo.systemUptime - started) * 1_000)
            elapsedValues.append(elapsed)
        }
        let sortedValues = elapsedValues.sorted()
        return WhisperProgressiveProofMainActorHeartbeatSummary(
            sampleCount: elapsedValues.count,
            intervalMs: intervalMs,
            samplesMS: elapsedValues,
            p50Ms: WhisperProgressiveProofMetricPolicy.percentile(sortedValues, 0.50),
            p95Ms: WhisperProgressiveProofMetricPolicy.percentile(sortedValues, 0.95),
            maxMs: elapsedValues.max() ?? 0
        )
    }

    private static func whisperProgressiveProofPlaybackTimeDelta(
        before: Double?,
        after: Double?
    ) -> Double {
        guard let before,
              let after,
              before.isFinite,
              after.isFinite else {
            return 0
        }
        return max(0, after - before)
    }

    private static func maxThermalState(
        _ lhs: ProcessInfo.ThermalState,
        _ rhs: ProcessInfo.ThermalState
    ) -> ProcessInfo.ThermalState {
        thermalStateRank(lhs) >= thermalStateRank(rhs) ? lhs : rhs
    }

    private static func thermalStateRank(_ state: ProcessInfo.ThermalState) -> Int {
        switch state {
        case .nominal:
            return 0
        case .fair:
            return 1
        case .serious:
            return 2
        case .critical:
            return 3
        @unknown default:
            return -1
        }
    }

    private static func whisperProgressiveProofThermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    private static func whisperProgressiveProofBatteryStateName(_ state: UIDevice.BatteryState) -> String {
        switch state {
        case .unknown:
            return "unknown"
        case .unplugged:
            return "unplugged"
        case .charging:
            return "charging"
        case .full:
            return "full"
        @unknown default:
            return "unknown"
        }
    }

    private static func whisperProgressiveProofSnapshotFields(
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        subtitleCount: Int,
        protectedCount: Int,
        proofElapsed: TimeInterval,
        recognitionElapsed: TimeInterval,
        stablePublishInterval: TimeInterval,
        visibleDraftSnapshotCount: Int,
        oneLineViolationCount: Int,
        progressVisible: Bool,
        firstStableLatency: TimeInterval?,
        recognitionFirstStableLatency: TimeInterval?,
        firstVisibleDraftLatency: TimeInterval?,
        recognitionFirstVisibleDraftLatency: TimeInterval?,
        recognizedSubtitleCount: Int,
        placeholderGapCount: Int,
        placeholderGapCoverage: TimeInterval,
        placeholderLatency: TimeInterval?
    ) -> [String: AutomationLogValue] {
        var fields = Self.whisperProgressiveProofAccuracyFirstLivePublishFields(
            snapshot: packet.snapshot
        )
        fields.merge([
            "window_sequence": .int(packet.sequence),
            "window_start": .double(packet.windowRange.start),
            "window_end": .double(packet.windowRange.end),
            "generated_through": .double(packet.snapshot.generatedThrough ?? 0),
            "progress_fraction": .double(packet.progress.fraction),
            "is_final": .bool(packet.isFinal),
            "window_strategy": .string(packet.windowStrategyID.rawValue),
            "planned_window_count": .int(packet.plannedWindowCount),
            "effective_window_sec": .double(packet.effectiveWindowDuration),
            "subtitle_count": .int(subtitleCount),
            "recognized_subtitle_count": .int(recognizedSubtitleCount),
            "placeholder_gap_count": .int(placeholderGapCount),
            "placeholder_gap_coverage_sec": .double(placeholderGapCoverage),
            "protected_row_count": .int(protectedCount),
            "visible_draft_snapshot_count": .int(visibleDraftSnapshotCount),
            "one_line_violation_count": .int(oneLineViolationCount),
            "progress_visible": .bool(progressVisible),
            "proof_elapsed_sec": .double(proofElapsed),
            "recognition_elapsed_sec": .double(recognitionElapsed),
            "stable_publish_interval_sec": .double(stablePublishInterval),
            "status": .string("ok")
        ], uniquingKeysWith: { _, new in new })
        if let firstStableLatency {
            fields["first_stable_latency_sec"] = .double(firstStableLatency)
        }
        if let recognitionFirstStableLatency {
            fields["recognition_first_stable_latency_sec"] = .double(recognitionFirstStableLatency)
        }
        if let firstVisibleDraftLatency {
            fields["first_visible_draft_latency_sec"] = .double(firstVisibleDraftLatency)
        }
        if let recognitionFirstVisibleDraftLatency {
            fields["recognition_first_visible_draft_latency_sec"] = .double(recognitionFirstVisibleDraftLatency)
        }
        if let placeholderLatency {
            fields["placeholder_latency_sec"] = .double(placeholderLatency)
        }
        if let metrics = packet.audioPreprocessingMetrics {
            fields.merge(Self.whisperAudioPreprocessingFields(metrics), uniquingKeysWith: { _, new in new })
        }
        if let metrics = packet.runtimeMetrics {
            fields.merge(Self.whisperProgressiveRuntimeFields(metrics), uniquingKeysWith: { _, new in new })
        }
        return fields
    }

    private static func whisperProgressiveProofAccuracyFirstLivePublishFields(
        snapshot: WhisperRecognitionDraftTimelineSnapshot
    ) -> [String: AutomationLogValue] {
        let stableRowCount = whisperProgressiveProofVisibleDraftRowCount(
            in: snapshot,
            matching: [.stableDraft, .userEdited, .finalized]
        )
        let recognizingRowCount = whisperProgressiveProofVisibleDraftRowCount(
            in: snapshot,
            matching: [.recognizing]
        )
        return [
            "stable_row_count": .int(stableRowCount),
            "recognizing_row_count": .int(recognizingRowCount),
            "recognizing_rows_hidden_for_accuracy": .int(recognizingRowCount),
            "published_recognizing_row_count": .int(0),
            "live_accuracy_policy": .string("stable_rows_only")
        ]
    }

    private static func whisperProgressiveProofVisibleDraftRowCount(
        in snapshot: WhisperRecognitionDraftTimelineSnapshot,
        matching states: Set<WhisperRecognitionDraftState>
    ) -> Int {
        snapshot.rows.filter { row in
            states.contains(row.state)
                && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
    }

    private static func whisperProgressiveProofMediaURL(
        environment: [String: String],
        fileManager: FileManager
    ) -> URL {
        if let path = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_PATH"],
           !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return URL(fileURLWithPath: path)
        }
        let filename = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MEDIA_FILENAME"] ?? "taption-heydealer-first180s.mp4"
        return progressiveDocumentsDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperProof", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    private static func whisperProgressiveProofModelID(
        environment: [String: String]
    ) -> WhisperRecognitionModelID {
        let rawValue = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_MODEL_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawValue,
              !rawValue.isEmpty,
              let modelID = WhisperRecognitionModelID(rawValue: rawValue) else {
            return .smallMultilingual
        }
        return modelID
    }

    private static func whisperProgressiveProofSTT2ModelID(
        environment: [String: String]
    ) -> WhisperRecognitionModelID {
        let rawValue = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_STT2_MODEL_ID"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawValue,
              !rawValue.isEmpty,
              let modelID = WhisperRecognitionModelID(rawValue: rawValue) else {
            return WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        }
        return modelID
    }

    private static func whisperProgressiveProofVADWindowPolicy(
        environment: [String: String]
    ) -> WhisperRecognitionVADWindowPolicyID {
        let rawValue = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_VAD_POLICY"]
            ?? environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_VAD_WINDOW_POLICY"]
        return WhisperRecognitionVADWindowPolicyID.normalized(rawValue) ?? .productionDefault
    }

    private static func whisperProgressiveProofVADPolicyFields(
        _ policy: WhisperRecognitionVADWindowPolicyID
    ) -> [String: AutomationLogValue] {
        [
            "proof_vad_policy": .string(policy.rawValue),
            "vad_policy": .string(policy.rawValue),
            "vad_window_policy": .string(policy.rawValue),
            "vad_benchmark_variant_id": .string(whisperProgressiveProofVADBenchmarkVariantID(policy)),
            "vad_preparation_skipped": .bool(policy == .disabled),
            "vad_stt_window_policy": .string(whisperProgressiveProofVADSTTWindowPolicy(policy))
        ]
    }

    private static func whisperProgressiveProofVADBenchmarkVariantID(
        _ policy: WhisperRecognitionVADWindowPolicyID
    ) -> String {
        switch policy {
        case .disabled:
            return "baseline_no_vad_windows"
        case .raw:
            return "vad_raw_windows"
        case .overlapMerge:
            return "vad_overlap_merge_windows"
        }
    }

    private static func whisperProgressiveProofVADSTTWindowPolicy(
        _ policy: WhisperRecognitionVADWindowPolicyID
    ) -> String {
        switch policy {
        case .disabled:
            return "duration_windows"
        case .raw:
            return "raw_detector_ranges"
        case .overlapMerge:
            return "padded_overlap_merge"
        }
    }

    private static func whisperProgressiveProofPreprocessingMode(
        environment: [String: String]
    ) -> WhisperAudioPreprocessingMode {
        let rawValue = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_PREPROCESSING_MODE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let rawValue,
              !rawValue.isEmpty,
              let mode = WhisperAudioPreprocessingMode(rawValue: rawValue) else {
            return .denoisePlusClearVoice
        }
        return mode
    }

    private static func whisperProgressiveProofLogURL(
        environment: [String: String],
        fileManager: FileManager
    ) -> URL {
        let filename = environment["TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF_LOG_FILENAME"] ?? "whisper-progressive-proof.jsonl"
        return progressiveDocumentsDirectory(fileManager: fileManager)
            .appendingPathComponent("WhisperProof", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    private static func writeWhisperProgressiveProofTranscriptArtifacts(
        rows: [WhisperRecognitionDraftRow],
        proofLogURL: URL,
        fileManager: FileManager = .default
    ) throws -> WhisperProgressiveProofTranscriptArtifact {
        let artifactDirectory = proofLogURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: artifactDirectory, withIntermediateDirectories: true)
        let baseName = proofLogURL.deletingPathExtension().lastPathComponent
        let textURL = artifactDirectory.appendingPathComponent("\(baseName)-hypothesis.txt", isDirectory: false)
        let timedURL = artifactDirectory.appendingPathComponent("\(baseName)-hypothesis-timed.json", isDirectory: false)
        var normalizedRows: [WhisperRecognitionDraftRow] = []
        for row in rows {
            let text = row.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            normalizedRows.append(
                WhisperRecognitionDraftRow(
                    id: row.id,
                    start: row.start,
                    end: row.end,
                    text: text,
                    speakerID: row.speakerID,
                    confidence: row.confidence,
                    state: row.state,
                    sourceWindowID: row.sourceWindowID
                )
            )
        }
        normalizedRows.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        let transcriptText = normalizedRows.map { $0.text }.joined(separator: "\n")
        let transcriptData = Data(transcriptText.utf8)
        try transcriptData.write(to: textURL, options: Data.WritingOptions.atomic)

        var timedRows: [[String: Any]] = []
        for row in normalizedRows {
            let timedRow: [String: Any] = [
                "id": row.id.uuidString,
                "start": row.start,
                "end": row.end,
                "duration": max(0, row.end - row.start),
                "text": row.text,
                "state": row.state.rawValue,
                "speaker_id": row.speakerID ?? "",
                "source_window_id": row.sourceWindowID?.uuidString ?? ""
            ]
            timedRows.append(timedRow)
        }
        let timedPayload: [String: Any] = [
            "schema_version": "taption.whisper_progressive_hypothesis.v1",
            "row_count": normalizedRows.count,
            "rows": timedRows
        ]
        let timedData = try JSONSerialization.data(
            withJSONObject: timedPayload,
            options: [.prettyPrinted, .sortedKeys]
        )
        try timedData.write(to: timedURL, options: Data.WritingOptions.atomic)

        return WhisperProgressiveProofTranscriptArtifact(
            textURL: textURL,
            timedURL: timedURL,
            rowCount: normalizedRows.count,
            textByteCount: transcriptData.count,
            textSHA256: WhisperProgressiveProofAuditPolicy.dataHash(transcriptData),
            timedByteCount: timedData.count,
            timedSHA256: WhisperProgressiveProofAuditPolicy.dataHash(timedData)
        )
    }

    private static func whisperProgressiveProofTranscriptArtifactFields(
        _ artifact: WhisperProgressiveProofTranscriptArtifact
    ) -> [String: AutomationLogValue] {
        [
            "hypothesis_transcript_status": .string("written"),
            "hypothesis_transcript_filename": .string(artifact.textURL.lastPathComponent),
            "hypothesis_transcript_sha256": .string(artifact.textSHA256),
            "hypothesis_transcript_utf8_byte_count": .int(artifact.textByteCount),
            "hypothesis_transcript_row_count": .int(artifact.rowCount),
            "hypothesis_timed_transcript_filename": .string(artifact.timedURL.lastPathComponent),
            "hypothesis_timed_transcript_sha256": .string(artifact.timedSHA256),
            "hypothesis_timed_transcript_byte_count": .int(artifact.timedByteCount)
        ]
    }

    private static func whisperProgressiveProofModelBaseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL
            .appendingPathComponent("WhisperModels", isDirectory: true)
            .appendingPathComponent("ProgressiveProof", isDirectory: true)
    }

    private static func progressiveDocumentsDirectory(fileManager: FileManager) -> URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private static func progressiveEnvironmentFlag(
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

    private static func environmentDouble(
        _ key: String,
        in environment: [String: String],
        defaultValue: Double
    ) -> Double {
        guard let value = environment[key],
              let parsed = Double(value),
              parsed.isFinite,
              parsed > 0 else {
            return defaultValue
        }
        return parsed
    }
}
