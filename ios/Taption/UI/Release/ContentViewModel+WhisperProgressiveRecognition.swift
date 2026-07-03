import Foundation
import UIKit

nonisolated private struct WhisperProgressiveSnapshotApplyPlan: Sendable {
    let merged: [SubtitleSegment]
    let placeholderSegmentIDs: Set<UUID>
    let recognizingSegmentIDs: Set<UUID>
    let generatedSegmentCount: Int
    let recognizedSubtitleCount: Int
    let protectedSegmentCount: Int
    let stableDraftRowCount: Int
    let recognizingDraftRowCount: Int
    let placeholderGapCoverage: TimeInterval
    let oneLineViolationCount: Int
    let shortDurationRowCount: Int
    let longDurationRowCount: Int
}

nonisolated private struct WhisperProgressiveSubtitlePublishPatch: Sendable {
    let subtitles: [SubtitleSegment]
    let reusedCount: Int
    let changedCount: Int
    let insertedCount: Int
    let removedCount: Int

    var isNoop: Bool {
        changedCount == 0 && insertedCount == 0 && removedCount == 0
    }
}

nonisolated struct WhisperRecognitionVADWindowPlan: Sendable {
    let runtimeStatus: String
    let source: String
    let speechRanges: [RecognitionTimeRange]
    let rawRangeCount: Int
    let rangeCount: Int
    let coverage: TimeInterval
    let duration: TimeInterval
    let elapsed: TimeInterval
    let detectorLabel: String
    let detectorSource: String
    let usesSharedClipAudioCache: Bool
    let sharedClipAudioCacheElapsed: TimeInterval

    var coverageRatio: Double {
        guard duration > 0 else { return 0 }
        return max(0, min(1, coverage / duration))
    }
}

nonisolated private struct WhisperRecognitionSharedClipAudioCache: Sendable {
    let audioResult: WhisperRecognitionAudioExtractionResult
    let elapsed: TimeInterval
}

extension ContentViewModel {
    nonisolated static let whisperProgressiveRecognitionSourceLabel = "WhisperKit Progressive Draft"
    nonisolated static let whisperProgressivePlaceholderSourceLabel = "WhisperKit Progressive Silence"
    nonisolated private static let whisperMenuInitialDownloadProgress = 0.02
    nonisolated private static let whisperMenuInitialRecognitionProgress = 0.12
    nonisolated private static let whisperProgressivePlaybackCoalesceInterval: TimeInterval = 0.35
    nonisolated private static let whisperProgressiveInteractiveEditActiveWindow: TimeInterval = 1.5

    nonisolated static func whisperRecognitionBackgroundTaskPriority(
        modelID: WhisperRecognitionModelID,
        playbackActive: Bool,
        editActive: Bool
    ) -> TaskPriority {
        let interactive = playbackActive || editActive
        if interactive || modelID == .mediumMultilingual || modelID == .largeMultilingual {
            return .utility
        }
        return .userInitiated
    }

    nonisolated static func whisperRecognitionBackgroundTaskPriorityLabel(
        modelID: WhisperRecognitionModelID,
        playbackActive: Bool,
        editActive: Bool
    ) -> String {
        let interactive = playbackActive || editActive
        if interactive {
            return "utility_interactive"
        }
        if modelID == .mediumMultilingual || modelID == .largeMultilingual {
            return "utility_heavy_model"
        }
        return "user_initiated_waiting"
    }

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
        let now = ProcessInfo.processInfo.systemUptime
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
        if shouldCoalesceWhisperProgressiveSnapshotDuringPlayback(packet: packet, now: now) {
            let replacedPending = pendingWhisperProgressiveSnapshot != nil
            pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
            logAutomation(
                "whisper_progressive_snapshot_coalesced_for_playback",
                fields: [
                    "window_sequence": .int(packet.sequence),
                    "window_start": .double(packet.windowRange.start),
                    "window_end": .double(packet.windowRange.end),
                    "is_final": .bool(packet.isFinal),
                    "progress_fraction": .double(packet.progress.fraction),
                    "playback_active": .bool(isPlaying || playbackController.isPlaying),
                    "replaced_pending_snapshot": .bool(replacedPending),
                    "coalesce_interval_sec": .double(whisperProgressivePlaybackCoalesceInterval(for: packet)),
                    "status": .string("coalesced")
                ]
            )
            return
        }

