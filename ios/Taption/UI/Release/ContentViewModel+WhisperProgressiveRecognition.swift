import Foundation
import UIKit

extension ContentViewModel {
    nonisolated static let whisperProgressiveRecognitionSourceLabel = "WhisperKit Progressive Draft"
    nonisolated static let whisperProgressivePlaceholderSourceLabel = "WhisperKit Progressive Silence"
    nonisolated private static let whisperMenuInitialDownloadProgress = 0.02
    nonisolated private static let whisperMenuInitialRecognitionProgress = 0.12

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
        if let dragSession = timelineDragSession {
            let replacedPending = pendingWhisperProgressiveSnapshot != nil
            pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
            statusMessage = "Auto Caption waiting for edit to finish"
            logAutomation(
                "whisper_progressive_snapshot_deferred_for_drag",
                fields: [
                    "window_sequence": .int(packet.sequence),
                    "window_start": .double(packet.windowRange.start),
                    "window_end": .double(packet.windowRange.end),
                    "is_final": .bool(packet.isFinal),
                    "progress_fraction": .double(packet.progress.fraction),
                    "active_drag_session": .string(Self.whisperProgressiveDragSessionName(dragSession)),
                    "replaced_pending_snapshot": .bool(replacedPending),
                    "subtitle_count": .int(subtitles.count),
                    "status": .string("deferred")
                ]
            )
            return
        }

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
        let recognizingRowIDs = Set(packet.snapshot.rows.compactMap { row -> UUID? in
            guard row.state == .recognizing,
                  !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                return nil
            }
            return row.id
        })
        let stableDraftRowCount = Self.visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.stableDraft, .userEdited, .finalized]
        )
        let recognizingDraftRowCount = Self.visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.recognizing]
        )
        let recognizedSegments = (generatedSegments + protectedSegments).sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let maintainsPlaceholderTimeline = whisperProgressiveRecognitionDuration != nil
            || !whisperProgressivePlaceholderSegmentIDs.isEmpty
        let placeholderSegments = maintainsPlaceholderTimeline
            ? Self.whisperProgressivePlaceholderSegments(
                around: recognizedSegments,
                duration: whisperProgressiveRecognitionDuration ?? max(videoState.duration, packet.windowRange.end),
                fps: videoState.normalizedFPS
            )
            : []
        let merged = SubtitleTimelineRows.renumber(
            (recognizedSegments + placeholderSegments).sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        )
        subtitles = merged
        let currentIDs = Set(merged.map(\.id))
        whisperProgressivePlaceholderSegmentIDs = Set(
            merged
                .filter { $0.isGap && $0.source == Self.whisperProgressivePlaceholderSourceLabel }
                .map(\.id)
        )
        whisperProgressiveRecognizingSegmentIDs = recognizingRowIDs
            .intersection(currentIDs)
            .subtracting(Set(whisperProgressiveProtectedRanges.keys))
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
            "recognized_subtitle_count": .int(recognizedSegments.filter { !$0.isGap }.count),
            "placeholder_gap_count": .int(whisperProgressivePlaceholderSegmentIDs.count),
            "placeholder_gap_coverage_sec": .double(Self.coverageDuration(of: placeholderSegments)),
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
        if let recognitionStartUptime = whisperProgressiveRecognitionStartUptime,
           let placeholderInstalledUptime = whisperProgressivePlaceholderInstalledUptime {
            fields["placeholder_latency_sec"] = .double(max(0, placeholderInstalledUptime - recognitionStartUptime))
        }
        if let metrics = packet.audioPreprocessingMetrics {
            fields.merge(Self.whisperAudioPreprocessingFields(metrics), uniquingKeysWith: { _, new in new })
        }
        if let metrics = packet.runtimeMetrics {
            fields.merge(Self.whisperProgressiveRuntimeFields(metrics), uniquingKeysWith: { _, new in new })
        }
        logAutomation("whisper_progressive_review_snapshot", fields: fields)
    }

    func flushPendingWhisperProgressiveSnapshotAfterDrag(reason: String) {
        guard timelineDragSession == nil,
              let pending = pendingWhisperProgressiveSnapshot
        else {
            return
        }
        pendingWhisperProgressiveSnapshot = nil
        logAutomation(
            "whisper_progressive_snapshot_deferred_applied",
            fields: [
                "window_sequence": .int(pending.packet.sequence),
                "window_start": .double(pending.packet.windowRange.start),
                "window_end": .double(pending.packet.windowRange.end),
                "is_final": .bool(pending.packet.isFinal),
                "reason": .string(reason),
                "protected_row_count": .int(whisperProgressiveProtectedRanges.count),
                "subtitle_count_before_apply": .int(subtitles.count),
                "status": .string("applied")
            ]
        )
        applyWhisperProgressiveSnapshot(pending.packet, sourceLabel: pending.sourceLabel)
    }

    @discardableResult
    func cleanupWhisperProgressiveTemporaryRows(reason: String) -> Int {
        pendingWhisperProgressiveSnapshot = nil
        let activeDragSession = timelineDragSession.map(Self.whisperProgressiveDragSessionName)
        let beforeCount = subtitles.count
        let candidateIDs = whisperProgressiveRecognizingSegmentIDs
        let candidatePlaceholderIDs = whisperProgressivePlaceholderSegmentIDs
        let preservedProtectedCount = subtitles.filter { segment in
            segment.source == Self.whisperProgressiveRecognitionSourceLabel &&
                whisperProgressiveProtectedRanges[segment.id] != nil
        }.count

        if timelineDragSession == nil {
            subtitles = subtitles.filter { segment in
                guard segment.source == Self.whisperProgressiveRecognitionSourceLabel,
                      candidateIDs.contains(segment.id),
                      whisperProgressiveProtectedRanges[segment.id] == nil
                else {
                    return !(segment.isGap && candidatePlaceholderIDs.contains(segment.id))
                }
                return false
            }
        }

        let removedCount = beforeCount - subtitles.count
        let currentIDs = Set(subtitles.map(\.id))
        whisperProgressiveRecognizingSegmentIDs = whisperProgressiveRecognizingSegmentIDs.intersection(currentIDs)
        whisperProgressivePlaceholderSegmentIDs = whisperProgressivePlaceholderSegmentIDs.intersection(currentIDs)
        whisperProgressiveProtectedRanges = whisperProgressiveProtectedRanges.filter { currentIDs.contains($0.key) }
        logAutomation(
            "whisper_progressive_temp_rows_cleanup",
            fields: [
                "reason": .string(reason),
                "candidate_recognizing_row_count": .int(candidateIDs.count),
                "candidate_placeholder_gap_count": .int(candidatePlaceholderIDs.count),
                "removed_row_count": .int(removedCount),
                "preserved_protected_row_count": .int(preservedProtectedCount),
                "active_drag_session": .string(activeDragSession ?? ""),
                "pending_snapshot_cleared": .bool(true),
                "subtitle_count": .int(subtitles.count),
                "status": .string(activeDragSession == nil ? "cleaned" : "deferred_for_drag")
            ]
        )
        return removedCount
    }

    @discardableResult
    func installWhisperProgressivePlaceholderTimeline(
        duration: TimeInterval,
        reason: String,
        startedUptime: TimeInterval?
    ) -> [String: AutomationLogValue] {
        let placeholderStarted = ProcessInfo.processInfo.systemUptime
        whisperProgressiveRecognitionDuration = max(1, duration)
        whisperProgressiveRecognitionStartUptime = startedUptime ?? placeholderStarted
        let placeholderSegments = Self.whisperProgressivePlaceholderSegments(
            around: [],
            duration: whisperProgressiveRecognitionDuration ?? duration,
            fps: videoState.normalizedFPS
        )
        subtitles = SubtitleTimelineRows.renumber(placeholderSegments)
        selectedSubtitleID = nil
        pendingWhisperProgressiveSnapshot = nil
        whisperProgressiveProtectedRanges.removeAll()
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs = Set(subtitles.map(\.id))
        whisperProgressivePlaceholderInstalledUptime = ProcessInfo.processInfo.systemUptime
        let latency = max(
            0,
            (whisperProgressivePlaceholderInstalledUptime ?? placeholderStarted)
                - (whisperProgressiveRecognitionStartUptime ?? placeholderStarted)
        )
        let fields: [String: AutomationLogValue] = [
            "reason": .string(reason),
            "duration_sec": .double(whisperProgressiveRecognitionDuration ?? duration),
            "placeholder_gap_count": .int(whisperProgressivePlaceholderSegmentIDs.count),
            "placeholder_gap_coverage_sec": .double(Self.coverageDuration(of: subtitles)),
            "subtitle_count": .int(subtitles.count),
            "placeholder_latency_sec": .double(latency),
            "status": .string("ok")
        ]
        logAutomation("whisper_progressive_placeholder_timeline_installed", fields: fields)
        return fields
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
            whisperProgressiveRecognizingSegmentIDs.removeAll()
            return
        }

        var beforeByID: [UUID: SubtitleSegment] = [:]
        beforeByID.reserveCapacity(before.count)
        for segment in before {
            beforeByID[segment.id] = segment
        }

        let currentIDs = Set(subtitles.map(\.id))
        whisperProgressiveProtectedRanges = whisperProgressiveProtectedRanges.filter { currentIDs.contains($0.key) }
        whisperProgressiveRecognizingSegmentIDs = whisperProgressiveRecognizingSegmentIDs.intersection(currentIDs)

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

    private static func whisperProgressivePlaceholderSegments(
        around recognizedSegments: [SubtitleSegment],
        duration: TimeInterval,
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let totalFrames = max(1, FrameClockSync.frameCount(duration: max(1, duration), fps: normalizedFPS))
        let sortedRecognized = recognizedSegments
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        var gaps: [SubtitleSegment] = []
        var cursorFrame = 0
        for segment in sortedRecognized {
            let startFrame = max(0, min(
                totalFrames,
                FrameClockSync.frame(for: segment.start, fps: normalizedFPS, mode: .nearest)
            ))
            let endFrame = max(startFrame, min(
                totalFrames,
                FrameClockSync.frame(for: segment.end, fps: normalizedFPS, mode: .nearest)
            ))
            if startFrame > cursorFrame {
                gaps.append(whisperProgressivePlaceholderSegment(
                    startFrame: cursorFrame,
                    endFrame: startFrame,
                    fps: normalizedFPS,
                    index: gaps.count + 1
                ))
            }
            cursorFrame = max(cursorFrame, endFrame)
        }
        if cursorFrame < totalFrames {
            gaps.append(whisperProgressivePlaceholderSegment(
                startFrame: cursorFrame,
                endFrame: totalFrames,
                fps: normalizedFPS,
                index: gaps.count + 1
            ))
        }
        return gaps
    }

    private static func whisperProgressivePlaceholderSegment(
        startFrame: Int,
        endFrame: Int,
        fps: Double,
        index: Int
    ) -> SubtitleSegment {
        let start = FrameClockSync.time(for: max(0, startFrame), fps: fps)
        let end = FrameClockSync.time(for: max(startFrame + 1, endFrame), fps: fps)
        return SubtitleSegment(
            index: index,
            start: start,
            end: end,
            text: "",
            isGap: true,
            source: whisperProgressivePlaceholderSourceLabel
        )
    }

    private static func coverageDuration(of segments: [SubtitleSegment]) -> TimeInterval {
        segments.reduce(0) { partial, segment in
            partial + max(0, segment.end - segment.start)
        }
    }

    func whisperProgressivePlaceholderLatency() -> TimeInterval? {
        guard let start = whisperProgressiveRecognitionStartUptime,
              let installed = whisperProgressivePlaceholderInstalledUptime
        else {
            return nil
        }
        return max(0, installed - start)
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

    private static func whisperProgressiveDragSessionName(_ session: TimelineDragSession) -> String {
        switch session {
        case .boundary:
            return "boundary"
        case .segmentMove:
            return "segment_move"
        case .selectionMove:
            return "selection_move"
        }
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

    static func whisperProgressiveRuntimeFields(
        _ metrics: WhisperRecognitionProgressiveRuntimeMetrics
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "runtime_audio_extraction_elapsed_sec": .double(metrics.audioExtractionElapsed),
            "runtime_transcription_elapsed_sec": .double(metrics.transcriptionElapsed),
            "runtime_packaging_elapsed_sec": .double(metrics.packagingElapsed),
            "runtime_window_elapsed_sec": .double(metrics.windowElapsed),
            "runtime_batch_window_count": .int(metrics.batchWindowCount)
        ]
        if let elapsed = metrics.whisperAudioLoadingElapsed {
            fields["whisper_audio_loading_elapsed_sec"] = .double(elapsed)
        }
        if let elapsed = metrics.whisperLogmelElapsed {
            fields["whisper_logmel_elapsed_sec"] = .double(elapsed)
        }
        if let elapsed = metrics.whisperEncodingElapsed {
            fields["whisper_encoding_elapsed_sec"] = .double(elapsed)
        }
        if let elapsed = metrics.whisperDecodingLoopElapsed {
            fields["whisper_decoding_loop_elapsed_sec"] = .double(elapsed)
        }
        if let elapsed = metrics.whisperDecodingWindowingElapsed {
            fields["whisper_decoding_windowing_elapsed_sec"] = .double(elapsed)
        }
        if let elapsed = metrics.whisperFullPipelineElapsed {
            fields["whisper_full_pipeline_elapsed_sec"] = .double(elapsed)
        }
        if let realTimeFactor = metrics.whisperRealTimeFactor,
           realTimeFactor.isFinite {
            fields["whisper_real_time_factor"] = .double(realTimeFactor)
        }
        return fields
    }

    private func protectWhisperProgressiveSegment(
        _ segment: SubtitleSegment,
        reason: String
    ) {
        whisperProgressiveRecognizingSegmentIDs.remove(segment.id)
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
        prewarmWhisperMenuModelIfAvailable(modelID, reason: "model_selected")
    }

    func prewarmSelectedWhisperRecognitionModelForMenu() {
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "popup_opened"
        )
    }

    func prewarmSelectedWhisperRecognitionModelForEditorReady(environment: [String: String]) {
        guard Self.whisperEditorReadyPrewarmIsEnabled(environment: environment) else { return }
        guard installedWhisperMenuModelURL(for: whisperRecognitionMenuState.selectedModelID) != nil else { return }
        prewarmWhisperMenuModelIfAvailable(
            whisperRecognitionMenuState.selectedModelID,
            reason: "editor_ready"
        )
    }

    func setWhisperRecognitionSTT2CandidateEnabled(_ enabled: Bool) {
        guard !whisperRecognitionMenuState.phase.isBusy else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(resourceProfile: DeviceResourceManager.currentProfile()),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("busy")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        let candidate = WhisperRecognitionSTT2Candidate.fixed
        updateWhisperRecognitionMenuState(
            usesSTT2Candidate: enabled,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: enabled ? "Use STT2 enabled" : "Use STT2 disabled",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: whisperMenuCurrentLaneStatus(.stt1, fallback: .off),
                stt2: enabled ? .on : .off,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        var fields = Self.whisperMenuSTT2CandidateFields(
            enabled: enabled,
            runtimeStatus: enabled ? "gated_not_run" : "off"
        )
        fields.merge(
            Self.whisperMenuRuntimeContextFields(resourceProfile: DeviceResourceManager.currentProfile()),
            uniquingKeysWith: { _, new in new }
        )
        fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
        fields["candidate_model_id"] = .string(candidate.runtimeModelID.rawValue)
        logAutomation("whisper_menu_stt2_candidate_toggled", fields: fields)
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
        if whisperModelDownloadTask != nil {
            cancelWhisperRecognitionModelDownload()
        }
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
        let basePerformanceProfile = WhisperRecognitionPerformanceProfile.firstProof(for: resourceProfile)
        let duration = Self.whisperMenuRecognitionDuration(
            videoDuration: videoState.duration,
            proofClipLimit: basePerformanceProfile.firstProofClipLimit
        )
        let performanceProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).liveDraftPublishing()
        let recognitionStartedUptime = ProcessInfo.processInfo.systemUptime
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .on : .off
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
        )
        statusMessage = "Auto Caption starting"
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "media_filename": .string(mediaURL.lastPathComponent),
            "duration_sec": .double(duration),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "duration_policy": .string("full_video"),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
            "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
            "progress_visible": .bool(true),
            "status": .string("started")
        ]
        fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .running), uniquingKeysWith: { _, new in new })
        fields.merge(
            Self.whisperMenuRecognitionRuntimeFields(
                stt2CandidateEnabled: stt2CandidateEnabled,
                resourceProfile: resourceProfile
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields.merge(
            Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_recognition_started", fields: fields)
        pendingWhisperProgressiveSnapshot = nil
        whisperProgressiveRecognizingSegmentIDs.removeAll()
        whisperProgressivePlaceholderSegmentIDs.removeAll()
        whisperProgressiveRecognitionDuration = duration
        whisperProgressiveRecognitionStartUptime = recognitionStartedUptime
        whisperProgressivePlaceholderInstalledUptime = nil
        pendingSpeechAutoCaptionReplacement = nil
        installWhisperProgressivePlaceholderTimeline(
            duration: duration,
            reason: "recognition_started",
            startedUptime: recognitionStartedUptime
        )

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
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = whisperRecognitionMenuState.usesSTT2Candidate ? .on : .off
        let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "stop")
        pendingSpeechAutoCaptionReplacement = nil
        guard let task = whisperUserRecognitionTask else {
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption is not running",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            logAutomation(
                "whisper_menu_recognition_stop_ignored",
                fields: [
                    "reason": .string("not_running"),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate)
                ]
            )
            return
        }
        task.cancel()
        whisperUserRecognitionTask = nil
        updateWhisperRecognitionMenuState(
            phase: .cancelled,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: "Auto Caption stopped",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
        )
        statusMessage = "Auto Caption stopped."
        logAutomation(
            "whisper_menu_recognition_stopped",
            fields: [
                "model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "stt2_candidate_enabled": .bool(whisperRecognitionMenuState.usesSTT2Candidate),
                "stt2_runtime_status": .string("not_run"),
                "vad_runtime_status": .string("not_run"),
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

    private func prewarmWhisperMenuModelIfAvailable(
        _ modelID: WhisperRecognitionModelID,
        reason: String
    ) {
        if let prewarmModelID = whisperModelPrewarmModelID,
           prewarmModelID != modelID {
            requestCancelWhisperMenuModelPrewarm(reason: "selected_model_changed")
        }
        guard whisperMenuModelCanDownload(modelID) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_gate", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(for: modelID) else {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }

        let modelPath = modelURL.standardizedFileURL.path
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           whisperModelPrewarmTask != nil {
            logWhisperMenuModelPrewarmSkipped(modelID: modelID, reason: "existing_task", trigger: reason)
            return
        }
        if whisperModelPrewarmTask != nil {
            requestCancelWhisperMenuModelPrewarm(reason: "model_path_changed")
        }

        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )

        logAutomation(
            "whisper_menu_model_prewarm_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "trigger": .string(reason),
                "status": .string("started")
            ]
        )

        let runtime = whisperRecognitionRuntime
        whisperModelPrewarmModelID = modelID
        whisperModelPrewarmModelPath = modelPath
        whisperModelPrewarmTask = Task { @MainActor [weak self] in
            do {
                let result = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                self?.logAutomation(
                    "whisper_menu_model_prewarm_completed",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "trigger": .string(reason),
                        "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
                        "whisperkit_cache_hit": .bool(result.cacheHit),
                        "status": .string("ok")
                    ]
                )
                return result
            } catch is CancellationError {
                self?.logAutomation(
                    "whisper_menu_model_prewarm_cancelled",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "trigger": .string(reason),
                        "status": .string("cancelled")
                    ]
                )
                return nil
            } catch {
                self?.logAutomation(
                    "whisper_menu_model_prewarm_failed",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "trigger": .string(reason),
                        "error": .string(String(describing: error)),
                        "status": .string("failed")
                    ]
                )
                return nil
            }
        }
    }

    private static func whisperEditorReadyPrewarmIsEnabled(environment: [String: String]) -> Bool {
        let disabledFlags = [
            "TAPTION_WHISPER_DEVICE_PROOF",
            "TAPTION_WHISPER_PROGRESSIVE_DEVICE_PROOF",
            "TAPTION_BETA_DEVICE_TEST"
        ]
        return !disabledFlags.contains { environment[$0] == "1" }
    }

    @discardableResult
    private func requestCancelWhisperMenuModelPrewarm(
        modelID: WhisperRecognitionModelID? = nil,
        reason: String
    ) -> Task<WhisperKitRecognitionPreparationResult?, Never>? {
        guard let task = whisperModelPrewarmTask else { return nil }
        if let modelID, whisperModelPrewarmModelID != modelID {
            return nil
        }
        let cancelledModelID = whisperModelPrewarmModelID
        let cancelledModelPath = whisperModelPrewarmModelPath
        task.cancel()
        whisperModelPrewarmTask = nil
        whisperModelPrewarmModelID = nil
        whisperModelPrewarmModelPath = nil
        logAutomation(
            "whisper_menu_model_prewarm_cancel_requested",
            fields: [
                "model_id": .string(cancelledModelID?.rawValue ?? ""),
                "model_path_tail": .string(URL(fileURLWithPath: cancelledModelPath ?? "").lastPathComponent),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        return task
    }

    private func cancelWhisperMenuModelPrewarmAndWait(
        modelID: WhisperRecognitionModelID,
        reason: String
    ) async {
        guard let task = requestCancelWhisperMenuModelPrewarm(modelID: modelID, reason: reason) else {
            return
        }
        _ = await task.value
    }

    private func prepareWhisperMenuModelForRecognition(
        modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) async throws -> WhisperKitRecognitionPreparationResult {
        let modelPath = modelURL.standardizedFileURL.path
        if whisperModelPrewarmModelID == modelID,
           whisperModelPrewarmModelPath == modelPath,
           let prewarmTask = whisperModelPrewarmTask {
           logAutomation(
                "whisper_menu_model_prewarm_await_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "status": .string("started")
                ]
            )
            let recognitionPrepareAwaitStarted = ProcessInfo.processInfo.systemUptime
            let prewarmResult = await prewarmTask.value
            let recognitionPrepareWaitElapsed = max(
                0,
                ProcessInfo.processInfo.systemUptime - recognitionPrepareAwaitStarted
            )
            if whisperModelPrewarmModelID == modelID,
               whisperModelPrewarmModelPath == modelPath {
                whisperModelPrewarmTask = nil
                whisperModelPrewarmModelID = nil
                whisperModelPrewarmModelPath = nil
            }
            if let prewarmResult {
                let prepareFields: [String: AutomationLogValue] = [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "recognition_prepare_source": .string("prewarm_task"),
                    "recognition_prepare_cache_hit": .bool(true),
                    "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
                    "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                    "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                    "status": .string("ok")
                ]
                whisperMenuLastRecognitionPrepareProofFields = prepareFields
                logAutomation(
                    "whisper_menu_model_prewarm_await_completed",
                    fields: [
                        "model_id": .string(modelID.rawValue),
                        "model_folder": .string(modelURL.lastPathComponent),
                        "whisperkit_prepare_elapsed_sec": .double(prewarmResult.elapsed),
                        "whisperkit_cache_hit": .bool(prewarmResult.cacheHit),
                        "status": .string("ok")
                    ]
                )
                logAutomation(
                    "whisper_menu_model_recognition_prepare_completed",
                    fields: prepareFields
                )
                return prewarmResult
            }
            logAutomation(
                "whisper_menu_model_prewarm_await_fallback",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "status": .string("fallback")
                ]
            )
        }

        let recognitionPrepareStarted = ProcessInfo.processInfo.systemUptime
        let result = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL)
        let recognitionPrepareWaitElapsed = max(
            0,
            ProcessInfo.processInfo.systemUptime - recognitionPrepareStarted
        )
        let prepareFields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "model_folder": .string(modelURL.lastPathComponent),
            "recognition_prepare_source": .string("direct_prepare"),
            "recognition_prepare_cache_hit": .bool(result.cacheHit),
            "recognition_prepare_wait_elapsed_sec": .double(recognitionPrepareWaitElapsed),
            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
            "whisperkit_cache_hit": .bool(result.cacheHit),
            "status": .string("ok")
        ]
        whisperMenuLastRecognitionPrepareProofFields = prepareFields
        logAutomation(
            "whisper_menu_model_recognition_prepare_completed",
            fields: prepareFields
        )
        return result
    }

    private func installedWhisperMenuModelURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager = .default
    ) -> URL? {
        let candidates = [
            whisperMenuModelURLsByID[modelID],
            Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if Self.isCompleteWhisperMenuModelDirectory(candidate, fileManager: fileManager) {
                return candidate
            }
        }
        return nil
    }

    private func logWhisperMenuModelPrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_model_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "status": .string("skipped")
            ]
        )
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
            updateWhisperRecognitionMenuState(
                phase: .downloading,
                progressFraction: max(whisperRecognitionMenuState.progressFraction, 0.985),
                detailText: "Preparing \(whisperMenuModelDisplayName(modelID))"
            )
            logAutomation(
                "whisper_menu_model_prepare_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "reason": .string("after_download"),
                    "status": .string("started")
                ]
            )
            let whisperKitPrepare = try await whisperRecognitionRuntime.prepareSmallModel(from: modelURL)
            try Task.checkCancellation()
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready"
            )
            logAutomation(
                "whisper_menu_model_download_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(record.checksum ?? ""),
                    "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                    "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                    "model_prepare_reason": .string("after_download"),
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
                Task { await whisperRecognitionRuntime.clearCachedModel(at: directoryURL) }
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
            await cancelWhisperMenuModelPrewarmAndWait(modelID: modelID, reason: "delete_model")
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
                await whisperRecognitionRuntime.clearCachedModel(at: deleteURL)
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
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .on : .off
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
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
            )

            let whisperKitPrepare = try await prepareWhisperMenuModelForRecognition(
                modelID: modelID,
                modelURL: modelURL
            )
            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("WhisperMenuRecognition", isDirectory: true)
            let stream = await whisperRecognitionRuntime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: scratchURL,
                duration: duration,
                windowDuration: performanceProfile.firstStableWindowDuration,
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
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .complete, stt2: stt2Status, vad: .complete)
            )
            statusMessage = "Auto Caption complete · \(subtitles.count) draft rows"
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "snapshot_count": .int(snapshotCount),
                "subtitle_count": .int(subtitles.count),
                "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
                "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
                "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                "model_prepare_includes_whisperkit_load": .bool(true),
                "status": .string("ok")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .complete, stt2: stt2Status, vad: .complete), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile()
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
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
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "cancelled")
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("cancelled")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .off, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile()
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_recognition_cancelled",
                fields: fields
            )
        } catch {
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "failed")
            updateWhisperRecognitionMenuState(
                phase: .failed,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption failed",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .failed, stt2: stt2Status, vad: .on)
            )
            statusMessage = "Auto Caption failed."
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "error": .string(String(describing: error)),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("failed")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .failed, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile()
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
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
        if let modelURL = installedWhisperMenuModelURL(for: modelID) {
            whisperMenuModelURLsByID[modelID] = modelURL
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
        let record = try await whisperRecognitionRuntime.downloadModel(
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

    private func whisperMenuCurrentLaneStatus(
        _ lane: WhisperRecognitionEnsembleLane,
        fallback: WhisperRecognitionEnsembleLaneStatus
    ) -> WhisperRecognitionEnsembleLaneStatus {
        whisperRecognitionMenuState.ensembleIndicators.first { $0.lane == lane }?.status ?? fallback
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
        usesSTT2Candidate: Bool? = nil,
        phase: WhisperRecognitionMenuPhase,
        progressFraction: Double,
        detailText: String,
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator]? = nil
    ) {
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: selectedModelID ?? whisperRecognitionMenuState.selectedModelID,
            installedModelIDs: installedModelIDs ?? whisperRecognitionMenuState.installedModelIDs,
            usesSTT2Candidate: usesSTT2Candidate ?? whisperRecognitionMenuState.usesSTT2Candidate,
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

    private static func whisperMenuRecognitionRuntimeFields(
        stt2CandidateEnabled: Bool,
        resourceProfile: DeviceResourceProfile
    ) -> [String: AutomationLogValue] {
        var fields = whisperMenuSTT2CandidateFields(
            enabled: stt2CandidateEnabled,
            runtimeStatus: "not_run"
        )
        fields.merge(whisperMenuRuntimeContextFields(resourceProfile: resourceProfile), uniquingKeysWith: { _, new in new })
        return fields
    }

    nonisolated static func whisperMenuRecognitionComputeFields(
        workerCount: Int
    ) -> [String: AutomationLogValue] {
        let policy = WhisperKitRecognitionRuntime.acceleratedComputePolicy
        return [
            "whisper_compute_mel": .string(policy.melCompute),
            "whisper_compute_audio_encoder": .string(policy.audioEncoderCompute),
            "whisper_compute_text_decoder": .string(policy.textDecoderCompute),
            "whisper_parallel_worker_count": .int(workerCount),
            "whisper_compute_policy_status": .string("coreml_accelerated_requested")
        ]
    }

    private static func whisperMenuRuntimeContextFields(
        resourceProfile: DeviceResourceProfile
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [:]
        fields["recognition_runtime_mode"] = .string("single_whisperkit_progressive")
        fields["vad_candidate_enabled"] = .bool(true)
        fields["vad_runtime_status"] = .string("not_run")
        fields["device_performance_tier"] = .string(resourceProfile.performanceTier.rawValue)
        fields["physical_memory_bytes"] = .int(Int(min(resourceProfile.physicalMemoryBytes, UInt64(Int.max))))
        fields["active_processor_count"] = .int(resourceProfile.activeProcessorCount)
        fields["low_power_mode_enabled"] = .bool(resourceProfile.lowPowerModeEnabled)
        fields["thermal_state"] = .string(thermalStateName(resourceProfile.thermalState))
        fields.merge(whisperMenuBatteryFields(), uniquingKeysWith: { _, new in new })
        return fields
    }

    private static func whisperMenuSTT2CandidateFields(
        enabled: Bool,
        runtimeStatus: String
    ) -> [String: AutomationLogValue] {
        let candidate = WhisperRecognitionSTT2Candidate.fixed
        return [
            "stt2_candidate_enabled": .bool(enabled),
            "stt2_candidate_source_model_id": .string(candidate.sourceModelID),
            "stt2_candidate_source_model_card_url": .string(candidate.sourceModelCardURL),
            "stt2_candidate_source_license": .string(candidate.sourceLicense),
            "stt2_candidate_model_id": .string(candidate.runtimeModelID.rawValue),
            "stt2_candidate_runtime_variant": .string(candidate.runtimeVariant),
            "stt2_candidate_model_repository": .string(candidate.modelRepository),
            "stt2_license_metadata_status": .string(candidate.licenseMetadataStatus),
            "stt2_release_gate": .string(candidate.releaseGate),
            "stt2_runtime_status": .string(runtimeStatus),
            "stt2_candidate_count": .int(enabled ? 1 : 0),
            "stt2_coverage_ratio": .double(0),
            "stt2_selected_source_ratio": .double(0),
            "stt2_latency_sec": .double(0),
            "stt2_memory_bytes_peak": .int(0),
            "stt2_cancellation_status": .string("not_started")
        ]
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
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

    private static func whisperMenuBatteryFields() -> [String: AutomationLogValue] {
        let device = UIDevice.current
        let wasBatteryMonitoringEnabled = device.isBatteryMonitoringEnabled
        device.isBatteryMonitoringEnabled = true
        let batteryLevel = Double(device.batteryLevel)
        let batteryLevelIsAvailable = batteryLevel >= 0
        let batteryState = whisperMenuBatteryStateName(device.batteryState)
        if !wasBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = false
        }
        return [
            "battery_level": .double(batteryLevelIsAvailable ? batteryLevel : -1),
            "battery_level_status": .string(batteryLevelIsAvailable ? "sampled" : "unavailable"),
            "battery_state": .string(batteryState)
        ]
    }

    private static func whisperMenuBatteryStateName(_ state: UIDevice.BatteryState) -> String {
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

    private static func isCompleteWhisperMenuModelDirectory(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        let requiredArtifactURL = modelURL.appendingPathComponent("MelSpectrogram.mlmodelc", isDirectory: true)
        return fileManager.fileExists(atPath: requiredArtifactURL.path)
    }

    private static func whisperMenuModelDeleteCandidateURLs(
        for modelID: WhisperRecognitionModelID,
        recordedURL: URL?,
        fileManager: FileManager
    ) -> [URL] {
        let baseURL = whisperMenuModelBaseURL(fileManager: fileManager).standardizedFileURL
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        var candidates = [
            recordedURL,
            whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager),
            baseURL.appendingPathComponent(modelID.rawValue, isDirectory: true)
        ].compactMap { $0?.standardizedFileURL }
        if let descriptor {
            candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant, isDirectory: true))
            candidates.append(baseURL.appendingPathComponent(descriptor.displayName, isDirectory: true))
            candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "_", with: "-"), isDirectory: true))
            candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "-", with: "_"), isDirectory: true))
        }

        let deletionTokens = whisperMenuModelDeletionTokens(for: modelID)
        if let children = try? fileManager.contentsOfDirectory(
            at: baseURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for child in children where whisperMenuModelDeleteCandidateMatches(child, tokens: deletionTokens) {
                candidates.append(child.standardizedFileURL)
            }
        }
        candidates.append(contentsOf: whisperMenuRecursiveDeleteCandidateURLs(
            under: baseURL,
            tokens: deletionTokens,
            fileManager: fileManager
        ))

        var seen: Set<String> = []
        return candidates.filter { candidate in
            guard candidate.path != baseURL.path, !seen.contains(candidate.path) else {
                return false
            }
            seen.insert(candidate.path)
            return true
        }
    }

    private static func whisperMenuRecursiveDeleteCandidateURLs(
        under baseURL: URL,
        tokens: Set<String>,
        fileManager: FileManager,
        maxDepth: Int = 5
    ) -> [URL] {
        guard maxDepth > 0,
              fileManager.fileExists(atPath: baseURL.path),
              let enumerator = fileManager.enumerator(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
              ) else {
            return []
        }
        var matches: [URL] = []
        for case let url as URL in enumerator {
            let relativePath = url.standardizedFileURL.path.replacingOccurrences(
                of: baseURL.standardizedFileURL.path + "/",
                with: ""
            )
            let depth = relativePath.split(separator: "/").count
            if depth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            if whisperMenuModelDeleteCandidateMatches(url, tokens: tokens)
                || whisperMenuModelDeleteCandidateMatchesPath(url, tokens: tokens) {
                matches.append(url.standardizedFileURL)
            }
        }
        return matches
    }

    private static func whisperMenuModelDeletionTokens(for modelID: WhisperRecognitionModelID) -> Set<String> {
        var rawTokens = [modelID.rawValue]
        if let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID) {
            rawTokens.append(descriptor.runtimeVariant)
            rawTokens.append(descriptor.displayName)
        }
        switch modelID {
        case .smallMultilingual:
            rawTokens.append("small")
        case .mediumMultilingual:
            rawTokens.append("medium")
        case .largeMultilingual:
            rawTokens.append("large")
        }
        return Set(rawTokens.map(whisperMenuModelDeletionToken).filter { $0.count >= 5 })
    }

    private static func whisperMenuModelDeleteCandidateMatches(_ url: URL, tokens: Set<String>) -> Bool {
        let candidate = whisperMenuModelDeletionToken(url.lastPathComponent)
        guard !candidate.isEmpty else { return false }
        return tokens.contains { token in
            candidate.contains(token) || token.contains(candidate)
        }
    }

    private static func whisperMenuModelDeleteCandidateMatchesPath(_ url: URL, tokens: Set<String>) -> Bool {
        let candidate = whisperMenuModelDeletionToken(url.path)
        guard !candidate.isEmpty else { return false }
        return tokens.contains { token in
            candidate.contains(token)
        }
    }

    private static func whisperMenuModelDeletionToken(_ value: String) -> String {
        value
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }
}
