import Foundation

extension ContentViewModel {
    nonisolated static let whisperProgressiveRecognitionSourceLabel = "WhisperKit Progressive Draft"
    nonisolated private static let whisperMenuInitialDownloadProgress = 0.02
    nonisolated private static let whisperMenuInitialRecognitionProgress = 0.02

    nonisolated static func whisperMenuRecognitionDuration(
        videoDuration: TimeInterval,
        proofClipLimit: TimeInterval
    ) -> TimeInterval {
        max(1, videoDuration > 0 ? videoDuration : proofClipLimit)
    }

    nonisolated private static func nextWhisperMenuDownloadDisplayProgress(current: Double) -> Double {
        let clampedCurrent = min(max(current, whisperMenuInitialDownloadProgress), 0.985)
        if clampedCurrent < 0.84 {
            return min(0.84, clampedCurrent + 0.045)
        }
        return min(0.985, clampedCurrent + max(0.002, (0.985 - clampedCurrent) * 0.12))
    }

    nonisolated private static func whisperMenuDownloadDisplayStage(_ progress: Double) -> String {
        progress >= 0.9 ? "Finalizing" : "Downloading"
    }

    func applyWhisperProgressiveSnapshot(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel
    ) {
        let selectedBefore = selectedSubtitleID
        let playheadFrameBefore = videoState.currentFrame
        let protectedSegments = subtitles.filter { segment in
            whisperProgressiveProtectedRanges[segment.id] != nil
        }
        let protectedRanges = Array(whisperProgressiveProtectedRanges.values)
        let generatedSegments = Self.subtitleSegments(
            from: packet.snapshot,
            sourceLabel: sourceLabel
        )
        .filter { segment in
            guard whisperProgressiveProtectedRanges[segment.id] == nil else { return false }
            return !protectedRanges.contains { Self.rangesOverlap(segment, $0) }
        }
        let stableDraftRowCount = Self.visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.stableDraft, .userEdited, .finalized]
        )
        let recognizingDraftRowCount = Self.visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.recognizing]
        )
        let merged = SubtitleTimelineRows.renumber(
            (generatedSegments + protectedSegments).sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        )
        subtitles = merged
        if let selectedBefore,
           merged.contains(where: { $0.id == selectedBefore }) {
            selectedSubtitleID = selectedBefore
        } else {
            selectedSubtitleID = nil
        }
        statusMessage = Self.whisperProgressiveStatusMessage(
            progress: packet.progress,
            subtitleCount: merged.count
        )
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
            "stable_row_count": .int(stableDraftRowCount),
            "recognizing_row_count": .int(recognizingDraftRowCount),
            "visible_generated_row_count": .int(generatedSegments.count),
            "one_line_violation_count": .int(Self.oneLineViolationCount(in: generatedSegments)),
            "short_duration_row_count": .int(Self.shortDurationRowCount(in: generatedSegments)),
            "long_duration_row_count": .int(Self.longDurationRowCount(in: generatedSegments)),
            "protected_row_count": .int(protectedSegments.count),
            "subtitle_count": .int(merged.count),
            "selected_before": .string(selectedBefore?.uuidString ?? ""),
            "selected_after": .string(selectedSubtitleID?.uuidString ?? ""),
            "playhead_frame_before": .int(playheadFrameBefore),
            "playhead_frame_after": .int(videoState.currentFrame),
            "status": .string("ok")
        ]
        if let metrics = packet.audioPreprocessingMetrics {
            fields.merge(Self.whisperAudioPreprocessingFields(metrics), uniquingKeysWith: { _, new in new })
        }
        logAutomation("whisper_progressive_review_snapshot", fields: fields)
    }

    func markWhisperProgressiveSegmentEditedIfNeeded(segmentID: UUID) {
        guard let segment = subtitle(for: segmentID),
              segment.source == Self.whisperProgressiveRecognitionSourceLabel
        else {
            return
        }
        protectWhisperProgressiveSegment(segment, reason: "direct_edit")
    }

    func syncWhisperProgressiveProtectedRanges(afterUserEditFrom before: [SubtitleSegment]) {
        guard !subtitles.isEmpty else {
            whisperProgressiveProtectedRanges.removeAll()
            return
        }

        var beforeByID: [UUID: SubtitleSegment] = [:]
        beforeByID.reserveCapacity(before.count)
        for segment in before {
            beforeByID[segment.id] = segment
        }

        let currentIDs = Set(subtitles.map(\.id))
        whisperProgressiveProtectedRanges = whisperProgressiveProtectedRanges.filter { currentIDs.contains($0.key) }

        for segment in subtitles where segment.source == Self.whisperProgressiveRecognitionSourceLabel {
            if let previous = beforeByID[segment.id] {
                guard Self.didUserEditWhisperProgressiveSegment(previous, segment) else { continue }
                protectWhisperProgressiveSegment(segment, reason: "changed")
            } else {
                protectWhisperProgressiveSegment(segment, reason: "derived")
            }
        }
    }

    private static func subtitleSegments(
        from snapshot: WhisperRecognitionDraftTimelineSnapshot,
        sourceLabel: String
    ) -> [SubtitleSegment] {
        let jobID = UUID()
        let visiblePackets = snapshot.rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized, .recognizing:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .pending, .failedRange:
                    return false
                }
            }
            .enumerated()
            .map { offset, row in
                RecognitionDraftSubtitlePacket(
                    id: row.id,
                    jobID: jobID,
                    windowID: row.sourceWindowID,
                    start: row.start,
                    end: row.end,
                    text: row.text,
                    speakerID: row.speakerID,
                    isStable: row.state != .recognizing,
                    sequence: offset + 1
                )
            }

        return WhisperSubtitlePackagingPolicy.sanitizedDrafts(from: visiblePackets)
            .enumerated()
            .map { offset, row in
                let start = max(0, row.start)
                return SubtitleSegment(
                    id: row.id,
                    index: offset + 1,
                    start: start,
                    end: max(start + WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec, row.end),
                    text: row.text,
                    speaker: row.speakerID,
                    source: sourceLabel
                )
            }
    }

    private static func oneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    private static func shortDurationRowCount(in segments: [SubtitleSegment]) -> Int {
        let minimumDuration = WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec
        return segments.filter { $0.end - $0.start < minimumDuration - 0.001 }.count
    }

    private static func longDurationRowCount(in segments: [SubtitleSegment]) -> Int {
        let maximumDuration = WhisperSubtitlePackagingProfile.koreanInitial.hardMaxDurationSec
        return segments.filter { $0.end - $0.start > maximumDuration + 0.001 }.count
    }

    private static func visibleWhisperDraftRowCount(
        in snapshot: WhisperRecognitionDraftTimelineSnapshot,
        matching states: Set<WhisperRecognitionDraftState>
    ) -> Int {
        snapshot.rows.filter { row in
            states.contains(row.state)
                && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
    }

    private static func rangesOverlap(
        _ segment: SubtitleSegment,
        _ range: RecognitionTimeRange
    ) -> Bool {
        segment.end > range.start && segment.start < range.end
    }

    static func whisperAudioPreprocessingFields(
        _ metrics: WhisperRecognitionAudioProcessingMetrics
    ) -> [String: AutomationLogValue] {
        [
            "audio_preprocessing_mode": .string(metrics.mode.rawValue),
            "audio_preprocessing_denoise": .bool(metrics.denoiseApplied),
            "audio_preprocessing_clear_voice": .bool(metrics.clearVoiceApplied),
            "audio_preprocessing_input_rms_dbfs": .double(metrics.inputRMSDBFS),
            "audio_preprocessing_output_rms_dbfs": .double(metrics.outputRMSDBFS),
            "audio_preprocessing_input_peak_dbfs": .double(metrics.inputPeakDBFS),
            "audio_preprocessing_output_peak_dbfs": .double(metrics.outputPeakDBFS),
            "audio_preprocessing_gain_db": .double(metrics.appliedGainDB),
            "audio_preprocessing_limiter_guard": .bool(metrics.limiterGuardApplied)
        ]
    }

    private func protectWhisperProgressiveSegment(
        _ segment: SubtitleSegment,
        reason: String
    ) {
        whisperProgressiveProtectedRanges[segment.id] = RecognitionTimeRange(
            start: segment.start,
            end: segment.end
        )
        logAutomation(
            "whisper_progressive_user_edit_protected",
            fields: [
                "segment_id": .string(segment.id.uuidString),
                "start_sec": .double(segment.start),
                "end_sec": .double(segment.end),
                "reason": .string(reason),
                "status": .string("ok")
            ]
        )
    }

    private static func didUserEditWhisperProgressiveSegment(
        _ previous: SubtitleSegment,
        _ current: SubtitleSegment
    ) -> Bool {
        guard previous.source == whisperProgressiveRecognitionSourceLabel
            || current.source == whisperProgressiveRecognitionSourceLabel
        else {
            return false
        }
        return previous.start != current.start
            || previous.end != current.end
            || previous.text != current.text
            || previous.speaker != current.speaker
            || previous.speakerLineAssignments != current.speakerLineAssignments
            || previous.isGap != current.isGap
            || previous.source != current.source
    }

    private static func whisperProgressiveStatusMessage(
        progress: WhisperRecognitionProgressState,
        subtitleCount: Int
    ) -> String {
        let percent = Int((progress.fraction * 100).rounded())
        return "Auto Caption \(percent)% · \(subtitleCount) draft rows"
    }
}