        let selectedBefore = selectedSubtitleID
        let playheadFrameBefore = videoState.currentFrame
        let plan = Self.makeWhisperProgressiveSnapshotApplyPlan(
            packet: packet,
            sourceLabel: sourceLabel,
            currentSubtitles: subtitles,
            protectedRangesByID: whisperProgressiveProtectedRanges,
            maintainsPlaceholderTimeline: whisperProgressiveRecognitionDuration != nil
                || !whisperProgressivePlaceholderSegmentIDs.isEmpty,
            recognitionDuration: whisperProgressiveRecognitionDuration,
            fallbackDuration: videoState.duration,
            fps: videoState.normalizedFPS
        )
        applyWhisperProgressiveSnapshotPlan(
            plan,
            packet: packet,
            selectedBefore: selectedBefore,
            playheadFrameBefore: playheadFrameBefore,
            now: now,
            preparationElapsed: 0,
            applyMode: "inline_main_actor"
        )
    }

    func applyWhisperProgressiveSnapshotPreparingOffMain(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel
    ) async {
        let now = ProcessInfo.processInfo.systemUptime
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
        if shouldCoalesceWhisperProgressiveSnapshotDuringPlayback(packet: packet, now: now) {
            let replacedPending = pendingWhisperProgressiveSnapshot != nil
            pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
            logAutomation(
                "whisper_progressive_snapshot_coalesced_for_playback",
                fields: [
                    "window_sequence": .int(packet.sequence),
                    "window_start": .double(packet.windowRange.start),
                    "window_end": .double(packet.windowRange.end),
                    "is_final": .bool(packet.isFinal),
                    "progress_fraction": .double(packet.progress.fraction),
                    "playback_active": .bool(isPlaying || playbackController.isPlaying),
                    "replaced_pending_snapshot": .bool(replacedPending),
                    "coalesce_interval_sec": .double(whisperProgressivePlaybackCoalesceInterval(for: packet)),
                    "status": .string("coalesced")
                ]
            )
            return
        }

        let selectedBefore = selectedSubtitleID
        let playheadFrameBefore = videoState.currentFrame
        let currentSubtitles = subtitles
        let protectedRangesByID = whisperProgressiveProtectedRanges
        let maintainsPlaceholderTimeline = whisperProgressiveRecognitionDuration != nil
            || !whisperProgressivePlaceholderSegmentIDs.isEmpty
        let recognitionDuration = whisperProgressiveRecognitionDuration
        let fallbackDuration = videoState.duration
        let fps = videoState.normalizedFPS
        let preparationStarted = ProcessInfo.processInfo.systemUptime
        let plan = await Task.detached(priority: .utility) {
            Self.makeWhisperProgressiveSnapshotApplyPlan(
                packet: packet,
                sourceLabel: sourceLabel,
                currentSubtitles: currentSubtitles,
                protectedRangesByID: protectedRangesByID,
                maintainsPlaceholderTimeline: maintainsPlaceholderTimeline,
                recognitionDuration: recognitionDuration,
                fallbackDuration: fallbackDuration,
                fps: fps
            )
        }.value
        let preparationElapsed = max(0, ProcessInfo.processInfo.systemUptime - preparationStarted)

        guard timelineDragSession == nil else {
            let replacedPending = pendingWhisperProgressiveSnapshot != nil
            pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
            statusMessage = "Auto Caption waiting for edit to finish"
            logAutomation(
                "whisper_progressive_snapshot_deferred_after_background_prepare",
                fields: [
                    "window_sequence": .int(packet.sequence),
                    "is_final": .bool(packet.isFinal),
                    "replaced_pending_snapshot": .bool(replacedPending),
                    "snapshot_prepare_elapsed_ms": .double(preparationElapsed * 1_000),
                    "status": .string("deferred")
                ]
            )
            return
        }

        applyWhisperProgressiveSnapshotPlan(
            plan,
            packet: packet,
            selectedBefore: selectedBefore,
            playheadFrameBefore: playheadFrameBefore,
            now: now,
            preparationElapsed: preparationElapsed,
            applyMode: "detached_worker"
        )
    }

    private func applyWhisperProgressiveSnapshotPlan(
        _ plan: WhisperProgressiveSnapshotApplyPlan,
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        selectedBefore: UUID?,
        playheadFrameBefore: Int,
        now: TimeInterval,
        preparationElapsed: TimeInterval,
        applyMode: String
    ) {
        let publishStarted = ProcessInfo.processInfo.systemUptime
        let publishPatch = Self.makeWhisperProgressiveSubtitlePublishPatch(
            current: subtitles,
            planned: plan.merged
        )
        if !publishPatch.isNoop {
            subtitles = publishPatch.subtitles
        }
        whisperProgressivePlaceholderSegmentIDs = plan.placeholderSegmentIDs
        whisperProgressiveRecognizingSegmentIDs = plan.recognizingSegmentIDs
        if let selectedBefore,
           plan.merged.contains(where: { $0.id == selectedBefore }) {
            selectedSubtitleID = selectedBefore
        } else {
            selectedSubtitleID = nil
        }
        statusMessage = Self.whisperProgressiveStatusMessage(
            progress: packet.progress,
            subtitleCount: plan.merged.count
        )
        let publishElapsed = max(0, ProcessInfo.processInfo.systemUptime - publishStarted)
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
            "stable_row_count": .int(plan.stableDraftRowCount),
            "recognizing_row_count": .int(plan.recognizingDraftRowCount),
            "recognizing_rows_hidden_for_accuracy": .int(plan.recognizingDraftRowCount),
            "published_recognizing_row_count": .int(0),
            "live_accuracy_policy": .string("stable_rows_only"),
            "visible_generated_row_count": .int(plan.generatedSegmentCount),
            "recognized_subtitle_count": .int(plan.recognizedSubtitleCount),
            "placeholder_gap_count": .int(whisperProgressivePlaceholderSegmentIDs.count),
            "placeholder_gap_coverage_sec": .double(plan.placeholderGapCoverage),
            "one_line_violation_count": .int(plan.oneLineViolationCount),
            "short_duration_row_count": .int(plan.shortDurationRowCount),
            "long_duration_row_count": .int(plan.longDurationRowCount),
            "protected_row_count": .int(plan.protectedSegmentCount),
            "subtitle_count": .int(plan.merged.count),
            "selected_before": .string(selectedBefore?.uuidString ?? ""),
            "selected_after": .string(selectedSubtitleID?.uuidString ?? ""),
            "playhead_frame_before": .int(playheadFrameBefore),
            "playhead_frame_after": .int(videoState.currentFrame),
            "snapshot_apply_mode": .string(applyMode),
            "snapshot_prepare_elapsed_ms": .double(preparationElapsed * 1_000),
            "snapshot_main_actor_publish_elapsed_ms": .double(publishElapsed * 1_000),
            "subtitle_patch_publish_mode": .string("id_diff_reuse_skip_noop"),
            "subtitle_patch_reused_count": .int(publishPatch.reusedCount),
            "subtitle_patch_changed_count": .int(publishPatch.changedCount),
            "subtitle_patch_inserted_count": .int(publishPatch.insertedCount),
            "subtitle_patch_removed_count": .int(publishPatch.removedCount),
            "subtitle_patch_noop": .bool(publishPatch.isNoop),
            "subtitle_patch_applied": .bool(!publishPatch.isNoop),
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
            let runtimeFields = Self.whisperProgressiveRuntimeFields(metrics)
            whisperProgressiveLatestRuntimeMetricFields = Self.mergedWhisperProgressiveRuntimeMetricFields(
                previous: whisperProgressiveLatestRuntimeMetricFields,
                current: runtimeFields
            )
            fields.merge(runtimeFields, uniquingKeysWith: { _, new in new })
        }
        logAutomation("whisper_progressive_review_snapshot", fields: fields)
        whisperProgressiveLastAppliedSnapshotUptime = now
    }

    nonisolated private static func makeWhisperProgressiveSubtitlePublishPatch(
        current: [SubtitleSegment],
        planned: [SubtitleSegment]
    ) -> WhisperProgressiveSubtitlePublishPatch {
        var currentByID: [UUID: SubtitleSegment] = [:]
        currentByID.reserveCapacity(current.count)
        for segment in current {
            currentByID[segment.id] = segment
        }

        var plannedIDs = Set<UUID>()
        plannedIDs.reserveCapacity(planned.count)
        var published: [SubtitleSegment] = []
        published.reserveCapacity(planned.count)
        var reusedCount = 0
        var changedCount = 0
        var insertedCount = 0

        for segment in planned {
            plannedIDs.insert(segment.id)
            guard let existing = currentByID[segment.id] else {
                insertedCount += 1
                published.append(segment)
                continue
            }
            if existing == segment {
                reusedCount += 1
                published.append(existing)
            } else {
                changedCount += 1
                published.append(segment)
            }
        }

        let removedCount = current.reduce(into: 0) { count, segment in
            if !plannedIDs.contains(segment.id) {
                count += 1
            }
        }

        return WhisperProgressiveSubtitlePublishPatch(
            subtitles: published,
            reusedCount: reusedCount,
            changedCount: changedCount,
            insertedCount: insertedCount,
            removedCount: removedCount
        )
    }

    @discardableResult
    private func prewarmWhisperPostRecognitionPlaybackTimelineCache(
        modelID: WhisperRecognitionModelID,
        snapshotCount: Int
    ) -> [String: AutomationLogValue] {
        let started = ProcessInfo.processInfo.systemUptime
        let cache = timelineDerivedState()
        playbackTimelineCacheSnapshot = cache
        let finished = ProcessInfo.processInfo.systemUptime
        postSTTPlaybackPublishThrottleUntilUptime = finished + Self.postSTTPlaybackPublishThrottleWindow
        TimelineRenderPerformanceTuning.suppressSubtitleStaticRenderDiagnostics(
            until: postSTTPlaybackPublishThrottleUntilUptime ?? finished
        )
        TimelineRenderPerformanceTuning.throttlePlaybackRenderClock(
            until: postSTTPlaybackPublishThrottleUntilUptime ?? finished
        )
        TimelineRenderPerformanceTuning.deferPlaybackRenderClockStart(
            until: finished + TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockStartDelay
        )
        TimelineRenderPerformanceTuning.deferPlaybackTimeUpdates(
            until: finished + TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay
        )
        postSTTPlaybackTimeUpdateDeferredUntilUptime =
            finished + TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay
        let prerollRequested = playbackController.prerollForImmediatePlayback()
        let elapsed = max(0, finished - started)
        let fields: [String: AutomationLogValue] = [
            "post_stt_timeline_cache_prewarm_elapsed_ms": .double(elapsed * 1_000),
            "post_stt_timeline_cache_prewarmed": .bool(true),
            "post_stt_playback_snapshot_installed": .bool(true),
            "post_stt_static_render_diagnostics_suppressed": .bool(true),
            "post_stt_playback_render_clock_throttled": .bool(true),
            "post_stt_playback_render_clock_display_fps": .int(
                TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockDisplayFPS
            ),
            "post_stt_playback_render_clock_start_delay_ms": .double(
                TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockStartDelay * 1_000
            ),
            "post_stt_playback_time_updates_deferred_ms": .double(
                TimelineRenderPerformanceTuning.postSTTPlaybackVisualActivationDelay * 1_000
            ),
            "post_stt_playback_preroll_requested": .bool(prerollRequested),
            "post_stt_playback_publish_throttle_window_sec": .double(Self.postSTTPlaybackPublishThrottleWindow),
            "post_stt_playback_publish_throttle_interval_ms": .double(
                Self.postSTTPlaybackPositionPublishMinimumInterval * 1_000
            ),
            "post_stt_snapshot_count": .int(snapshotCount),
            "post_stt_displayed_subtitle_count": .int(cache.displayedSubtitles.count),
            "post_stt_timeline_subtitle_count": .int(cache.timelineSubtitles.count),
            "post_stt_editor_subtitle_count": .int(cache.editorSubtitles.count)
        ]
        var logFields = fields
        logFields["model_id"] = .string(modelID.rawValue)
        logFields["status"] = .string("ok")
        logAutomation("whisper_post_stt_playback_timeline_cache_prewarmed", fields: logFields)
        return fields
    }

    private func shouldCoalesceWhisperProgressiveSnapshotDuringPlayback(
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        now: TimeInterval
    ) -> Bool {
        guard !packet.isFinal,
              isPlaying || playbackController.isPlaying,
              whisperProgressiveLastAppliedSnapshotUptime != nil else {
            return false
        }
        return now - (whisperProgressiveLastAppliedSnapshotUptime ?? 0)
            < whisperProgressivePlaybackCoalesceInterval(for: packet)
    }

    private func whisperProgressivePlaybackCoalesceInterval(
        for packet: WhisperRecognitionProgressiveSnapshotPacket
    ) -> TimeInterval {
        max(
            Self.whisperProgressivePlaybackCoalesceInterval,
            packet.runtimeMetrics?.resourceGovernorPublishMinimumInterval ?? 0
        )
    }

    func markWhisperProgressiveInteractiveEditActive(
        duration: TimeInterval = ContentViewModel.whisperProgressiveInteractiveEditActiveWindow
    ) {
        guard whisperUserRecognitionTask != nil || whisperProgressiveProofTask != nil else { return }
        whisperProgressiveInteractiveEditActiveUntilUptime =
            ProcessInfo.processInfo.systemUptime + max(0, duration)
    }

    private func whisperProgressiveInteractiveEditIsActive() -> Bool {
        guard let until = whisperProgressiveInteractiveEditActiveUntilUptime else { return false }
        return until > ProcessInfo.processInfo.systemUptime
    }

    private func whisperRecognitionResourceGovernorState() -> WhisperRecognitionResourceGovernorState {
        let editActive = timelineDragSession != nil || whisperProgressiveInteractiveEditIsActive()
        return WhisperRecognitionResourceGovernorState(
            playbackActive: isPlaying || playbackController.isPlaying,
            editActive: editActive
        )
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

    func flushPendingWhisperProgressiveSnapshotAfterPlayback(reason: String) {
        guard timelineDragSession == nil,
              let pending = pendingWhisperProgressiveSnapshot
        else {
            return
        }
        pendingWhisperProgressiveSnapshot = nil
        logAutomation(
            "whisper_progressive_snapshot_coalesced_applied",
            fields: [
                "window_sequence": .int(pending.packet.sequence),
                "window_start": .double(pending.packet.windowRange.start),
                "window_end": .double(pending.packet.windowRange.end),
                "is_final": .bool(pending.packet.isFinal),
                "reason": .string(reason),
                "subtitle_count_before_apply": .int(subtitles.count),
                "status": .string("applied")
            ]
        )
        applyWhisperProgressiveSnapshot(pending.packet, sourceLabel: pending.sourceLabel)
    }

    @discardableResult
    func cleanupWhisperProgressiveTemporaryRows(reason: String) -> Int {
        pendingWhisperProgressiveSnapshot = nil
        whisperProgressiveLastAppliedSnapshotUptime = nil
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

    nonisolated private static func makeWhisperProgressiveSnapshotApplyPlan(
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String,
        currentSubtitles: [SubtitleSegment],
        protectedRangesByID: [UUID: RecognitionTimeRange],
        maintainsPlaceholderTimeline: Bool,
        recognitionDuration: TimeInterval?,
        fallbackDuration: TimeInterval,
        fps: Double
    ) -> WhisperProgressiveSnapshotApplyPlan {
        let protectedSegments = currentSubtitles.filter { segment in
            protectedRangesByID[segment.id] != nil
        }
        let protectedRanges = Array(protectedRangesByID.values)
        let generatedSegments = subtitleSegments(
            from: packet.snapshot,
            sourceLabel: sourceLabel
        )
        .filter { segment in
            guard protectedRangesByID[segment.id] == nil else { return false }
            return !protectedRanges.contains { rangesOverlap(segment, $0) }
        }
        let recognizingRowIDs = Set(packet.snapshot.rows.compactMap { row -> UUID? in
            guard row.state == .recognizing,
                  !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                return nil
            }
            return row.id
        })
        let stableDraftRowCount = visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.stableDraft, .userEdited, .finalized]
        )
        let recognizingDraftRowCount = visibleWhisperDraftRowCount(
            in: packet.snapshot,
            matching: [.recognizing]
        )
        let recognizedSegments = (generatedSegments + protectedSegments).sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let placeholderSegments = maintainsPlaceholderTimeline
            ? whisperProgressivePlaceholderSegments(
                around: recognizedSegments,
                duration: recognitionDuration ?? max(fallbackDuration, packet.windowRange.end),
                fps: fps
            )
            : []
        let merged = SubtitleTimelineRows.renumber(
            (recognizedSegments + placeholderSegments).sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        )
        let currentIDs = Set(merged.map(\.id))
        let placeholderSegmentIDs = Set(
            merged
                .filter { $0.isGap && $0.source == whisperProgressivePlaceholderSourceLabel }
                .map(\.id)
        )
        let recognizingSegmentIDs = recognizingRowIDs
            .intersection(currentIDs)
            .subtracting(Set(protectedRangesByID.keys))

        return WhisperProgressiveSnapshotApplyPlan(
            merged: merged,
            placeholderSegmentIDs: placeholderSegmentIDs,
            recognizingSegmentIDs: recognizingSegmentIDs,
            generatedSegmentCount: generatedSegments.count,
            recognizedSubtitleCount: recognizedSegments.filter { !$0.isGap }.count,
            protectedSegmentCount: protectedSegments.count,
            stableDraftRowCount: stableDraftRowCount,
            recognizingDraftRowCount: recognizingDraftRowCount,
            placeholderGapCoverage: coverageDuration(of: placeholderSegments),
            oneLineViolationCount: oneLineViolationCount(in: generatedSegments),
            shortDurationRowCount: shortDurationRowCount(in: generatedSegments),
            longDurationRowCount: longDurationRowCount(in: generatedSegments)
        )
    }

    nonisolated private static func subtitleSegments(
        from snapshot: WhisperRecognitionDraftTimelineSnapshot,
        sourceLabel: String
    ) -> [SubtitleSegment] {
        let jobID = UUID()
        let visiblePackets = snapshot.rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .pending, .recognizing, .failedRange:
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
                    isStable: true,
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

    nonisolated private static func whisperProgressivePlaceholderSegments(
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

    nonisolated private static func whisperProgressivePlaceholderSegment(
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

    nonisolated private static func coverageDuration(of segments: [SubtitleSegment]) -> TimeInterval {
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

    nonisolated private static func oneLineViolationCount(in segments: [SubtitleSegment]) -> Int {
        segments.filter { $0.text.contains("\n") || $0.text.contains("\r") }.count
    }

    nonisolated private static func shortDurationRowCount(in segments: [SubtitleSegment]) -> Int {
        let minimumDuration = WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec
        return segments.filter { $0.end - $0.start < minimumDuration - 0.001 }.count
    }

    nonisolated private static func longDurationRowCount(in segments: [SubtitleSegment]) -> Int {
        let maximumDuration = WhisperSubtitlePackagingProfile.koreanInitial.hardMaxDurationSec
        return segments.filter { $0.end - $0.start > maximumDuration + 0.001 }.count
    }

    nonisolated private static func visibleWhisperDraftRowCount(
        in snapshot: WhisperRecognitionDraftTimelineSnapshot,
        matching states: Set<WhisperRecognitionDraftState>
    ) -> Int {
        snapshot.rows.filter { row in
            states.contains(row.state)
                && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
    }

    nonisolated private static func rangesOverlap(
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
            "runtime_clip_audio_cache_elapsed_sec": .double(metrics.clipAudioCacheElapsed),
            "runtime_clip_audio_cache_used": .bool(metrics.usesClipAudioCache),
            "runtime_vad_elapsed_sec": .double(metrics.vadElapsed),
            "runtime_transcription_elapsed_sec": .double(metrics.transcriptionElapsed),
            "runtime_packaging_elapsed_sec": .double(metrics.packagingElapsed),
            "runtime_window_elapsed_sec": .double(metrics.windowElapsed),
            "runtime_batch_window_count": .int(metrics.batchWindowCount),
            "resource_governor_policy": .string(metrics.resourceGovernorPolicyID),
            "resource_governor_throttled": .bool(metrics.resourceGovernorThrottled),
            "resource_governor_worker_count": .int(metrics.resourceGovernorWorkerCount),
            "resource_governor_publish_interval_sec": .double(metrics.resourceGovernorPublishMinimumInterval),
            "resource_governor_playback_active": .bool(metrics.resourceGovernorPlaybackActive),
            "resource_governor_edit_active": .bool(metrics.resourceGovernorEditActive)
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
            fields["real_time_factor"] = .double(realTimeFactor)
            fields["whisper_real_time_factor"] = .double(realTimeFactor)
        } else {
            fields["real_time_factor"] = .double(0)
        }
        return fields
    }

    static func mergedWhisperProgressiveRuntimeMetricFields(
        previous: [String: AutomationLogValue],
        current: [String: AutomationLogValue]
    ) -> [String: AutomationLogValue] {
        var merged = current
        let currentThrottled = automationBool(current["resource_governor_throttled"])
        let previousThrottled = automationBool(previous["resource_governor_throttled"])
        let previousAggregateThrottled = automationBool(
            previous["resource_governor_throttled_during_recognition"]
        )
        let observedThrottle = currentThrottled || previousThrottled || previousAggregateThrottled
        merged["resource_governor_throttled_during_recognition"] = .bool(observedThrottle)
        guard observedThrottle else { return merged }

        if currentThrottled {
            merged["resource_governor_throttle_policy_during_recognition"] =
                current["resource_governor_policy"] ?? .string("")
            merged["resource_governor_worker_count_during_recognition"] =
                current["resource_governor_worker_count"] ?? .int(0)
            merged["resource_governor_publish_interval_during_recognition_sec"] =
                current["resource_governor_publish_interval_sec"] ?? .double(0)
            merged["resource_governor_playback_active_during_recognition"] =
                current["resource_governor_playback_active"] ?? .bool(false)
            merged["resource_governor_edit_active_during_recognition"] =
                current["resource_governor_edit_active"] ?? .bool(false)
            return merged
        }

        if previousAggregateThrottled {
            merged["resource_governor_throttle_policy_during_recognition"] =
                previous["resource_governor_throttle_policy_during_recognition"] ?? .string("")
            merged["resource_governor_worker_count_during_recognition"] =
                previous["resource_governor_worker_count_during_recognition"] ?? .int(0)
            merged["resource_governor_publish_interval_during_recognition_sec"] =
                previous["resource_governor_publish_interval_during_recognition_sec"] ?? .double(0)
            merged["resource_governor_playback_active_during_recognition"] =
                previous["resource_governor_playback_active_during_recognition"] ?? .bool(false)
            merged["resource_governor_edit_active_during_recognition"] =
                previous["resource_governor_edit_active_during_recognition"] ?? .bool(false)
            return merged
        }

        merged["resource_governor_throttle_policy_during_recognition"] =
            previous["resource_governor_policy"] ?? .string("")
        merged["resource_governor_worker_count_during_recognition"] =
            previous["resource_governor_worker_count"] ?? .int(0)
        merged["resource_governor_publish_interval_during_recognition_sec"] =
            previous["resource_governor_publish_interval_sec"] ?? .double(0)
        merged["resource_governor_playback_active_during_recognition"] =
            previous["resource_governor_playback_active"] ?? .bool(false)
        merged["resource_governor_edit_active_during_recognition"] =
            previous["resource_governor_edit_active"] ?? .bool(false)
        return merged
    }

    static func whisperProgressiveCompletionRuntimeFields(
        _ lastRuntimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics?,
        latestRuntimeMetricFields: [String: AutomationLogValue]
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = lastRuntimeMetrics.map(Self.whisperProgressiveRuntimeFields) ?? [:]
        guard !latestRuntimeMetricFields.isEmpty else { return fields }
        fields.merge(latestRuntimeMetricFields, uniquingKeysWith: { _, new in new })
        return fields
    }

    private static func automationBool(_ value: AutomationLogValue?) -> Bool {
        guard case .bool(let boolValue) = value else { return false }
        return boolValue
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

    func hydrateWhisperMenuInstalledModelsFromDisk(
        reason: String,
        fileManager: FileManager = .default
    ) {
        let restored = Self.restoredWhisperMenuModels(fileManager: fileManager)
        guard !restored.installedModelIDs.isEmpty else {
            logAutomation(
                "whisper_menu_model_cache_restore_skipped",
                fields: [
                    "reason": .string(reason),
                    "restored_model_count": .int(0),
                    "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                    "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                    "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                    "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                    "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                    "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                    "status": .string("empty")
                ]
            )
            return
        }

        whisperMenuModelURLsByID.merge(restored.modelURLsByID) { _, new in new }
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.formUnion(restored.installedModelIDs)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos.merge(restored.installInfosByID) { _, new in new }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "restored_model_count": .int(restored.installedModelIDs.count),
                "restored_model_ids": .string(restored.installedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "migrated_model_count": .int(restored.migratedModelIDs.count),
                "migrated_model_ids": .string(restored.migratedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_verified_model_count": .int(restored.checksumVerifiedModelIDs.count),
                "checksum_verified_model_ids": .string(restored.checksumVerifiedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_model_count": .int(restored.checksumMismatchModelIDs.count),
                "checksum_mismatch_model_ids": .string(restored.checksumMismatchModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_mismatch_repaired_model_count": .int(restored.checksumMismatchRepairedModelIDs.count),
                "checksum_mismatch_repaired_model_ids": .string(restored.checksumMismatchRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "checksum_unreadable_model_count": .int(restored.checksumUnreadableModelIDs.count),
                "checksum_unreadable_model_ids": .string(restored.checksumUnreadableModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repaired_model_count": .int(restored.partialRepairedModelIDs.count),
                "partial_repaired_model_ids": .string(restored.partialRepairedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "partial_repair_failed_model_count": .int(restored.partialRepairFailedModelIDs.count),
                "partial_repair_failed_model_ids": .string(restored.partialRepairFailedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "status": .string("ok")
            ]
        )
    }

    func setWhisperRecognitionSTT2CandidateEnabled(_ enabled: Bool) {
        guard appEnvironment.isInternalBuild else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields["requested_stt2_candidate_enabled"] = .bool(enabled)
            fields["current_stt2_candidate_enabled"] = .bool(whisperRecognitionMenuState.usesSTT2Candidate)
            fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
            fields["reason"] = .string("internal_only")
            logAutomation(
                "whisper_menu_stt2_candidate_toggle_ignored",
                fields: fields
            )
            return
        }

        guard !whisperRecognitionMenuState.phase.isBusy else {
            var fields = Self.whisperMenuSTT2CandidateFields(
                enabled: whisperRecognitionMenuState.usesSTT2Candidate,
                runtimeStatus: "not_run"
            )
            fields.merge(
                Self.whisperMenuRuntimeContextFields(
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "not_run"
                ),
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
            detailText: enabled ? "Use STT2 queued" : "Use STT2 disabled",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(
                stt1: whisperMenuCurrentLaneStatus(.stt1, fallback: .off),
                stt2: enabled ? .queued : .off,
                vad: whisperMenuCurrentLaneStatus(.vad, fallback: .on)
            )
        )
        var fields = Self.whisperMenuSTT2CandidateFields(
            enabled: enabled,
            runtimeStatus: enabled ? "gated_not_run" : "off"
        )
        fields.merge(
            Self.whisperMenuRuntimeContextFields(
                resourceProfile: DeviceResourceManager.currentProfile(),
                vadRuntimeStatus: "not_run"
            ),
            uniquingKeysWith: { _, new in new }
        )
        fields["phase"] = .string(whisperRecognitionMenuState.phase.rawValue)
        fields["candidate_model_id"] = .string(candidate.runtimeModelID.rawValue)
        logAutomation("whisper_menu_stt2_candidate_toggled", fields: fields)
        if enabled {
            prewarmWhisperSTT2CandidateModelIfAvailable(reason: "stt2_candidate_queued")
        } else {
            requestCancelWhisperSTT2CandidatePrewarm(reason: "stt2_candidate_disabled")
        }
    }

    func downloadSelectedWhisperRecognitionModel() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        if let modelURL = installedWhisperMenuModelURL(for: modelID) {
            let installChecksum = (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [Self.whisperMenuModelInstallInfoFilename]
            )) ?? whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.checksum ?? ""
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: installChecksum
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
            whisperMenuModelURLsByID[modelID] = modelURL
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: installInfo
            )
            var fields = whisperMenuModelAvailabilityFields(modelID)
            fields.merge(
                [
                    "model_id": .string(modelID.rawValue),
                    "runtime_variant": .string(installInfo.runtimeVariant),
                    "installed_version": .string(installInfo.installedVersion),
                    "available_version": .string(installInfo.availableVersion),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "status": .string("ready")
                ],
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_model_download_skipped_local_cache",
                fields: fields
            )
            prewarmWhisperMenuModelIfAvailable(modelID, reason: "local_cache_restored")
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("download_model", modelID: modelID, reason: "model_gate")
            return
        }

        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Downloading \(whisperMenuModelDisplayName(modelID))"
        )
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "model_id": .string(modelID.rawValue),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("started")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_menu_model_download_started", fields: fields)

        startWhisperModelDownloadProgressTicker(modelID: modelID)
        whisperModelDownloadTask = Task { @MainActor [weak self] in
            await self?.performWhisperMenuModelDownload(modelID: modelID)
        }
    }

    func updateSelectedWhisperRecognitionModel() {
        guard canRunWhisperMenuModelOperation else { return }
        let modelID = whisperRecognitionMenuState.selectedModelID
        guard whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.isUpdateAvailable == true else {
            logAutomation(
                "whisper_menu_model_update_ignored",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string("no_update_available"),
                    "status": .string("ignored")
                ]
            )
            return
        }
        guard whisperMenuModelCanDownload(modelID) else {
            rejectWhisperMenuAction("update_model", modelID: modelID, reason: "model_gate")
            return
        }
        updateWhisperRecognitionMenuState(
            phase: .downloading,
            progressFraction: Self.whisperMenuInitialDownloadProgress,
            detailText: "Updating \(whisperMenuModelDisplayName(modelID))"
        )
        logAutomation(
            "whisper_menu_model_update_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "installed_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""),
                "available_version": .string(whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion ?? ""),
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
        cleanupWhisperMenuPartialDownload(modelID: whisperRecognitionMenuState.selectedModelID, reason: "cancelled")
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
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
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
        let livePerformanceProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        let resourceGovernorPlaybackActive = isPlaying || playbackController.isPlaying
        let resourceGovernorEditActive = timelineDragSession != nil
        let resourceGovernorDecision = WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: livePerformanceProfile,
            modelID: modelID,
            playbackActive: resourceGovernorPlaybackActive,
            editActive: resourceGovernorEditActive
        )
        let performanceProfile = resourceGovernorDecision.profile
        let recognitionStartedUptime = ProcessInfo.processInfo.systemUptime
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        updateWhisperRecognitionMenuState(
            phase: .recognizing,
            progressFraction: Self.whisperMenuInitialRecognitionProgress,
            detailText: "Auto Caption starting",
            ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .running)
        )
        statusMessage = "Auto Caption starting"
        var fields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "runtime_variant": .string(
                WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
            ),
            "installed_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.installedVersion ?? ""
            ),
            "available_version": .string(
                whisperRecognitionMenuState.modelInstallInfosByID[modelID]?.availableVersion
                    ?? WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion
                    ?? ""
            ),
            "model_cache_restored": .bool(whisperMenuModelURLsByID[modelID] != nil),
            "media_filename": .string(mediaURL.lastPathComponent),
            "subtitle_count_before_recognition": .int(subtitles.count),
            "blank_subtitle_state_before_recognition": .bool(subtitles.isEmpty),
            "video_loaded_before_recognition": .bool(isVideoLoaded),
            "selected_srt_present_before_recognition": .bool(selectedSrtURL != nil),
            "duration_sec": .double(duration),
            "clip_limit_sec": .double(performanceProfile.firstProofClipLimit),
            "duration_policy": .string("full_video"),
            "base_worker_count": .int(livePerformanceProfile.transcriptionWorkerCount),
            "worker_count": .int(performanceProfile.transcriptionWorkerCount),
            "live_accuracy_policy": .string("stable_rows_only"),
            "recognizing_rows_published": .bool(false),
            "resource_governor_policy": .string(resourceGovernorDecision.policyID),
            "resource_governor_throttled": .bool(resourceGovernorDecision.isThrottled),
            "resource_governor_playback_active": .bool(resourceGovernorPlaybackActive),
            "resource_governor_edit_active": .bool(resourceGovernorEditActive),
            "recognition_background_task_priority": .string(
                Self.whisperRecognitionBackgroundTaskPriorityLabel(
                    modelID: modelID,
                    playbackActive: resourceGovernorPlaybackActive,
                    editActive: resourceGovernorEditActive
                )
            ),
            "live_draft_window_sec": .double(performanceProfile.firstStableWindowDuration),
            "draft_publish_batching_enabled": .bool(performanceProfile.batchesDraftSubtitlePublishes),
            "progress_fraction": .double(Self.whisperMenuInitialRecognitionProgress),
            "progress_visible": .bool(true),
            "status": .string("started")
        ]
        fields.merge(whisperMenuModelAvailabilityFields(modelID), uniquingKeysWith: { _, new in new })
        fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .running), uniquingKeysWith: { _, new in new })
        fields.merge(
            Self.whisperMenuRecognitionRuntimeFields(
                stt2CandidateEnabled: stt2CandidateEnabled,
                resourceProfile: resourceProfile,
                vadRuntimeStatus: "pending"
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
        whisperProgressiveLastAppliedSnapshotUptime = nil
        whisperProgressiveLatestRuntimeMetricFields = [:]
        whisperProgressiveLatestVADMetricFields = [:]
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
        guard whisperMenuModelIsReadyForRecognition(modelID) || whisperMenuModelCanDownload(modelID) else {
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
        whisperModelPrewarmTask = Task { [weak self] in
            do {
                let result = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                let installChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
                await MainActor.run {
                    let appliedChecksum = self?.refreshWhisperMenuModelInstallInfoAfterPrepare(
                        modelID: modelID,
                        modelURL: modelURL,
                        checksum: installChecksum
                    ) ?? ""
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "checksum": .string(appliedChecksum),
                            "trigger": .string(reason),
                            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
                            "whisperkit_cache_hit": .bool(result.cacheHit),
                            "status": .string("ok")
                        ]
                    )
                }
                return result
            } catch is CancellationError {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_model_prewarm_cancelled",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "status": .string("cancelled")
                        ]
                    )
                }
                return nil
            } catch {
                await MainActor.run {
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
                }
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
                let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
                let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                    modelID: modelID,
                    modelURL: modelURL,
                    checksum: computedChecksum
                )
                let prepareFields: [String: AutomationLogValue] = [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(installChecksum),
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
                        "checksum": .string(installChecksum),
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
        let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        let installChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: computedChecksum
        )
        let prepareFields: [String: AutomationLogValue] = [
            "model_id": .string(modelID.rawValue),
            "model_folder": .string(modelURL.lastPathComponent),
            "checksum": .string(installChecksum),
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
            Self.migrateLegacyWhisperMenuModelIfNeeded(for: modelID, fileManager: fileManager).modelURL,
            Self.legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        var seen: Set<String> = []
        for candidate in candidates where !seen.contains(candidate.path) {
            seen.insert(candidate.path)
            if whisperMenuModelURLsByID[modelID]?.standardizedFileURL == candidate,
               whisperRecognitionMenuState.installedModelIDs.contains(modelID),
               whisperRecognitionMenuState.modelInstallInfosByID[modelID] != nil,
               Self.isCompleteWhisperMenuModelDirectory(candidate, fileManager: fileManager) {
                return candidate
            }
            if Self.verifiedWhisperMenuModelInstallInfo(
                for: modelID,
                modelURL: candidate,
                fileManager: fileManager
            ) != nil {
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

    private func prewarmWhisperSTT2CandidateModelIfAvailable(reason: String) {
        let modelID = WhisperRecognitionSTT2Candidate.fixed.runtimeModelID
        guard appEnvironment.isInternalBuild else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "internal_only", trigger: reason)
            return
        }
        guard !whisperRecognitionMenuState.isRecognitionRunning else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "recognition_running", trigger: reason)
            return
        }
        guard let modelURL = installedWhisperMenuModelURL(for: modelID) else {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "model_missing", trigger: reason)
            return
        }

        let modelPath = modelURL.standardizedFileURL.path
        if whisperSTT2CandidatePrewarmModelID == modelID,
           whisperSTT2CandidatePrewarmModelPath == modelPath,
           whisperSTT2CandidatePrewarmTask != nil {
            logWhisperSTT2CandidatePrewarmSkipped(modelID: modelID, reason: "existing_task", trigger: reason)
            return
        }
        if whisperSTT2CandidatePrewarmTask != nil {
            requestCancelWhisperSTT2CandidatePrewarm(reason: "model_path_changed")
        }

        logAutomation(
            "whisper_menu_stt2_candidate_prewarm_started",
            fields: [
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "trigger": .string(reason),
                "stt2_prepare_mitigation_policy": .string("deferred_dedicated_runtime_prewarm"),
                "stt2_prepare_mitigation_status": .string("source_internal_stt2_prewarm_no_public_exposure"),
                "status": .string("started")
            ]
        )

        let runtime = whisperSTT2CandidatePrewarmRuntime
        whisperSTT2CandidatePrewarmModelID = modelID
        whisperSTT2CandidatePrewarmModelPath = modelPath
        whisperSTT2CandidatePrewarmTask = Task { [weak self] in
            do {
                let result = try await runtime.prepareSmallModel(from: modelURL)
                try Task.checkCancellation()
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_stt2_candidate_prewarm_completed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "whisperkit_prepare_elapsed_sec": .double(result.elapsed),
                            "whisperkit_cache_hit": .bool(result.cacheHit),
                            "stt2_prepare_mitigation_policy": .string("deferred_dedicated_runtime_prewarm"),
                            "stt2_prepare_mitigation_status": .string("source_internal_stt2_prewarm_no_public_exposure"),
                            "status": .string("ok")
                        ]
                    )
                }
                return result
            } catch is CancellationError {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_stt2_candidate_prewarm_cancelled",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "status": .string("cancelled")
                        ]
                    )
                }
                return nil
            } catch {
                await MainActor.run {
                    self?.logAutomation(
                        "whisper_menu_stt2_candidate_prewarm_failed",
                        fields: [
                            "model_id": .string(modelID.rawValue),
                            "model_folder": .string(modelURL.lastPathComponent),
                            "trigger": .string(reason),
                            "error": .string(String(describing: error)),
                            "status": .string("failed")
                        ]
                    )
                }
                return nil
            }
        }
    }

    @discardableResult
    private func requestCancelWhisperSTT2CandidatePrewarm(reason: String) -> Task<WhisperKitRecognitionPreparationResult?, Never>? {
        guard let task = whisperSTT2CandidatePrewarmTask else { return nil }
        let cancelledModelID = whisperSTT2CandidatePrewarmModelID
        let cancelledModelPath = whisperSTT2CandidatePrewarmModelPath
        task.cancel()
        whisperSTT2CandidatePrewarmTask = nil
        whisperSTT2CandidatePrewarmModelID = nil
        whisperSTT2CandidatePrewarmModelPath = nil
        logAutomation(
            "whisper_menu_stt2_candidate_prewarm_cancel_requested",
            fields: [
                "model_id": .string(cancelledModelID?.rawValue ?? ""),
                "model_path_tail": .string(URL(fileURLWithPath: cancelledModelPath ?? "").lastPathComponent),
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
        return task
    }

    private func logWhisperSTT2CandidatePrewarmSkipped(
        modelID: WhisperRecognitionModelID,
        reason: String,
        trigger: String
    ) {
        logAutomation(
            "whisper_menu_stt2_candidate_prewarm_skipped",
            fields: [
                "model_id": .string(modelID.rawValue),
                "trigger": .string(trigger),
                "reason": .string(reason),
                "stt2_prepare_mitigation_policy": .string("deferred_dedicated_runtime_prewarm"),
                "stt2_prepare_mitigation_status": .string("source_internal_stt2_prewarm_skipped"),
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
            let computedChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: modelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            let preparedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: computedChecksum
            )
            let preparedInstallInfo = whisperRecognitionMenuState.modelInstallInfosByID[modelID]
                ?? Self.whisperMenuModelInstallInfo(
                    for: modelID,
                    modelURL: modelURL,
                    checksum: preparedChecksum
                )
            markWhisperMenuModelInstalled(
                modelID,
                detailText: "\(whisperMenuModelDisplayName(modelID)) ready",
                installInfo: preparedInstallInfo
            )
            logAutomation(
                "whisper_menu_model_download_completed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "model_folder": .string(modelURL.lastPathComponent),
                    "checksum": .string(preparedChecksum),
                    "installed_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "available_version": .string(
                        WhisperRecognitionModelCatalog.descriptor(for: modelID)?.availableVersion ?? ""
                    ),
                    "whisperkit_prepare_elapsed_sec": .double(whisperKitPrepare.elapsed),
                    "whisperkit_cache_hit": .bool(whisperKitPrepare.cacheHit),
                    "model_prepare_reason": .string("after_download"),
                    "status": .string("ok")
                ]
            )
        } catch is CancellationError {
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "cancelled")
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
            rollbackWhisperMenuModelDownloadFailure(modelID: modelID)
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

    @discardableResult
    func rollbackWhisperMenuModelDownloadFailure(modelID: WhisperRecognitionModelID) -> Int {
        let removedCount = cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "download_failed")
        logAutomation(
            "whisper_menu_model_download_rollback_completed",
            fields: [
                "model_id": .string(modelID.rawValue),
                "removed_artifact_count": .int(removedCount),
                "reason": .string("download_failed"),
                "status": .string("ok")
            ]
        )
        return removedCount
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

    @discardableResult
    func cleanupWhisperMenuPartialDownload(
        modelID: WhisperRecognitionModelID,
        reason: String = "partial_download"
    ) -> Int {
        guard !whisperRecognitionMenuState.installedModelIDs.contains(modelID) else { return 0 }
        let fileManager = FileManager.default
        let directoryURL = Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        let deleteURLs = Self.whisperMenuModelDeleteCandidateURLs(
            for: modelID,
            recordedURL: whisperMenuModelURLsByID[modelID],
            fileManager: fileManager
        )
        .filter { fileManager.fileExists(atPath: $0.path) }
        guard !deleteURLs.isEmpty || fileManager.fileExists(atPath: directoryURL.path) else { return 0 }

        do {
            var deletedParentURLs: [URL] = []
            var deletedPathTails: [String] = []
            for deleteURL in deleteURLs {
                try fileManager.removeItem(at: deleteURL)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                deletedPathTails.append(deleteURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: deleteURL) }
            }
            if deleteURLs.isEmpty {
                try fileManager.removeItem(at: directoryURL)
                deletedParentURLs.append(directoryURL.deletingLastPathComponent())
                deletedPathTails.append(directoryURL.lastPathComponent)
                Task { await whisperRecognitionRuntime.clearCachedModel(at: directoryURL) }
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            logAutomation(
                "whisper_menu_model_partial_download_removed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "path_tail": .string(deletedPathTails.joined(separator: ",")),
                    "deleted_artifact_count": .int(deletedPathTails.count),
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
                    "status": .string("ok")
                ]
            )
            return deletedPathTails.count
        } catch {
            logAutomation(
                "whisper_menu_model_partial_download_remove_failed",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "reason": .string(reason),
                    "error": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
            return 0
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
            var deletedParentURLs: [URL] = []
            for deleteURL in deleteURLs where fileManager.fileExists(atPath: deleteURL.path) {
                try fileManager.removeItem(at: deleteURL)
                deletedPathTails.append(deleteURL.lastPathComponent)
                deletedParentURLs.append(deleteURL.deletingLastPathComponent())
                await whisperRecognitionRuntime.clearCachedModel(at: deleteURL)
            }
            let prunedParentDirectoryCount = Self.pruneEmptyWhisperMenuParentDirectories(
                startingAt: deletedParentURLs,
                baseURLs: Self.whisperMenuModelDeleteBaseURLs(fileManager: fileManager),
                fileManager: fileManager
            )
            whisperMenuModelURLsByID[modelID] = nil
            var installed = whisperRecognitionMenuState.installedModelIDs
            installed.remove(modelID)
            var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
            installInfos.removeValue(forKey: modelID)
            updateWhisperRecognitionMenuState(
                installedModelIDs: installed,
                modelInstallInfosByID: installInfos,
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
                    "pruned_parent_directory_count": .int(prunedParentDirectoryCount),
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

            let scratchURL = TaptionTemporaryWorkspace
                .voiceDirectory(fileManager: .default)
                .appendingPathComponent("WhisperMenuRecognition", isDirectory: true)
            let backgroundPlaybackActive = isPlaying || playbackController.isPlaying
            let backgroundEditActive = timelineDragSession != nil
            let backgroundTaskPriority = Self.whisperRecognitionBackgroundTaskPriority(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            let backgroundTaskPriorityLabel = Self.whisperRecognitionBackgroundTaskPriorityLabel(
                modelID: modelID,
                playbackActive: backgroundPlaybackActive,
                editActive: backgroundEditActive
            )
            logAutomation(
                "whisper_menu_recognition_background_lane_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "shared_clip_audio_cache_task_priority": .string(backgroundTaskPriorityLabel),
                    "resource_governor_playback_active": .bool(backgroundPlaybackActive),
                    "resource_governor_edit_active": .bool(backgroundEditActive),
                    "status": .string("started")
                ]
            )
            let sharedClipAudioTask = Task.detached(priority: backgroundTaskPriority) {
                try await Self.prepareWhisperRecognitionSharedClipAudioCache(
                    mediaURL: mediaURL,
                    duration: duration,
                    scratchDirectory: scratchURL
                )
            }
            defer { sharedClipAudioTask.cancel() }
            let vadTask = Task { @MainActor [weak self] in
                guard let sharedClipAudioCache = try? await sharedClipAudioTask.value else {
                    return WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "unavailable",
                        source: "shared_clip_audio_cache_failed",
                        speechRanges: [],
                        rawRangeCount: 0,
                        rangeCount: 0,
                        coverage: 0,
                        duration: duration,
                        elapsed: 0,
                        detectorLabel: "",
                        detectorSource: "",
                        usesSharedClipAudioCache: false,
                        sharedClipAudioCacheElapsed: 0
                    )
                }
                return await self?.prepareWhisperRecognitionVADWindowPlan(
                    mediaURL: mediaURL,
                    duration: duration,
                    sharedClipAudioCache: sharedClipAudioCache
                ) ?? WhisperRecognitionVADWindowPlan(
                    runtimeStatus: "unavailable",
                    source: "view_model_released",
                    speechRanges: [],
                    rawRangeCount: 0,
                    rangeCount: 0,
                    coverage: 0,
                    duration: duration,
                    elapsed: 0,
                    detectorLabel: "",
                    detectorSource: "",
                    usesSharedClipAudioCache: false,
                    sharedClipAudioCacheElapsed: 0
                )
            }
            defer { vadTask.cancel() }
            let whisperKitPrepare = try await prepareWhisperMenuModelForRecognition(
                modelID: modelID,
                modelURL: modelURL
            )
            let sharedClipAudioCache = try await sharedClipAudioTask.value
            defer { Self.removeWhisperRecognitionTemporaryAudio(sharedClipAudioCache.audioResult) }
            let vadPlan = await vadTask.value
            try Task.checkCancellation()
            let stream = await whisperRecognitionRuntime.transcribeSmallModelMediaProgressively(
                mediaURL: mediaURL,
                modelFolder: modelURL,
                scratchDirectory: scratchURL,
                duration: duration,
                windowDuration: performanceProfile.firstStableWindowDuration,
                localeIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "ko-KR",
                modelID: modelID,
                sourceLabel: Self.whisperProgressiveRecognitionSourceLabel,
                performanceProfile: performanceProfile,
                windowStrategy: .defaultStrategy,
                vadSpeechRanges: vadPlan.speechRanges,
                vadElapsed: vadPlan.elapsed,
                cachedClipAudioResult: sharedClipAudioCache.audioResult,
                cachedClipAudioElapsed: sharedClipAudioCache.elapsed,
                resourceGovernorStateProvider: { [weak self] in
                    self?.whisperRecognitionResourceGovernorState() ?? .idle
                }
            )
            var snapshotCount = 0
            var lastAudioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
            var lastPacket: WhisperRecognitionProgressiveSnapshotPacket?
            for try await packet in stream {
                try Task.checkCancellation()
                snapshotCount += 1
                lastPacket = packet
                lastAudioPreprocessingMetrics = packet.audioPreprocessingMetrics
                await applyWhisperProgressiveSnapshotPreparingOffMain(packet)
                updateWhisperRecognitionMenuState(
                    phase: .recognizing,
                    progressFraction: packet.progress.fraction,
                    detailText: Self.whisperProgressiveStatusMessage(
                        progress: packet.progress,
                        subtitleCount: subtitles.count
                    )
                )
            }
            let timelinePrewarmFields = prewarmWhisperPostRecognitionPlaybackTimelineCache(
                modelID: modelID,
                snapshotCount: snapshotCount
            )
            let computedChecksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
            let finalInstallChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: computedChecksum
            )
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
                "checksum": .string(finalInstallChecksum),
                "status": .string("ok")
            ]
            fields.merge(timelinePrewarmFields, uniquingKeysWith: { _, new in new })
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .complete, stt2: stt2Status, vad: .complete), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: vadPlan.runtimeStatus
                ),
                uniquingKeysWith: { _, new in new }
            )
            fields.merge(Self.whisperRecognitionVADFields(vadPlan), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionComputeFields(workerCount: performanceProfile.transcriptionWorkerCount),
                uniquingKeysWith: { _, new in new }
            )
            fields["shared_clip_audio_cache_task_priority"] = .string(backgroundTaskPriorityLabel)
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
            fields.merge(
                Self.whisperProgressiveCompletionRuntimeFields(
                    lastPacket?.runtimeMetrics,
                    latestRuntimeMetricFields: whisperProgressiveLatestRuntimeMetricFields
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("whisper_menu_recognition_completed", fields: fields)
        } catch is CancellationError {
            let cancelInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
            cleanupWhisperMenuPartialDownload(modelID: modelID, reason: "recognition_cancelled")
            let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "cancelled")
            updateWhisperRecognitionMenuState(
                phase: .cancelled,
                progressFraction: whisperRecognitionMenuState.progressFraction,
                detailText: "Auto Caption stopped",
                ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .off, stt2: stt2Status, vad: .on)
            )
            var fields: [String: AutomationLogValue] = [
                "model_id": .string(modelID.rawValue),
                "checksum": .string(cancelInstallChecksum),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("cancelled")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .off, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "cancelled"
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
            let failureInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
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
                "checksum": .string(failureInstallChecksum),
                "error": .string(String(describing: error)),
                "removed_temporary_row_count": .int(removedTemporaryRows),
                "status": .string("failed")
            ]
            fields.merge(Self.whisperMenuEnsembleFields(stt1: .failed, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
            fields.merge(
                Self.whisperMenuRecognitionRuntimeFields(
                    stt2CandidateEnabled: stt2CandidateEnabled,
                    resourceProfile: DeviceResourceManager.currentProfile(),
                    vadRuntimeStatus: "failed"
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

    nonisolated private static func prepareWhisperRecognitionSharedClipAudioCache(
        mediaURL: URL,
        duration: TimeInterval,
        scratchDirectory: URL
    ) async throws -> WhisperRecognitionSharedClipAudioCache {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let result = try await extractor.extractAudio(
            request: WhisperRecognitionAudioExtractionRequest(
                sourceMediaURL: mediaURL,
                outputDirectory: scratchDirectory,
                maximumDuration: duration > 0 ? duration : nil,
                startTime: 0,
                preprocessingMode: .denoisePlusClearVoice
            )
        )
        return WhisperRecognitionSharedClipAudioCache(
            audioResult: result,
            elapsed: ProcessInfo.processInfo.systemUptime - startedAt
        )
    }

    nonisolated private static func removeWhisperRecognitionTemporaryAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval
    ) async -> WhisperRecognitionVADWindowPlan {
        await prepareWhisperRecognitionVADWindowPlan(
            mediaURL: mediaURL,
            duration: duration,
            sharedClipAudioCache: nil
        )
    }

    private func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache? = nil
    ) async -> WhisperRecognitionVADWindowPlan {
        if sharedClipAudioCache == nil {
            let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
                from: waveformSpeechRanges,
                duration: duration
            )
            if !cachedRanges.isEmpty {
                let plan = Self.whisperRecognitionVADWindowPlan(
                    source: "waveform_loaded_ranges",
                    rawRanges: waveformSpeechRanges,
                    speechRanges: cachedRanges,
                    duration: duration,
                    elapsed: 0,
                    detectorLabel: "Waveform VAD",
                    detectorSource: "waveform_cache",
                    usesSharedClipAudioCache: false,
                    sharedClipAudioCacheElapsed: 0
                )
                let fields = Self.whisperRecognitionVADFields(plan)
                whisperProgressiveLatestVADMetricFields = fields
                logAutomation("whisper_menu_vad_completed", fields: fields)
                return plan
            }
        }

        if sharedClipAudioCache == nil,
           case .loading = waveformSpeechRegionLoadState,
           let existingTask = waveformSpeechRegionSession.loadTask {
            logAutomation(
                "whisper_menu_vad_started",
                fields: [
                    "vad_source": .string("waveform_existing_task"),
                    "status": .string("started")
                ]
            )
            let startedAt = ProcessInfo.processInfo.systemUptime
            let result = await existingTask.value
            return applyWhisperRecognitionVADResult(
                result,
                source: "waveform_existing_task",
                duration: duration,
                elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt
            )
        }

        let requestID = UUID()
        let vadURL = sharedClipAudioCache?.audioResult.audioURL ?? mediaURL
        let vadSource = sharedClipAudioCache == nil ? "speech_region_loader" : "shared_clip_audio_cache"
        let request = WaveformSpeechRegionLoadRequest(
            requestID: requestID,
            url: vadURL,
            sourceID: mediaURL.lastPathComponent,
            durationHint: duration > 0 ? duration : nil,
            sensitivitySettings: editorInterfaceSettings.effectiveWaveformVADSettings
        )
        logAutomation(
            "whisper_menu_vad_started",
            fields: [
                "vad_source": .string(vadSource),
                "media_filename": .string(mediaURL.lastPathComponent),
                "vad_uses_shared_clip_audio_cache": .bool(sharedClipAudioCache != nil),
                "vad_shared_clip_audio_cache_elapsed_sec": .double(sharedClipAudioCache?.elapsed ?? 0),
                "status": .string("started")
            ]
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        let result = await speechRegionLoader(request).value
        return applyWhisperRecognitionVADResult(
            result,
            source: vadSource,
            duration: duration,
            elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
            usesSharedClipAudioCache: sharedClipAudioCache != nil,
            sharedClipAudioCacheElapsed: sharedClipAudioCache?.elapsed ?? 0
        )
    }

    private func applyWhisperRecognitionVADResult(
        _ result: WaveformSpeechRegionLoadResult,
        source: String,
        duration: TimeInterval,
        elapsedOverride: TimeInterval? = nil,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0
    ) -> WhisperRecognitionVADWindowPlan {
        let elapsed = max(0, elapsedOverride ?? (Double(result.elapsedMilliseconds) / 1000))
        if result.isCancelled {
            let plan = WhisperRecognitionVADWindowPlan(
                runtimeStatus: "cancelled",
                source: source,
                speechRanges: [],
                rawRangeCount: result.extraction.speechRanges.count,
                rangeCount: 0,
                coverage: 0,
                duration: max(0, duration),
                elapsed: elapsed,
                detectorLabel: result.extraction.detectorLabel,
                detectorSource: result.extraction.detectorSource,
                usesSharedClipAudioCache: usesSharedClipAudioCache,
                sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed
            )
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_cancelled", fields: fields)
            return plan
        }

        let speechRanges = Self.whisperRecognitionVADSpeechRanges(
            from: result.extraction.speechRanges,
            duration: duration
        )
        let plan = Self.whisperRecognitionVADWindowPlan(
            source: source,
            rawRanges: result.extraction.speechRanges,
            speechRanges: speechRanges,
            duration: duration,
            elapsed: elapsed,
            detectorLabel: result.extraction.detectorLabel,
            detectorSource: result.extraction.detectorSource,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed
        )
        let fields = Self.whisperRecognitionVADFields(plan)
        whisperProgressiveLatestVADMetricFields = fields
        logAutomation("whisper_menu_vad_completed", fields: fields)
        return plan
    }

    private func ensureWhisperMenuModelDownloaded(
        _ modelID: WhisperRecognitionModelID
    ) async throws -> WhisperRecognitionModelRecord {
        if let modelURL = whisperMenuModelURLsByID[modelID],
           let installInfo = Self.verifiedWhisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            fileManager: .default
           ) {
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_existing_url",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                updatedAt: Date()
            )
        }
        if let modelURL = installedWhisperMenuModelURL(for: modelID),
           let installInfo = Self.verifiedWhisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            fileManager: .default
           ) {
            whisperMenuModelURLsByID[modelID] = modelURL
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_disk_cache",
                installInfo: installInfo
            )
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .installed,
                localURL: modelURL,
                checksum: installInfo.checksum,
                updatedAt: Date()
            )
        }
        guard whisperMenuModelCanDownload(modelID) else {
            throw WhisperKitRecognitionRuntimeError.unsupportedModel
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
        let record = try await downloadWhisperMenuModel(modelID)
        if let modelURL = record.localURL,
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: modelURL,
                checksum: record.checksum ?? ""
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
            restoreWhisperMenuModelState(
                modelID: modelID,
                modelURL: modelURL,
                reason: "recognition_download_completed",
                installInfo: installInfo
            )
        }
        return record
    }

    private func restoreWhisperMenuModelState(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        reason: String,
        installInfo providedInstallInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        let installInfo = providedInstallInfo
            ?? Self.verifiedWhisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, fileManager: .default)
            ?? Self.whisperMenuModelInstallInfo(for: modelID, modelURL: modelURL, checksum: "")
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        logAutomation(
            "whisper_menu_model_cache_restored",
            fields: [
                "reason": .string(reason),
                "model_id": .string(modelID.rawValue),
                "model_folder": .string(modelURL.lastPathComponent),
                "installed_version": .string(installInfo.installedVersion),
                "available_version": .string(installInfo.availableVersion),
                "status": .string("ok")
            ]
        )
    }

    private func downloadWhisperMenuModel(_ modelID: WhisperRecognitionModelID) async throws -> WhisperRecognitionModelRecord {
        try Task.checkCancellation()
        let downloadBase = Self.whisperMenuModelBaseURL(fileManager: .default)
        try? FileManager.default.createDirectory(at: downloadBase, withIntermediateDirectories: true)
        Self.markWhisperMenuStorageUserVisible(at: downloadBase.deletingLastPathComponent())
        let record = try await whisperRecognitionRuntime.downloadModel(
            modelID,
            downloadBase: downloadBase
        )
        try Task.checkCancellation()
        if let modelURL = record.localURL {
            let migrated = Self.migrateLegacyWhisperMenuModelIfNeeded(
                for: modelID,
                fileManager: .default
            )
            let finalModelURL = Self.isCompleteWhisperMenuModelDirectory(
                migrated.modelURL,
                fileManager: .default
            ) ? migrated.modelURL : modelURL
            whisperMenuModelURLsByID[modelID] = finalModelURL
            let installChecksum = await Self.whisperMenuModelArtifactChecksum(
                for: finalModelURL,
                fallbackChecksum: record.checksum ?? ""
            )
            let installInfo = Self.whisperMenuModelInstallInfo(
                for: modelID,
                modelURL: finalModelURL,
                checksum: installChecksum
            )
            Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: finalModelURL, fileManager: .default)
            return WhisperRecognitionModelRecord(
                modelID: record.modelID,
                state: record.state,
                localURL: finalModelURL,
                checksum: installChecksum,
                updatedAt: record.updatedAt
            )
        }
        return record
    }

    private func markWhisperMenuModelInstalled(
        _ modelID: WhisperRecognitionModelID,
        detailText: String,
        installInfo: WhisperRecognitionModelInstallInfo? = nil
    ) {
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        if let installInfo {
            installInfos[modelID] = installInfo
        }
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: .installed,
            progressFraction: 1,
            detailText: detailText
        )
    }

    @discardableResult
    private func refreshWhisperMenuModelInstallInfoAfterPrepare(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String
    ) -> String {
        guard !checksum.isEmpty else { return "" }
        let installInfo = Self.whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: checksum
        )
        Self.writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: .default)
        whisperMenuModelURLsByID[modelID] = modelURL
        var installed = whisperRecognitionMenuState.installedModelIDs
        installed.insert(modelID)
        var installInfos = whisperRecognitionMenuState.modelInstallInfosByID
        installInfos[modelID] = installInfo
        updateWhisperRecognitionMenuState(
            installedModelIDs: installed,
            modelInstallInfosByID: installInfos,
            phase: whisperRecognitionMenuState.phase,
            progressFraction: whisperRecognitionMenuState.progressFraction,
            detailText: whisperRecognitionMenuState.detailText
        )
        return checksum
    }

    @discardableResult
    private func refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
        modelID: WhisperRecognitionModelID
    ) async -> String {
        guard let modelURL = whisperMenuModelURLsByID[modelID] else { return "" }
        let checksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        return refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: checksum
        )
    }

    nonisolated private static func whisperMenuModelArtifactChecksum(
        for modelURL: URL,
        fallbackChecksum: String = ""
    ) async -> String {
        await Task.detached(priority: .utility) {
            (try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
            )) ?? fallbackChecksum
        }.value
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
        var fields = whisperMenuModelAvailabilityFields(modelID)
        fields.merge(
            [
                "action": .string(action),
                "model_id": .string(modelID.rawValue),
                "reason": .string(reason),
                "runtime_download_supported": .bool(
                    WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
                ),
                "runtime_variant": .string(
                    WhisperRecognitionModelCatalog.descriptor(for: modelID)?.runtimeVariant ?? ""
                ),
                "status": .string("rejected")
            ],
            uniquingKeysWith: { _, new in new }
        )
        logAutomation(
            "whisper_menu_action_rejected",
            fields: fields
        )
    }

    nonisolated static func whisperRecognitionVADSpeechRanges(
        from ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [RecognitionTimeRange] {
        let clampedDuration = max(0, duration)
        guard clampedDuration > 0 else { return [] }
        var converted: [RecognitionTimeRange] = []
        converted.reserveCapacity(ranges.count)
        for range in ranges {
            let start = max(0, min(clampedDuration, range.start))
            let end = max(0, min(clampedDuration, range.end))
            if end > start {
                converted.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        converted.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        return converted
    }

    static func whisperRecognitionVADWindowPlan(
        source: String,
        rawRanges: [WaveformSpeechRange],
        speechRanges: [RecognitionTimeRange],
        duration: TimeInterval,
        elapsed: TimeInterval,
        detectorLabel: String,
        detectorSource: String,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0
    ) -> WhisperRecognitionVADWindowPlan {
        let coverage = speechRanges.reduce(0) { total, range in
            total + max(0, range.end - range.start)
        }
        return WhisperRecognitionVADWindowPlan(
            runtimeStatus: speechRanges.isEmpty ? "empty" : "complete",
            source: source,
            speechRanges: speechRanges,
            rawRangeCount: rawRanges.count,
            rangeCount: speechRanges.count,
            coverage: coverage,
            duration: max(0, duration),
            elapsed: max(0, elapsed),
            detectorLabel: detectorLabel,
            detectorSource: detectorSource,
            usesSharedClipAudioCache: usesSharedClipAudioCache,
            sharedClipAudioCacheElapsed: max(0, sharedClipAudioCacheElapsed)
        )
    }

    static func whisperRecognitionVADFields(
        _ plan: WhisperRecognitionVADWindowPlan
    ) -> [String: AutomationLogValue] {
        [
            "vad_runtime_status": .string(plan.runtimeStatus),
            "vad_source": .string(plan.source),
            "vad_raw_range_count": .int(plan.rawRangeCount),
            "vad_range_count": .int(plan.rangeCount),
            "vad_segment_count": .int(plan.rangeCount),
            "vad_coverage_sec": .double(plan.coverage),
            "vad_coverage_ratio": .double(plan.coverageRatio),
            "vad_elapsed_sec": .double(plan.elapsed),
            "runtime_vad_elapsed_sec": .double(plan.elapsed),
            "vad_detector_label": .string(plan.detectorLabel),
            "vad_detector_source": .string(plan.detectorSource),
            "vad_uses_shared_clip_audio_cache": .bool(plan.usesSharedClipAudioCache),
            "vad_shared_clip_audio_cache_elapsed_sec": .double(plan.sharedClipAudioCacheElapsed),
            "status": .string(plan.runtimeStatus == "complete" || plan.runtimeStatus == "empty" ? "ok" : plan.runtimeStatus)
        ]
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
        guard whisperRecognitionMenuState.installedModelIDs.contains(modelID) else {
            return false
        }
        if let modelURL = whisperMenuModelURLsByID[modelID],
           Self.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: .default) {
            return true
        }
        return installedWhisperMenuModelURL(for: modelID) != nil
    }

    private func whisperMenuModelAvailabilityFields(
        _ modelID: WhisperRecognitionModelID
    ) -> [String: AutomationLogValue] {
        let installedUsable = whisperMenuModelIsReadyForRecognition(modelID)
        let manifestDecision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        let runtimeDownloadSupported = WhisperRecognitionModelCatalog.runtimeDownloadIsSupported(for: modelID)
        let manifestGateReason = installedUsable
            ? "local_model_installed_manifest_not_required"
            : manifestDecision.reason
        let manifestGateBlocksCurrentOperation = !installedUsable && !runtimeDownloadSupported
        return [
            "model_gate_reason": .string(whisperMenuModelGateReason(modelID)),
            "model_installed_usable": .bool(installedUsable),
            "manifest_gate_reason": .string(manifestGateReason),
            "manifest_gate_original_reason": .string(manifestDecision.reason),
            "manifest_gate_scope": .string(
                installedUsable ? "remote_download_or_update_only" : "runtime_catalog_or_remote_manifest"
            ),
            "manifest_gate_blocks_current_operation": .bool(manifestGateBlocksCurrentOperation),
            "runtime_download_supported": .bool(runtimeDownloadSupported)
        ]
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
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID),
           !whisperMenuModelIsReadyForRecognition(modelID) {
            return "\(displayName) installed model is incomplete · delete it and install again"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return "\(displayName) is not enabled yet · manifest/checksum proof required"
        case "large_requires_small_pipeline_proof":
            return "\(displayName) is not enabled yet · Small pipeline proof required"
        default:
            guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
                return "\(displayName) is not available for runtime download in this build"
            }
            return "\(displayName) is not enabled yet"
        }
    }

    private func whisperMenuModelGateReason(_ modelID: WhisperRecognitionModelID) -> String {
        if whisperMenuModelIsReadyForRecognition(modelID) {
            return "installed_usable"
        }
        if whisperRecognitionMenuState.installedModelIDs.contains(modelID) {
            return "installed_artifact_missing"
        }
        let decision = WhisperRecognitionModelExpansionGate.decision(for: modelID)
        switch decision.reason {
        case "medium_manifest_missing", "medium_manifest_entry_invalid", "medium_download_proof_missing":
            return decision.reason
        default:
            break
        }
        guard WhisperRecognitionModelCatalog.descriptor(for: modelID)?.isRuntimeDownloadSupported == true else {
            return "runtime_download_unsupported"
        }
        return "runtime_download_supported"
    }

    private func updateWhisperRecognitionMenuState(
        selectedModelID: WhisperRecognitionModelID? = nil,
        installedModelIDs: Set<WhisperRecognitionModelID>? = nil,
        modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo]? = nil,
        usesSTT2Candidate: Bool? = nil,
        phase: WhisperRecognitionMenuPhase,
        progressFraction: Double,
        detailText: String,
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator]? = nil
    ) {
        whisperRecognitionMenuState = WhisperRecognitionMenuState(
            selectedModelID: selectedModelID ?? whisperRecognitionMenuState.selectedModelID,
            installedModelIDs: installedModelIDs ?? whisperRecognitionMenuState.installedModelIDs,
            modelInstallInfosByID: modelInstallInfosByID ?? whisperRecognitionMenuState.modelInstallInfosByID,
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
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String = "not_run"
    ) -> [String: AutomationLogValue] {
        var fields = whisperMenuSTT2CandidateFields(
            enabled: stt2CandidateEnabled,
            runtimeStatus: "not_run"
        )
        fields.merge(
            whisperMenuRuntimeContextFields(
                resourceProfile: resourceProfile,
                vadRuntimeStatus: vadRuntimeStatus
            ),
            uniquingKeysWith: { _, new in new }
        )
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
        resourceProfile: DeviceResourceProfile,
        vadRuntimeStatus: String
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [:]
        fields["recognition_runtime_mode"] = .string("single_whisperkit_progressive")
        fields["vad_candidate_enabled"] = .bool(true)
        fields["vad_runtime_status"] = .string(vadRuntimeStatus)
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
            "stt2_cancellation_status": .string("not_started"),
            "stt2_prepare_mitigation_policy": .string(enabled ? "explicit_queued_ui" : "off"),
            "stt2_prepare_mitigation_status": .string(
                enabled ? "source_ui_queue_only_no_public_exposure" : "off"
            )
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

    private struct WhisperMenuRestoredModels {
        var installedModelIDs: Set<WhisperRecognitionModelID> = []
        var modelURLsByID: [WhisperRecognitionModelID: URL] = [:]
        var installInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo] = [:]
        var migratedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumVerifiedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumMismatchModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumMismatchRepairedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumUnreadableModelIDs: Set<WhisperRecognitionModelID> = []
        var partialRepairedModelIDs: Set<WhisperRecognitionModelID> = []
        var partialRepairFailedModelIDs: Set<WhisperRecognitionModelID> = []
    }

    nonisolated static let whisperMenuModelInstallInfoFilename = "taption-model-install.json"
    nonisolated static let completeWhisperMenuModelArtifactRelativePaths = [
        "AudioEncoder.mlmodelc/coremldata.bin",
        "AudioEncoder.mlmodelc/metadata.json",
        "AudioEncoder.mlmodelc/model.mil",
        "AudioEncoder.mlmodelc/weights/weight.bin",
        "MelSpectrogram.mlmodelc/coremldata.bin",
        "MelSpectrogram.mlmodelc/metadata.json",
        "MelSpectrogram.mlmodelc/model.mil",
        "MelSpectrogram.mlmodelc/weights/weight.bin",
        "TextDecoder.mlmodelc/coremldata.bin",
        "TextDecoder.mlmodelc/metadata.json",
        "TextDecoder.mlmodelc/model.mil",
        "TextDecoder.mlmodelc/weights/weight.bin",
        "config.json",
        "generation_config.json"
    ]

    nonisolated static func whisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL
            .appendingPathComponent("WhisperModels", isDirectory: true)
            .appendingPathComponent("Menu", isDirectory: true)
    }

    nonisolated static func legacyWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseURL
            .appendingPathComponent("WhisperModels", isDirectory: true)
            .appendingPathComponent("Menu", isDirectory: true)
    }

    nonisolated static func whisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(
            for: modelID,
            baseURL: whisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated static func legacyWhisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(
            for: modelID,
            baseURL: legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated private static func whisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        baseURL: URL
    ) -> URL {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let folderName = descriptor?.runtimeVariant ?? modelID.rawValue
        guard let descriptor else {
            return baseURL.appendingPathComponent(folderName, isDirectory: true)
        }
        let repositoryBaseURL = whisperMenuModelRepositoryBaseURL(for: descriptor, baseURL: baseURL)
        return repositoryBaseURL.appendingPathComponent(folderName, isDirectory: true)
    }

    nonisolated static func whisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDownloadCacheDirectoryURL(
            for: modelID,
            baseURL: whisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated private static func legacyWhisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDownloadCacheDirectoryURL(
            for: modelID,
            baseURL: legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated private static func whisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        baseURL: URL
    ) -> URL {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let folderName = descriptor?.runtimeVariant ?? modelID.rawValue
        let repositoryBaseURL: URL
        if let descriptor {
            repositoryBaseURL = whisperMenuModelRepositoryBaseURL(for: descriptor, baseURL: baseURL)
        } else {
            repositoryBaseURL = baseURL.appendingPathComponent("models", isDirectory: true)
        }
        return repositoryBaseURL
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface", isDirectory: true)
            .appendingPathComponent("download", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    nonisolated private static func whisperMenuModelRepositoryBaseURL(
        for descriptor: WhisperRecognitionModelDescriptor,
        baseURL: URL
    ) -> URL {
        descriptor.modelRepository
            .split(separator: "/")
            .reduce(
                baseURL.appendingPathComponent("models", isDirectory: true)
            ) { partialURL, component in
                partialURL.appendingPathComponent(String(component), isDirectory: true)
            }
    }

    nonisolated static func isCompleteWhisperMenuModelDirectory(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        return completeWhisperMenuModelArtifactRelativePaths.allSatisfy { relativePath in
            let artifactURL = whisperMenuModelArtifactURL(modelURL: modelURL, relativePath: relativePath)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: artifactURL.path, isDirectory: &isDirectory) else {
                return false
            }
            return !isDirectory.boolValue
        }
    }

    nonisolated static func whisperMenuModelArtifactURL(
        modelURL: URL,
        relativePath: String
    ) -> URL {
        relativePath.split(separator: "/").reduce(modelURL) { partialURL, component in
            partialURL.appendingPathComponent(String(component), isDirectory: false)
        }
    }

    private static func verifiedWhisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        fileManager: FileManager
    ) -> WhisperRecognitionModelInstallInfo? {
        guard isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager),
              let actualChecksum = try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
              )
        else {
            return nil
        }
        let savedInstallInfo = readWhisperMenuModelInstallInfo(modelURL: modelURL, fileManager: fileManager)
        let installInfo = whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: actualChecksum,
            installedVersion: savedInstallInfo?.installedVersion,
            installedAtISO8601: savedInstallInfo?.installedAtISO8601
        )
        if savedInstallInfo != installInfo {
            writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: fileManager)
        }
        return installInfo
    }

    private static func restoredWhisperMenuModels(fileManager: FileManager) -> WhisperMenuRestoredModels {
        var restored = WhisperMenuRestoredModels()
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            let migrationResult = migrateLegacyWhisperMenuModelIfNeeded(
                for: descriptor.id,
                fileManager: fileManager
            )
            let modelURL = migrationResult.modelURL
            guard isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) else {
                switch repairIncompleteWhisperMenuModelDirectoryIfPresent(modelURL, fileManager: fileManager) {
                case .some(true):
                    restored.partialRepairedModelIDs.insert(descriptor.id)
                case .some(false):
                    restored.partialRepairFailedModelIDs.insert(descriptor.id)
                case nil:
                    break
                }
                continue
            }
            guard let actualChecksum = try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
            ) else {
                restored.checksumUnreadableModelIDs.insert(descriptor.id)
                continue
            }
            let savedInstallInfo = readWhisperMenuModelInstallInfo(modelURL: modelURL, fileManager: fileManager)
            if let savedChecksum = savedInstallInfo?.checksum,
               !savedChecksum.isEmpty,
               savedChecksum != actualChecksum {
                restored.checksumMismatchModelIDs.insert(descriptor.id)
                restored.checksumMismatchRepairedModelIDs.insert(descriptor.id)
            }
            let installInfo = whisperMenuModelInstallInfo(
                for: descriptor.id,
                modelURL: modelURL,
                checksum: actualChecksum,
                installedVersion: savedInstallInfo?.installedVersion,
                installedAtISO8601: savedInstallInfo?.installedAtISO8601
            )
            if savedInstallInfo != installInfo {
                writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: fileManager)
            }
            restored.installedModelIDs.insert(descriptor.id)
            restored.modelURLsByID[descriptor.id] = modelURL
            restored.installInfosByID[descriptor.id] = installInfo
            restored.checksumVerifiedModelIDs.insert(descriptor.id)
            if migrationResult.migratedFromLegacy {
                restored.migratedModelIDs.insert(descriptor.id)
            }
        }
        return restored
    }

    private static func repairIncompleteWhisperMenuModelDirectoryIfPresent(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool? {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: modelURL.path, isDirectory: &isDirectory) else {
            return nil
        }
        guard isDirectory.boolValue else {
            return nil
        }
        do {
            try fileManager.removeItem(at: modelURL)
            return true
        } catch {
            return false
        }
    }

    private static func migrateLegacyWhisperMenuModelIfNeeded(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> (modelURL: URL, migratedFromLegacy: Bool) {
        let modelURL = whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        if isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
            markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
            return (modelURL, false)
        }

        let restoreCandidates = [
            whisperMenuModelDownloadCacheDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDownloadCacheDirectoryURL(for: modelID, fileManager: fileManager)
        ].map(\.standardizedFileURL)

        for restoreCandidate in restoreCandidates
        where isCompleteWhisperMenuModelDirectory(restoreCandidate, fileManager: fileManager) {
            do {
                try fileManager.createDirectory(
                    at: modelURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: modelURL.path) {
                    try? fileManager.removeItem(at: modelURL)
                }
                try fileManager.moveItem(at: restoreCandidate, to: modelURL)
                markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
                return (modelURL, true)
            } catch {
                if !isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
                    try? fileManager.copyItem(at: restoreCandidate, to: modelURL)
                }
                if isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
                    markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
                    return (modelURL, true)
                }
                return (restoreCandidate, false)
            }
        }

        return (modelURL, false)
    }

    private static func whisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String,
        installedVersion: String? = nil,
        installedAtISO8601: String? = nil
    ) -> WhisperRecognitionModelInstallInfo {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let availableVersion = descriptor?.availableVersion ?? ""
        return WhisperRecognitionModelInstallInfo(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? modelID.rawValue,
            modelRepository: descriptor?.modelRepository ?? "",
            installedVersion: installedVersion ?? availableVersion,
            availableVersion: availableVersion,
            checksum: checksum,
            installedAtISO8601: installedAtISO8601 ?? ISO8601DateFormatter().string(from: Date()),
            localPathTail: modelURL.lastPathComponent
        )
    }

    private static func readWhisperMenuModelInstallInfo(
        modelURL: URL,
        fileManager: FileManager
    ) -> WhisperRecognitionModelInstallInfo? {
        let infoURL = modelURL.appendingPathComponent(whisperMenuModelInstallInfoFilename, isDirectory: false)
        guard let data = try? Data(contentsOf: infoURL) else { return nil }
        return try? JSONDecoder().decode(WhisperRecognitionModelInstallInfo.self, from: data)
    }

    private static func writeWhisperMenuModelInstallInfo(
        _ installInfo: WhisperRecognitionModelInstallInfo,
        modelURL: URL,
        fileManager: FileManager
    ) {
        let infoURL = modelURL.appendingPathComponent(whisperMenuModelInstallInfoFilename, isDirectory: false)
        guard let data = try? JSONEncoder().encode(installInfo) else { return }
        try? fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
        markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
        try? data.write(to: infoURL, options: [.atomic])
    }

    private static func markWhisperMenuStorageUserVisible(at directoryURL: URL) {
        var url = directoryURL
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? url.setResourceValues(resourceValues)
    }

    private static func whisperMenuModelDeleteCandidateURLs(
        for modelID: WhisperRecognitionModelID,
        recordedURL: URL?,
        fileManager: FileManager
    ) -> [URL] {
        let baseURLs = whisperMenuModelDeleteBaseURLs(fileManager: fileManager)
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        var candidates = [
            recordedURL,
            whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        for baseURL in baseURLs {
            candidates.append(baseURL.appendingPathComponent(modelID.rawValue, isDirectory: true))
            if let descriptor {
                let repositoryBaseURL = descriptor.modelRepository
                    .split(separator: "/")
                    .reduce(baseURL.appendingPathComponent("models", isDirectory: true)) { partialURL, component in
                        partialURL.appendingPathComponent(String(component), isDirectory: true)
                    }
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant, isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.displayName, isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "_", with: "-"), isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "-", with: "_"), isDirectory: true))
                candidates.append(repositoryBaseURL.appendingPathComponent(descriptor.runtimeVariant, isDirectory: true))
                candidates.append(
                    repositoryBaseURL
                        .appendingPathComponent(".cache", isDirectory: true)
                        .appendingPathComponent("huggingface", isDirectory: true)
                        .appendingPathComponent("download", isDirectory: true)
                        .appendingPathComponent(descriptor.runtimeVariant, isDirectory: true)
                )
            }
        }

        let deletionTokens = whisperMenuModelDeletionTokens(for: modelID)
        for baseURL in baseURLs {
            if let children = try? fileManager.contentsOfDirectory(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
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
        }

        var seen: Set<String> = []
        let uniqueCandidates = candidates.filter { candidate in
            guard !baseURLs.contains(where: { $0.path == candidate.path }),
                  !seen.contains(candidate.path) else {
                return false
            }
            seen.insert(candidate.path)
            return true
        }
        return uniqueCandidates.sorted { lhs, rhs in
            let lhsDepth = lhs.pathComponents.count
            let rhsDepth = rhs.pathComponents.count
            if lhsDepth == rhsDepth {
                return lhs.path > rhs.path
            }
            return lhsDepth > rhsDepth
        }
    }

    private static func whisperMenuModelDeleteBaseURLs(fileManager: FileManager) -> [URL] {
        var seen: Set<String> = []
        return [
            whisperMenuModelBaseURL(fileManager: fileManager),
            legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        ]
        .map(\.standardizedFileURL)
        .filter { url in
            guard !seen.contains(url.path) else { return false }
            seen.insert(url.path)
            return true
        }
    }

    private static func pruneEmptyWhisperMenuParentDirectories(
        startingAt directories: [URL],
        baseURLs: [URL],
        fileManager: FileManager
    ) -> Int {
        let basePaths = Set(baseURLs.map(\.path))
        var prunedPaths: Set<String> = []
        var prunedCount = 0
        for directory in directories {
            var currentURL = directory.standardizedFileURL
            while baseURLs.contains(where: { currentURL.path.hasPrefix($0.path + "/") }),
                  !basePaths.contains(currentURL.path),
                  !prunedPaths.contains(currentURL.path) {
                guard let children = try? fileManager.contentsOfDirectory(
                    at: currentURL,
                    includingPropertiesForKeys: nil,
                    options: []
                ), children.isEmpty else {
                    break
                }
                do {
                    try fileManager.removeItem(at: currentURL)
                    prunedPaths.insert(currentURL.path)
                    prunedCount += 1
                    currentURL = currentURL.deletingLastPathComponent().standardizedFileURL
                } catch {
                    break
                }
            }
        }
        return prunedCount
    }

    private static func whisperMenuRecursiveDeleteCandidateURLs(
        under baseURL: URL,
        tokens: Set<String>,
        fileManager: FileManager,
        maxDepth: Int = 8
    ) -> [URL] {
        guard maxDepth > 0,
              fileManager.fileExists(atPath: baseURL.path),
              let enumerator = fileManager.enumerator(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsPackageDescendants]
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
            if whisperMenuModelDeleteCandidateMatches(url, tokens: tokens)
                || whisperMenuModelDeleteCandidateMatchesPath(url, tokens: tokens) {
                matches.append(url.standardizedFileURL)
            }
            if depth > maxDepth {
                enumerator.skipDescendants()
                continue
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
