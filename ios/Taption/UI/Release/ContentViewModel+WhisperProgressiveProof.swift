import AVFoundation
import CryptoKit
import CoreGraphics
import Foundation
import UIKit

nonisolated enum WhisperProgressiveProofMetricPolicy {
    static func oneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    static func progressIsVisible(fraction: Double) -> Bool {
        fraction.isFinite && fraction >= 0 && fraction <= 1
    }

    static func progressiveUpdateCount(visibleDraftSnapshotCount: Int) -> Int {
        max(0, visibleDraftSnapshotCount - 1)
    }
}

nonisolated enum WhisperProgressiveProofAuditPolicy {
    static let editedTextHashAlgorithm = "sha256_utf8"

    static func textHash(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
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
            "playback_preview_ready": .bool(player != nil),
            "idle_timer_disabled_for_proof": .bool(true),
            "status": .string("started")
        ]
        startedFields.merge(auditFields, uniquingKeysWith: { _, new in new })
        logAutomation("whisper_progressive_proof_requested", fields: startedFields)
        proofLogger.log("whisper_progressive_proof_requested", fields: startedFields)

        whisperProgressiveProofTask = Task { [weak self] in
            let previousIdleTimerDisabled = await MainActor.run {
                let previous = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
                return previous
            }
            defer {
                Task { @MainActor in
                    UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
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
        proofLogger: WhisperDeviceProofFileEventLogger
    ) async {
        do {
            let coldStartedAt = prewarmBeforeTimer ? nil : Date()
            let coldStartedUptime = prewarmBeforeTimer ? nil : ProcessInfo.processInfo.systemUptime
            let runtime = WhisperKitRecognitionRuntime()
            let install = try await runtime.downloadModelForProgressiveProof(
                modelID,
                downloadBase: modelBaseURL
            )
            guard let modelURL = install.localURL else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
            let startedAt: Date
            let startedUptime: TimeInterval
            let modelPreparedUptime: TimeInterval
            let modelPrepareElapsed: TimeInterval
            let proofTimingBaseline: String
            let prestartPrepareElapsed: TimeInterval?
            let whisperKitPrepare: WhisperKitRecognitionPreparationResult
            if prewarmBeforeTimer {
                let prestartPrepareStarted = ProcessInfo.processInfo.systemUptime
                whisperKitPrepare = try await runtime.prepareSmallModel(from: modelURL)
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
                startedAt = Date()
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
                startedAt = coldStartedAt ?? Date()
                startedUptime = coldStartedUptime ?? ProcessInfo.processInfo.systemUptime
                let placeholderFields = installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "proof_started",
                    startedUptime: startedUptime
                )
                proofLogger.log("whisper_progressive_placeholder_timeline_installed", fields: placeholderFields)
                whisperKitPrepare = try await runtime.prepareSmallModel(from: modelURL)
                modelPreparedUptime = ProcessInfo.processInfo.systemUptime
                modelPrepareElapsed = modelPreparedUptime - startedUptime
            }
            let stream = await runtime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: scratchURL,
                duration: duration,
                windowDuration: windowDuration,
                localeIdentifier: localeIdentifier,
                sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
                performanceProfile: performanceProfile,
                windowStrategy: windowStrategy,
                preprocessingMode: preprocessingMode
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
            for try await packet in stream {
                snapshotCount += 1
                lastPacket = packet
                lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
                applyWhisperProgressiveSnapshot(packet)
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
                    let sample = await performWhisperProgressiveInteractiveProofSample(
                        segment: first,
                        packet: packet
                    )
                    editAudit = sample.editAudit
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
                if let editAudit {
                    fields.merge(
                        whisperProgressiveProofEditAuditFields(editAudit),
                        uniquingKeysWith: { _, new in new }
                    )
                }
                proofLogger.log("whisper_progressive_review_snapshot", fields: fields)
            }
            let progressiveUpdateCount = WhisperProgressiveProofMetricPolicy.progressiveUpdateCount(
                visibleDraftSnapshotCount: visibleDraftSnapshotCount
            )
            let elapsed = Date().timeIntervalSince(startedAt)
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
                "elapsed_sec": .double(elapsed),
                "status": .string("ok")
            ]
            if let editAudit {
                fields.merge(
                    whisperProgressiveProofEditAuditFields(editAudit),
                    uniquingKeysWith: { _, new in new }
                )
            }
            if let lastPacket {
                fields["window_strategy"] = .string(lastPacket.windowStrategyID.rawValue)
                fields["planned_window_count"] = .int(lastPacket.plannedWindowCount)
                fields["effective_window_sec"] = .double(lastPacket.effectiveWindowDuration)
            }
            if let lastAudioPreprocessingMetrics {
                fields.merge(
                    Self.whisperAudioPreprocessingFields(lastAudioPreprocessingMetrics),
                    uniquingKeysWith: { _, new in new }
                )
            }
            if let runtimeMetrics = lastPacket?.runtimeMetrics {
                fields.merge(
                    Self.whisperProgressiveRuntimeFields(runtimeMetrics),
                    uniquingKeysWith: { _, new in new }
                )
            }
            fields.merge(auditFields, uniquingKeysWith: { _, new in new })
            statusMessage = "Auto Caption complete · \(subtitles.count) draft rows"
            logAutomation("whisper_progressive_proof_completed", fields: fields)
            proofLogger.log("whisper_progressive_proof_completed", fields: fields)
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
                Task { @MainActor in
                    guard let self else { return }
                    self.syncPlaybackState(currentTime: currentTime)
                    self.setPlaybackActive(self.playbackController.isPlaying)
                }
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
            totalFrames: max(1, Int((duration * fps).rounded())),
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
    ) async -> WhisperProgressiveProofInteractiveSample {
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
        if playbackWasReady {
            togglePlayback(preservingSelectionForEditing: true)
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        let playbackActiveAfterStart = isPlaying
        let frameAfterPlaybackStart = videoState.currentFrame
        if isPlaying {
            togglePlayback(preservingSelectionForEditing: true)
        }
        let playbackElapsed = ProcessInfo.processInfo.systemUptime - playbackStarted

        var fields: [String: AutomationLogValue] = [
            "segment_id": .string(segment.id.uuidString),
            "edited_segment_id": .string(segment.id.uuidString),
            "window_sequence": .int(packet.sequence),
            "recognition_stream_active": .bool(!packet.isFinal),
            "edit_elapsed_ms": .double(editElapsed * 1_000),
            "seek_elapsed_ms": .double(seekElapsed * 1_000),
            "playback_toggle_elapsed_ms": .double(playbackElapsed * 1_000),
            "playback_ready": .bool(playbackWasReady),
            "playback_active_after_start": .bool(playbackActiveAfterStart),
            "target_frame": .int(targetFrame),
            "frame_after_playback_start": .int(frameAfterPlaybackStart),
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
        return WhisperProgressiveProofInteractiveSample(editAudit: editAudit, fields: fields)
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
        var fields: [String: AutomationLogValue] = [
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
        ]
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