extension ContentViewModel {
    func selectWhisperRecognitionModel(_ modelID: WhisperRecognitionModelID) {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        updateWhisperRecognitionMenuState(
            selectedModelID: modelID,
            phase: whisperRecognitionMenuState.phase.isBusy ? whisperRecognitionMenuState.phase : .idle,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: descriptor.map { "\($0.displayName) selected" } ?? "Unknown model selected"
        )
        logAutomation(
            "whisper_menu_model_selected",
            fields: [
                "model_id": .string(modelID.rawValue),
                "gate": .string(descriptor?.gate.rawValue ?? "unknown"),
                "status": .string("ok")
            ]
        )
    }

    func downloadSelectedWhisperRecognitionModel() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("download_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_download_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("started")
            ]
        )

        startWhisperModelDownloadProgressTicker(modelID: modelID)
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID)
        }
    }

    func cancelWhisperRecognitionModelDownload() {
        guard let task = whisperModelDownloadTask else {
            logAutomation(
                "whisper_menu_model_download_cancel_ignored",
                fields: [
                    "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                    "reason": .string("not_downloading")
                ]
            )
            return
        }
        task.cancel()
        whisperModelDownloadTask = nil
        whisperModelDownloadProgressTask?.cancel()
        whisperModelDownloadProgressTask = nil
        cleanupWhisperMenuPartialDownload(modelID: whisperRecognitionMenuState.selectedModelID)
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Model download cancelled"
        )
        logAutomation(
            "whisper_menu_model_download_cancelled",
            fields: [
                "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "progress_fraction": .double(whisperRecognitionMenuState.progressFraction),
                "status": .string("cancelled")
            ]
        )
    }

    func deleteSelectedWhisperRecognitionModel() {
        let modelID = whisperRecognitionMenuState.selectedModelID
        if whisperRecognitionMenuState.isRecognitionRunning {
            stopWhisperRecognition()
        }
        guard whisperMenuModelCanDelete(modelID) else {
            rejectWhisperMenuAction("delete_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .deleting,
            progressFraction: 0,
            detailText: "Deleting \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_delete_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                "status": .string("started")
            ]
        )

        Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDelete(modelID: modelID)
        }
    }

    func startWhisperRecognition() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "model_gate")
            return
        }
        guard let mediaURL = selectedVideoURL else {
            rejectWhisperMenuAction("start_recognition", modelID: modelID, reason: "missing_video")
            return
        }

        let resourceProfile = DeviceResourceManager.currentProfile()
        let performanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: performanceProfile.firstProofClipLimit
        )
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, vad: .running)
        )
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "media_filename": .string(mediaURL.lastPathComponent),
            "duration_sec": .double(duration),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "duration_policy": .string("full_video"),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
            "progress_visible": .bool(true),
            "status": .string("started")
        ]
        fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, vad: .running), uniquingKeysWith: { _, new in new })
        logAutomation("whisper_menu_recognition_started", fields: fields)

        whisperUserRecognitionTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuRecognition(
                mediaURL: mediaURL,
                modelID: modelID,
                duration: duration,
                performanceProfile: performanceProfile
            )
        }
    }

    func stopWhisperRecognition() {
        guard let task = whisperUserRecognitionTask else {
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption is not running",
                ensembleIndicators: WhisperRecognitionMenuState.defaultEnsembleIndicators
            )
            logAutomation(
                "whisper_menu_recognition_stop_ignored",
                fields: ["reason": .string("not_running")]
            )
            return
        }
        task.cancel()
        whisperUserRecognitionTask = nil
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Auto Caption stopped",
            ensembleIndicators: WhisperRecognitionMenuState.defaultEnsembleIndicators
        )
        statusMessage = "Auto Caption stopped."
        logAutomation(
            "whisper_menu_recognition_stopped",
            fields: [
                "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "status": .string("cancelled")
            ]
        )
    }

    private var canRunWhisperMenuModelOperation: Bool {
        guard !whisperRecognitionMenuState.phase.isBusy else {
            logAutomation(
                "whisper_menu_action_ignored",
                fields: [
                    "reason": .string("busy"),
                    "phase": .string(whisperRecognitionMenuState.phase.rawValue)
                ]
            )
            return false
        }
        return true
    }

    private func performWhisperMenuModelDownload(modelID: WhisperRecognitionModelID) async {
        defer {
            whisperModelDownloadTask = nil
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
        }
        do {
            let record = try await downloadWhisperMenuModel(modelID)
            try Task.checkCancellation()
            guard let modelURL = record.localURL else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            whisperMenuModelURLsByID[modelID] = modelURL
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) downloaded"
            )
            logAutomation(
                "whisper_menu_model_download_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(record.checksum ?? ""),
                    "status": .string("ok")
                ]
            )
        } catch is CancellationError {
            cleanupWhisperMenuPartialDownload(modelID: modelID)
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Model download cancelled"
            )
            logAutomation(
                "whisper_menu_model_download_cancelled",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: whisperMenuDownloadFailureDetail(modelID: modelID, error: error)
            )
            logAutomation(
                "whisper_menu_model_download_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                    ),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func startWhisperModelDownloadProgressTicker(modelID: WhisperRecognitionModelID) {
        whisperModelDownloadProgressTask?.cancel()
        whisperModelDownloadProgressTask = Task { @MainActor [weak self] in
            var progress = 0.08
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard let self else { return }
                guard self.whisperRecognitionMenuState.phase == .downloading,
                      self.whisperRecognitionMenuState.selectedModelID == modelID
                else {
                    return
                }
                progress = Self.nextWhisperMenuDownloadDisplayProgress(
                    current: max(progress, self.whisperRecognitionMenuState.progressFraction)
                )
                let displayStage = Self.whisperMenuDownloadDisplayStage(progress)
                self.updateWhisperRecognitionMenuState(
                    phase: .downloading,
                    progressFraction: progress,
                    detailText: "\(displayStage) \(self.whisperMenuModelDisplayName(modelID))"
                )
                self.logAutomation(
                    "whisper_menu_model_download_progress",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "progress_fraction": .double(progress),
                        "display_stage": .string(displayStage.lowercased()),
                        "status": .string("running")
                    ]
                )
            }
        }
    }

    private func cleanupWhisperMenuPartialDownload(modelID: WhisperRecognitionModelID) {
        guard !whisperRecognitionMenuState.installedModelIDs.contains(modelID) else { return }
        let fileManager = FileManager.default
        let directoryURL = Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        guard fileManager.fileExists(atPath: directoryURL.path) else { return }

        do {
            try fileManager.removeItem(at: directoryURL)
            whisperMenuModelURLsByID[modelID] = nil
            logAutomation(
                "whisper_menu_model_partial_download_removed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "path_tail": .string(directoryURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "whisper_menu_model_partial_download_remove_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func performWhisperMenuModelDelete(modelID: WhisperRecognitionModelID) async {
        do {
            let fileManager = FileManager.default
            let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
                for: modelID,
                recordedURL: whisperMenuModelURLsByID[modelID],
                fileManager: fileManager
            )
            var deletedPathTails: [String] = []
            for deleteURL in deleteURLs where fileManager.fileExists(atPath: deleteURL.path) {
                try fileManager.removeItem(at: deleteURL)
                deletedPathTails.append(deleteURL.lastPathComponent)
            }
            whisperMenuModelURLsByID[modelID] = nil
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.remove(modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                phase: .idle,
                progressFraction: 0,
                detailText: "\(whisperMenuModelDisplayName(modelID)) deleted"
            )
            logAutomation(
                "whisper_menu_model_delete_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "deleted_path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "delete_candidate_count": .int(deleteURLs.count),
                    "runtime_download_supported": .bool(whisperMenuModelCanDownload(modelID)),
                    "status": .string("ok")
                ]
            )
        } catch {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: 0,
                detailText: "Model delete failed"
            )
            logAutomation(
                "whisper_menu_model_delete_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }
    }

    private func performWhisperMenuRecognition(
        mediaURL: URL,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) async {
        defer { whisperUserRecognitionTask = nil }
        do {
            let record = try await ensureWhisperMenuModelDownloaded(modelID)
            guard let modelURL = record.localURL ?? whisperMenuModelURLsByID[modelID] else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            whisperMenuModelURLsByID[modelID] = modelURL
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.insert(modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                phase: .recognizing,
                progressFraction: max(
                    whisperRecognitionMenuState.progressFraction,
                    Self.whisperMenuInitialRecognitionProgress
                ),
                detailText: "Auto Caption running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, vad: .running)
            )

            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("WhisperMenuRecognition", isDirectory: true)
            let runtime = WhisperKitRecognitionRuntime()
            let stream = await runtime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: scratchURL,
                duration: duration,
                windowDuration: WhisperRecognitionWindowStrategyID.defaultStrategy.defaultWindowDuration,
                localeIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "ko-KR",
                sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
                performanceProfile: performanceProfile,
                windowStrategy: .defaultStrategy
            )
            var snapshotCount = 0
            var lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
            var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
            for try await packet in stream {
                try Task.checkCancellation()
                snapshotCount += 1
                lastPacket = packet
                lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
                applyWhisperProgressiveSnapshot(packet)
                updateWhisperRecognitionMenuState(
                    phase: .recognizing,
                    progressFraction: packet.progress.fraction,
                    detailText: Self.whisperProgressiveStatusMessage(
                        progress: packet.progress,
                        subtitleCount: subtitles.count
                    )
                )
            }
            updateWhisperRecognitionMenuState(
                phase: .installed,
                progressFraction: 1,
                detailText: "Auto Caption complete",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .complete, vad: .complete)
            )
            statusMessage = "Auto Caption complete · \(subtitles.count) draft rows"
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "snapshot_count": .int(snapshotCount),
                "subtitle_count": .int(subtitles.count),
                "status": .string("ok")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .complete, vad: .complete), uniquingKeysWith: { _, new in new })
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
            logAutomation("whisper_menu_recognition_completed", fields: fields)
        } catch is CancellationError {
            cleanupWhisperMenuPartialDownload(modelID: modelID)
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: WhisperRecognitionMenuState.defaultEnsembleIndicators
            )
            logAutomation(
                "whisper_menu_recognition_cancelled",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "status": .string("cancelled")
                ]
            )
        } catch {
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption failed",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .failed, vad: .failed)
            )
            statusMessage = "Auto Caption failed."
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "error": .string(String(describing: error)),
                "status": .string("failed")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .failed, vad: .failed), uniquingKeysWith: { _, new in new })
            logAutomation("whisper_menu_recognition_failed", fields: fields)
        }
    }

    private func ensureWhisperMenuModelDownloaded(
        _ modelID: WhisperRecognitionModelID
    ) async throws -> WhisperRecognitionModelRecord {
        if let modelURL = whisperMenuModelURLsByID[modelID],
           FileManager.default.fileExists(atPath: modelURL.path) {
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: nil,
                updatedAt: Date()
            )
        }
        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        startWhisperModelDownloadProgressTicker(modelID: modelID)
        defer {
            whisperModelDownloadProgressTask?.cancel()
            whisperModelDownloadProgressTask = nil
        }
        return try await downloadWhisperMenuModel(modelID)
    }

    private func downloadWhisperMenuModel(_ modelID: WhisperRecognitionModelID) async throws -> WhisperRecognitionModelRecord {
        try Task.checkCancellation()
        let runtime = WhisperKitRecognitionRuntime()
        let record = try await runtime.downloadModel(
            modelID,
            downloadBase: Self.whisperMenuModelBaseURL(fileManager: .default)
        )
        try Task.checkCancellation()
        if let modelURL = record.localURL {
            whisperMenuModelURLsByID[modelID] = modelURL
        }
        return record
    }

    private func markWhisperMenuModelInstalled(_ modelID: WhisperRecognitionModelID, detailText: String) {
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            phase: .installed,
            progressFraction: 1,
            detailText: detailText
        )
    }

    private func rejectWhisperMenuAction(
        _ action: String,
        modelID: WhisperRecognitionModelID,
        reason: String
    ) {
        let detail: String
        switch reason {
        case "missing_video":
            detail = "Open a video before Auto Caption"
        case "model_missing":
            detail = "Download \(whisperMenuModelDisplayName(modelID)) before Auto Caption"
        case "model_gate":
            detail = whisperMenuModelGateDetail(modelID)
        default:
            detail = "Auto Caption action unavailable"
        }
        updateWhisperRecognitionMenuState(
            phase: .failed,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: detail
        )
        statusMessage = detail
        logAutomation(
            "whisper_menu_action_rejected",
            fields: [
                "action": .string(action),
                "model_id": .string(modelID.rawValue),
                "reason": .string(reason),
                "runtime_download_supported": .bool(
                    WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
                ),
                "status": .string("rejected")
            ]
        )
    }

    private func whisperMenuModelCanDownload(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
    }

    private func whisperMenuModelCanDelete(_ modelID: WhisperRecognitionModelID) -> Bool {
        WhisperRecognitionModelCatalog.descriptor(for: modelID) != nil
    }

    private func whisperMenuModelIsReadyForRecognition(_ modelID: WhisperRecognitionModelID) -> Bool {
        guard whisperRecognitionMenuState.installedModelIDs.contains(modelID),
              let modelURL = whisperMenuModelURLsByID[modelID] else {
            return false
        }
        return FileManager.default.fileExists(atPath: modelURL.path)
    }

    private func whisperMenuModelDisplayName(_ modelID: WhisperRecognitionModelID) -> String {
        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.displayName ?? modelID.rawValue
    }

    private func whisperMenuDownloadFailureDetail(
        modelID: WhisperRecognitionModelID,
        error: Error
    ) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        if let runtimeError = error as? WhisperKitRecognitionRuntimeError {
            switch runtimeError {
            case .unsupportedModel, .unsupportedRuntimeVariant:
                return "\(displayName) download failed · unsupported model variant"
            }
        }
        return "\(displayName) download failed"
    }

    private func whisperMenuModelGateDetail(_ modelID: WhisperRecognitionModelID) -> String {
        let displayName = whisperMenuModelDisplayName(modelID)
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "\(displayName) is not available for runtime download in this build"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return "\(displayName) is not enabled yet · manifest/checksum proof required"
        case "large_requires_small_pipeline_proof":
            return "\(displayName) is not enabled yet · Small pipeline proof required"
        default:
            return "\(displayName) is not enabled yet"
        }
    }

    private func updateWhisperRecognitionMenuState(
        selectedModelID: WhisperRecognitionModelID? = nil,
        installedModelIDs: Set<WhisperRecognitionModelID>? = nil,
        phase: WhisperRecognitionMenuPhase,
        progressFraction: Double,
        detailText: String,
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator]? = nil
    ) {
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: selectedModelID ?? whisperRecognitionMenuState.selectedModelID,
            installedModelIDs: installedModelIDs ?? whisperRecognitionMenuState.installedModelIDs,
            phase: phase,
            progressFraction: progressFraction,
            detailText: detailText,
            ensembleIndicators: ensembleIndicators ?? whisperRecognitionMenuState.ensembleIndicators
        )
    }

    private static func whisperMenuEnsembleIndicators(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [WhisperRecognitionEnsembleIndicator] {
        [
            WhisperRecognitionEnsembleIndicator(lane: .stt1, status: stt1),
            WhisperRecognitionEnsembleIndicator(lane: .stt2, status: stt2),
            WhisperRecognitionEnsembleIndicator(lane: .vad, status: vad)
        ]
    }

    private static func whisperMenuEnsembleFields(
        stt1: WhisperRecognitionEnsembleLaneStatus,
        stt2: WhisperRecognitionEnsembleLaneStatus = .off,
        vad: WhisperRecognitionEnsembleLaneStatus = .on
    ) -> [String: AutomationLogValue] {
        [
            "stt1_status": .string(stt1.rawValue),
            "stt2_status": .string(stt2.rawValue),
            "vad_status": .string(vad.rawValue)
        ]
    }

    private static func whisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL
            .appendingPathComponent("WhisperModels", isDirectory: true)
            .appendingPathComponent("Menu", isDirectory: true)
    }

    private static func whisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let folderName = descriptor?.runtimeVariant ?? modelID.rawValue
        return whisperMenuModelBaseURL(fileManager: fileManager)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private static func whisperMenuModelDeleteCandidateURLs(
        for modelID: WhisperRecognitionModelID,
        recordedURL: URL?,
        fileManager: FileManager
    ) -> [URL] {
        let baseURL = whisperMenuModelBaseURL(fileManager: fileManager).standardizedFileURL
        let candidates = [
            recordedURL,
            whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }

        var seen: Set<String> = []
        return candidates.filter { candidate in
            guard candidate.path != baseURL.path, !seen.contains(candidate.path) else {
                return false
            }
            seen.insert(candidate.path)
            return true
        }
    }
}
