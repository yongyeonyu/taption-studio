@preconcurrency import AVFoundation
import Foundation
import UIKit

nonisolated private struct WhisperMenuRecognitionMediaSource: @unchecked Sendable {
    let mediaURL: URL
    let displayName: String
    let recognitionMediaSource: String
    let sharedAudioCacheSourceKey: String
    let playerAsset: AVAsset?
}

nonisolated private struct WhisperProgressiveSnapshotApplyPlan: Sendable {
    let merged: [SubtitleSegment]
    let placeholderSegmentIDs: Set<UUID>
    let recognizingSegmentIDs: Set<UUID>
    let generatedSegmentCount: Int
    let recognizedSubtitleCount: Int
    let protectedSegmentCount: Int
    let stableDraftRowCount: Int
    let recognizingDraftRowCount: Int
    let publishedRecognizingRowCount: Int
    let hiddenRecognizingRowCount: Int
    let liveAccuracyPolicy: String
    let placeholderGapCoverage: TimeInterval
    let oneLineViolationCount: Int
    let shortDurationRowCount: Int
    let longDurationRowCount: Int
}

nonisolated private struct WhisperProgressiveSnapshotSelectionResolution: Sendable {
    let segmentID: UUID?
    let source: String
    let isGap: Bool
    let reason: String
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

nonisolated private struct WhisperMenuInstallChecksumRefreshResult: Sendable {
    let checksum: String
    let source: String
}

nonisolated struct WhisperRecognitionVADWindowPlan: Sendable {
    let runtimeStatus: String
    let source: String
    let vadWindowPolicy: WhisperRecognitionVADWindowPolicyID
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

nonisolated struct WhisperRecognitionSharedClipAudioCache: Sendable {
    let audioResult: WhisperRecognitionAudioExtractionResult
    let elapsed: TimeInterval
}

nonisolated struct WhisperRecognitionSharedClipAudioCacheLease: Sendable {
    let id: UUID
    let key: String
    let cache: WhisperRecognitionSharedClipAudioCache
    let cacheHit: Bool
    let referenceCountAfterAcquire: Int
}

nonisolated struct WhisperRecognitionSharedClipAudioCacheReleaseResult: Sendable {
    let key: String
    let referenceCountAfterRelease: Int
    let scheduledForRemoval: Bool
    let ttl: TimeInterval
}

actor WhisperRecognitionSharedClipAudioCacheStore {
    static let shared = WhisperRecognitionSharedClipAudioCacheStore()

    private struct Entry {
        var cache: WhisperRecognitionSharedClipAudioCache
        var referenceCount: Int
        var generation: Int
        var cleanupTask: Task<Void, Never>?
    }

    private struct InFlight {
        let id: UUID
        let task: Task<WhisperRecognitionSharedClipAudioCache, Error>
    }

    private var entries: [String: Entry] = [:]
    private var inFlight: [String: InFlight] = [:]

    func acquire(
        key: String,
        create: @escaping @Sendable () async throws -> WhisperRecognitionSharedClipAudioCache
    ) async throws -> WhisperRecognitionSharedClipAudioCacheLease {
        let resolvedKey = key.isEmpty ? "unknown" : key
        if var entry = entries[resolvedKey] {
            entry.cleanupTask?.cancel()
            entry.cleanupTask = nil
            entry.referenceCount += 1
            entries[resolvedKey] = entry
            return WhisperRecognitionSharedClipAudioCacheLease(
                id: UUID(),
                key: resolvedKey,
                cache: entry.cache,
                cacheHit: true,
                referenceCountAfterAcquire: entry.referenceCount
            )
        }

        let inFlightID: UUID
        let task: Task<WhisperRecognitionSharedClipAudioCache, Error>
        if let existing = inFlight[resolvedKey] {
            inFlightID = existing.id
            task = existing.task
        } else {
            inFlightID = UUID()
            task = Task(priority: .utility) {
                try await create()
            }
            inFlight[resolvedKey] = InFlight(id: inFlightID, task: task)
        }

        do {
            let cache = try await task.value
            if inFlight[resolvedKey]?.id == inFlightID {
                inFlight.removeValue(forKey: resolvedKey)
            }
            if var entry = entries[resolvedKey] {
                entry.cleanupTask?.cancel()
                entry.cleanupTask = nil
                entry.referenceCount += 1
                entries[resolvedKey] = entry
                return WhisperRecognitionSharedClipAudioCacheLease(
                    id: UUID(),
                    key: resolvedKey,
                    cache: entry.cache,
                    cacheHit: true,
                    referenceCountAfterAcquire: entry.referenceCount
                )
            }
            entries[resolvedKey] = Entry(
                cache: cache,
                referenceCount: 1,
                generation: 0,
                cleanupTask: nil
            )
            return WhisperRecognitionSharedClipAudioCacheLease(
                id: UUID(),
                key: resolvedKey,
                cache: cache,
                cacheHit: false,
                referenceCountAfterAcquire: 1
            )
        } catch {
            if inFlight[resolvedKey]?.id == inFlightID {
                inFlight.removeValue(forKey: resolvedKey)
            }
            throw error
        }
    }

    func release(
        _ lease: WhisperRecognitionSharedClipAudioCacheLease,
        ttl: TimeInterval
    ) -> WhisperRecognitionSharedClipAudioCacheReleaseResult {
        guard var entry = entries[lease.key] else {
            return WhisperRecognitionSharedClipAudioCacheReleaseResult(
                key: lease.key,
                referenceCountAfterRelease: 0,
                scheduledForRemoval: false,
                ttl: max(0, ttl)
            )
        }

        entry.referenceCount = max(0, entry.referenceCount - 1)
        let shouldScheduleRemoval = entry.referenceCount == 0
        let resolvedTTL = max(0, ttl)
        if shouldScheduleRemoval {
            entry.generation += 1
            let generation = entry.generation
            entry.cleanupTask?.cancel()
            entry.cleanupTask = Task { [weak self] in
                let delay = UInt64((resolvedTTL * 1_000_000_000).rounded())
                if delay > 0 {
                    try? await Task.sleep(nanoseconds: delay)
                }
                await self?.expire(key: lease.key, generation: generation)
            }
        }
        entries[lease.key] = entry
        return WhisperRecognitionSharedClipAudioCacheReleaseResult(
            key: lease.key,
            referenceCountAfterRelease: entry.referenceCount,
            scheduledForRemoval: shouldScheduleRemoval,
            ttl: resolvedTTL
        )
    }

    func removeAll() {
        inFlight.values.forEach { $0.task.cancel() }
        inFlight.removeAll()
        for (_, entry) in entries {
            entry.cleanupTask?.cancel()
            ContentViewModel.removeWhisperRecognitionTemporaryAudio(entry.cache.audioResult)
        }
        entries.removeAll()
    }

    private func expire(key: String, generation: Int) {
        guard let entry = entries[key],
              entry.referenceCount == 0,
              entry.generation == generation else {
            return
        }
        ContentViewModel.removeWhisperRecognitionTemporaryAudio(entry.cache.audioResult)
        entries.removeValue(forKey: key)
    }
}

extension ContentViewModel {
    nonisolated static let whisperProgressiveRecognitionSourceLabel = "WhisperKit Progressive Draft"
    nonisolated static let whisperProgressivePlaceholderSourceLabel = "WhisperKit Progressive Silence"
    nonisolated private static let whisperMenuInitialDownloadProgress = 0.02
    nonisolated private static let whisperMenuInitialRecognitionProgress = 0.12
    nonisolated private static let whisperProgressivePlaybackCoalesceInterval: TimeInterval = 0.35
    nonisolated private static let whisperProgressiveInteractiveEditActiveWindow: TimeInterval = 1.5
    nonisolated private static let whisperSharedClipAudioCacheTTL: TimeInterval = 30
    nonisolated static let whisperSharedClipAudioCacheStore = WhisperRecognitionSharedClipAudioCacheStore.shared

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

    nonisolated static func whisperSharedClipAudioSourceKey(for mediaURL: URL) -> String {
        guard mediaURL.isFileURL else {
            return mediaURL.absoluteString
        }
        let path = mediaURL.standardizedFileURL.path
        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? -1
        let modifiedAt = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
        return [
            "file",
            path,
            "size=\(size)",
            "mtime_ms=\(Int64((modifiedAt * 1000).rounded()))"
        ].joined(separator: "|")
    }

    nonisolated static func whisperSharedClipAudioCacheKey(
        sourceKey: String,
        duration: TimeInterval,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice
    ) -> String {
        [
            "v1",
            sourceKey.isEmpty ? "unknown" : sourceKey,
            "duration_ms=\(Int64((max(0, duration) * 1000).rounded()))",
            "preprocessing=\(preprocessingMode.rawValue)"
        ].joined(separator: "|")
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
        latestWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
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
        let playheadFrameBefore = whisperProgressiveCurrentPlaybackFrame()
        let plan = Self.makeWhisperProgressiveSnapshotApplyPlan(
            packet: packet,
            sourceLabel: sourceLabel,
            currentSubtitles: subtitles,
            protectedRangesByID: whisperProgressiveProtectedRanges,
            maintainsPlaceholderTimeline: whisperProgressiveRecognitionDuration != nil
                || !whisperProgressivePlaceholderSegmentIDs.isEmpty,
            recognitionDuration: whisperProgressiveRecognitionDuration,
            fallbackDuration: videoState.duration,
            fps: videoState.normalizedFPS,
            publishesRecognizingRows: shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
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
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel,
        bypassPlaybackCoalescing: Bool = false,
        requiresLatestSnapshotMatch: Bool = false
    ) async {
        let now = ProcessInfo.processInfo.systemUptime
        if requiresLatestSnapshotMatch {
            guard isLatestWhisperProgressiveSnapshot(packet, sourceLabel: sourceLabel) else {
                logStaleWhisperProgressiveSnapshotDropped(
                    packet: packet,
                    stage: "before_background_prepare",
                    preparationElapsed: 0
                )
                return
            }
        } else {
            latestWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
        }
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
        if !bypassPlaybackCoalescing && shouldCoalesceWhisperProgressiveSnapshotDuringPlayback(packet: packet, now: now) {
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
        let playheadFrameBefore = whisperProgressiveCurrentPlaybackFrame()
        let currentSubtitles = subtitles
        let protectedRangesByID = whisperProgressiveProtectedRanges
        let maintainsPlaceholderTimeline = whisperProgressiveRecognitionDuration != nil
            || !whisperProgressivePlaceholderSegmentIDs.isEmpty
        let recognitionDuration = whisperProgressiveRecognitionDuration
        let fallbackDuration = videoState.duration
        let fps = videoState.normalizedFPS
        let publishesRecognizingRows = shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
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
                fps: fps,
                publishesRecognizingRows: publishesRecognizingRows
            )
        }.value
        var preparationElapsed = max(0, ProcessInfo.processInfo.systemUptime - preparationStarted)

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
        if !bypassPlaybackCoalescing && shouldCoalesceWhisperProgressiveSnapshotDuringPlayback(packet: packet, now: ProcessInfo.processInfo.systemUptime) {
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
                    "snapshot_prepare_elapsed_ms": .double(preparationElapsed * 1_000),
                    "coalesce_stage": .string("after_background_prepare"),
                    "status": .string("coalesced")
                ]
            )
            return
        }
        guard isLatestWhisperProgressiveSnapshot(packet, sourceLabel: sourceLabel) else {
            logStaleWhisperProgressiveSnapshotDropped(
                packet: packet,
                stage: "after_background_prepare",
                preparationElapsed: preparationElapsed
            )
            return
        }

        let finalPublishesRecognizingRows = shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
        let effectivePlan: WhisperProgressiveSnapshotApplyPlan
        if finalPublishesRecognizingRows != publishesRecognizingRows {
            let refreshStarted = ProcessInfo.processInfo.systemUptime
            effectivePlan = await Task.detached(priority: .utility) {
                Self.makeWhisperProgressiveSnapshotApplyPlan(
                    packet: packet,
                    sourceLabel: sourceLabel,
                    currentSubtitles: currentSubtitles,
                    protectedRangesByID: protectedRangesByID,
                    maintainsPlaceholderTimeline: maintainsPlaceholderTimeline,
                    recognitionDuration: recognitionDuration,
                    fallbackDuration: fallbackDuration,
                    fps: fps,
                    publishesRecognizingRows: finalPublishesRecognizingRows
                )
            }.value
            preparationElapsed += max(0, ProcessInfo.processInfo.systemUptime - refreshStarted)
            guard isLatestWhisperProgressiveSnapshot(packet, sourceLabel: sourceLabel) else {
                logStaleWhisperProgressiveSnapshotDropped(
                    packet: packet,
                    stage: "after_policy_refresh_prepare",
                    preparationElapsed: preparationElapsed
                )
                return
            }
        } else {
            effectivePlan = plan
        }

        applyWhisperProgressiveSnapshotPlan(
            effectivePlan,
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
            invalidateTimelineCachesForProgressiveSubtitlePublish()
        }
        whisperProgressivePlaceholderSegmentIDs = plan.placeholderSegmentIDs
        whisperProgressiveRecognizingSegmentIDs = plan.recognizingSegmentIDs
        let playheadFrameAtApply = whisperProgressiveCurrentPlaybackFrame()
        let preservesExistingSelection = !(isPlaying || playbackController.isPlaying)
        let selectionResolution = Self.whisperProgressiveSnapshotSelectionResolution(
            selectedBefore: preservesExistingSelection ? selectedBefore : nil,
            playheadFrame: playheadFrameAtApply,
            fps: videoState.normalizedFPS,
            plan: plan
        )
        selectedSubtitleID = selectionResolution.segmentID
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
            "recognizing_rows_hidden_for_accuracy": .int(plan.hiddenRecognizingRowCount),
            "published_recognizing_row_count": .int(plan.publishedRecognizingRowCount),
            "recognizing_rows_published": .bool(plan.publishedRecognizingRowCount > 0),
            "live_accuracy_policy": .string(plan.liveAccuracyPolicy),
            "playback_active": .bool(isPlaying || playbackController.isPlaying),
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
            "selected_before_preserved": .bool(preservesExistingSelection),
            "selected_after": .string(selectedSubtitleID?.uuidString ?? ""),
            "selected_after_source": .string(selectionResolution.source),
            "selected_after_is_gap": .bool(selectionResolution.isGap),
            "selected_after_reason": .string(selectionResolution.reason),
            "playhead_frame_before": .int(playheadFrameBefore),
            "playhead_frame_at_apply": .int(playheadFrameAtApply),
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
        refreshPlaybackProjectionAfterWhisperProgressivePublishIfNeeded(
            publishPatch: publishPatch,
            playheadFrame: playheadFrameAtApply
        )
        whisperProgressiveLastAppliedSnapshotUptime = now
    }

    nonisolated private static func whisperProgressiveSnapshotSelectionResolution(
        selectedBefore: UUID?,
        playheadFrame: Int,
        fps: Double,
        plan: WhisperProgressiveSnapshotApplyPlan
    ) -> WhisperProgressiveSnapshotSelectionResolution {
        if let selectedBefore,
           let preservedSegment = plan.merged.first(where: { $0.id == selectedBefore && !$0.isGap }) {
            return WhisperProgressiveSnapshotSelectionResolution(
                segmentID: preservedSegment.id,
                source: preservedSegment.source ?? "",
                isGap: false,
                reason: "preserved_existing"
            )
        }

        let generatedSegments = plan.merged.filter { !$0.isGap }
        guard let nearestGeneratedSegment = nearestWhisperProgressiveGeneratedSegment(
            toPlayheadFrame: playheadFrame,
            fps: fps,
            in: generatedSegments
        ) else {
            return WhisperProgressiveSnapshotSelectionResolution(
                segmentID: nil,
                source: "",
                isGap: false,
                reason: "none"
            )
        }

        return WhisperProgressiveSnapshotSelectionResolution(
            segmentID: nearestGeneratedSegment.id,
            source: nearestGeneratedSegment.source ?? "",
            isGap: false,
            reason: "nearest_generated_subtitle"
        )
    }

    nonisolated private static func nearestWhisperProgressiveGeneratedSegment(
        toPlayheadFrame playheadFrame: Int,
        fps: Double,
        in generatedSegments: [SubtitleSegment]
    ) -> SubtitleSegment? {
        guard !generatedSegments.isEmpty else { return nil }
        let targetTime = fps.isFinite && fps > 0
            ? TimeInterval(max(0, playheadFrame)) / fps
            : generatedSegments[generatedSegments.startIndex].start

        return generatedSegments.min { lhs, rhs in
            let lhsDistance = whisperProgressiveSelectionDistance(segment: lhs, targetTime: targetTime)
            let rhsDistance = whisperProgressiveSelectionDistance(segment: rhs, targetTime: targetTime)
            if lhsDistance == rhsDistance {
                return lhs.start > rhs.start
            }
            return lhsDistance < rhsDistance
        }
    }

    nonisolated private static func whisperProgressiveSelectionDistance(
        segment: SubtitleSegment,
        targetTime: TimeInterval
    ) -> TimeInterval {
        if targetTime >= segment.start && targetTime <= segment.end {
            return 0
        }
        return min(abs(segment.start - targetTime), abs(segment.end - targetTime))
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
        postSTTPlaybackTimeUpdateDeferredUntilUptime = nil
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
            "post_stt_playback_time_updates_deferred_ms": .double(0),
            "post_stt_playback_time_updates_deferred": .bool(false),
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
        false
    }

    private func shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback() -> Bool {
        isPlaying || playbackController.isPlaying
    }

    private func whisperProgressiveCurrentPlaybackFrame() -> Int {
        let state = (isPlaying || playbackController.isPlaying) ? silentVideoState : videoState
        return FrameClockSync.clampedFrame(
            state.currentFrame,
            totalFrames: max(editableTimelineTotalFrames, state.totalFrames, 1)
        )
    }

    private func refreshPlaybackProjectionAfterWhisperProgressivePublishIfNeeded(
        publishPatch: WhisperProgressiveSubtitlePublishPatch,
        playheadFrame: Int
    ) {
        guard isPlaying || playbackController.isPlaying else { return }
        let activeSubtitleChanged = syncPlaybackActiveSubtitleIfNeeded(currentFrame: playheadFrame)
        publishLivePlaybackPosition(
            silentVideoState,
            force: activeSubtitleChanged || !publishPatch.isNoop,
            reason: "whisper_progressive_snapshot_publish"
        )
        guard !publishPatch.isNoop else { return }
        logAutomation(
            "whisper_progressive_playback_live_projection_refreshed",
            fields: [
                "playhead_frame": .int(playheadFrame),
                "changed_subtitle_count": .int(publishPatch.changedCount),
                "inserted_subtitle_count": .int(publishPatch.insertedCount),
                "removed_subtitle_count": .int(publishPatch.removedCount),
                "status": .string("refreshed")
            ]
        )
    }

    func replayLatestWhisperProgressiveSnapshotForPlaybackStartIfNeeded() {
        guard timelineDragSession == nil,
              shouldReplayWhisperProgressiveSnapshotForPlaybackStart(),
              let latestWhisperProgressiveSnapshot,
              Self.whisperProgressiveSnapshotContainsVisibleRecognizingRows(latestWhisperProgressiveSnapshot.packet) else {
            return
        }
        let packet = latestWhisperProgressiveSnapshot.packet
        let sourceLabel = latestWhisperProgressiveSnapshot.sourceLabel
        logAutomation(
            "whisper_progressive_snapshot_replayed_for_playback_start",
            fields: [
                "window_sequence": .int(packet.sequence),
                "window_start": .double(packet.windowRange.start),
                "window_end": .double(packet.windowRange.end),
                "progress_fraction": .double(packet.progress.fraction),
                "status": .string("scheduled")
            ]
        )
        Task { @MainActor [weak self] in
            await self?.applyWhisperProgressiveSnapshotPreparingOffMain(
                packet,
                sourceLabel: sourceLabel,
                bypassPlaybackCoalescing: true,
                requiresLatestSnapshotMatch: true
            )
        }
    }

    private func shouldReplayWhisperProgressiveSnapshotForPlaybackStart() -> Bool {
        whisperRecognitionMenuState.isRecognitionRunning
            || whisperUserRecognitionTask != nil
            || whisperProgressiveProofTask != nil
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
            editActive: editActive,
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
        )
    }

    func releaseWhisperRecognitionRuntimeCacheIfNeeded(
        modelURL: URL?,
        memoryPressureStage: String,
        trigger: String,
        runtime: WhisperKitRecognitionRuntime? = nil
    ) async -> [String: AutomationLogValue] {
        let normalizedStage = WhisperRecognitionResourceGovernorState.normalizedMemoryPressureStage(memoryPressureStage)
        let shouldRelease = normalizedStage == "warning" || normalizedStage == "critical"
        let releaseRuntime = runtime ?? whisperRecognitionRuntime
        let released = shouldRelease
            ? await releaseRuntime.releaseCachedModelForMemoryPressure(stage: normalizedStage)
            : false
        return [
            "whisperkit_runtime_cache_release_trigger": .string(trigger),
            "whisperkit_runtime_cache_release_memory_pressure_stage": .string(normalizedStage),
            "whisperkit_runtime_cache_release_status": .string(
                released ? "released" : (shouldRelease ? "no_cached_model" : "kept")
            ),
            "whisperkit_runtime_cache_released": .bool(released),
            "whisperkit_runtime_cache_release_deleted_model_files": .bool(false),
            "whisperkit_runtime_cache_release_model_folder": .string(modelURL?.lastPathComponent ?? "")
        ]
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
        latestWhisperProgressiveSnapshot = nil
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
        latestWhisperProgressiveSnapshot = nil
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
        fps: Double,
        publishesRecognizingRows: Bool
    ) -> WhisperProgressiveSnapshotApplyPlan {
        let protectedSegments = currentSubtitles.filter { segment in
            protectedRangesByID[segment.id] != nil
        }
        let protectedRanges = Array(protectedRangesByID.values)
        let generatedSegments = subtitleSegments(
            from: packet.snapshot,
            sourceLabel: sourceLabel,
            includesRecognizingRows: publishesRecognizingRows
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
        let publishedRecognizingRowCount = publishesRecognizingRows ? recognizingDraftRowCount : 0
        let hiddenRecognizingRowCount = max(0, recognizingDraftRowCount - publishedRecognizingRowCount)
        let liveAccuracyPolicy = publishesRecognizingRows
            ? "playback_visible_recognizing_rows"
            : "stable_rows_only"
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
            publishedRecognizingRowCount: publishedRecognizingRowCount,
            hiddenRecognizingRowCount: hiddenRecognizingRowCount,
            liveAccuracyPolicy: liveAccuracyPolicy,
            placeholderGapCoverage: coverageDuration(of: placeholderSegments),
            oneLineViolationCount: oneLineViolationCount(in: generatedSegments),
            shortDurationRowCount: shortDurationRowCount(in: generatedSegments),
            longDurationRowCount: longDurationRowCount(in: generatedSegments)
        )
    }

    nonisolated private static func subtitleSegments(
        from snapshot: WhisperRecognitionDraftTimelineSnapshot,
        sourceLabel: String,
        includesRecognizingRows: Bool
    ) -> [SubtitleSegment] {
        let jobID = UUID()
        let visiblePackets = snapshot.rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .recognizing:
                    return includesRecognizingRows
                        && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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

    nonisolated private static func whisperProgressiveSnapshotContainsVisibleRecognizingRows(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket
    ) -> Bool {
        packet.snapshot.rows.contains { row in
            row.state == .recognizing &&
                !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private func isLatestWhisperProgressiveSnapshot(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String
    ) -> Bool {
        guard let latestWhisperProgressiveSnapshot else { return false }
        return latestWhisperProgressiveSnapshot.sourceLabel == sourceLabel
            && latestWhisperProgressiveSnapshot.packet == packet
    }

    private func logStaleWhisperProgressiveSnapshotDropped(
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        stage: String,
        preparationElapsed: TimeInterval
    ) {
        logAutomation(
            "whisper_progressive_snapshot_stale_dropped",
            fields: [
                "window_sequence": .int(packet.sequence),
                "window_start": .double(packet.windowRange.start),
                "window_end": .double(packet.windowRange.end),
                "is_final": .bool(packet.isFinal),
                "snapshot_prepare_elapsed_ms": .double(preparationElapsed * 1_000),
                "drop_stage": .string(stage),
                "status": .string("dropped")
            ]
        )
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
            "resource_governor_edit_active": .bool(metrics.resourceGovernorEditActive),
            "resource_governor_memory_pressure_stage": .string(metrics.resourceGovernorMemoryPressureStage)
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
            merged["resource_governor_memory_pressure_stage_during_recognition"] =
                current["resource_governor_memory_pressure_stage"] ?? .string("normal")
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
            merged["resource_governor_memory_pressure_stage_during_recognition"] =
                previous["resource_governor_memory_pressure_stage_during_recognition"] ?? .string("normal")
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
        merged["resource_governor_memory_pressure_stage_during_recognition"] =
            previous["resource_governor_memory_pressure_stage"] ?? .string("normal")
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
        guard let recognitionSource = currentWhisperMenuRecognitionSource() else {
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
            editActive: resourceGovernorEditActive,
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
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
            "media_filename": .string(recognitionSource.displayName),
            "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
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
        let vadPreflightStatus = startWhisperRecognitionWaveformVADPreflightIfNeeded(
            recognitionSource: recognitionSource,
            duration: duration
        )
        fields["vad_preflight_status"] = .string(vadPreflightStatus)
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
        latestWhisperProgressiveSnapshot = nil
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
                recognitionSource: recognitionSource,
                modelID: modelID,
                duration: duration,
                performanceProfile: performanceProfile,
                fallbackDepth: 0
            )
        }
    }

    @discardableResult
    private func startWhisperRecognitionWaveformVADPreflightIfNeeded(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        duration: TimeInterval
    ) -> String {
        let cachedRanges = Self.whisperRecognitionVADSpeechRanges(
            from: waveformSpeechRanges,
            duration: duration
        )
        if !cachedRanges.isEmpty {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("cached_ranges"),
                    "range_count": .int(cachedRanges.count),
                    "status": .string("skipped")
                ]
            )
            return "cached_ranges"
        }

        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("existing_task"),
                    "status": .string("skipped")
                ]
            )
            return "existing_task"
        }

        guard editorInterfaceSettings.waveformVADEnabled else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("disabled"),
                    "status": .string("skipped")
                ]
            )
            return "disabled"
        }

        let hasResolvedMedia = recognitionSource.playerAsset != nil
            || (
                recognitionSource.mediaURL.isFileURL
                && FileManager.default.fileExists(atPath: recognitionSource.mediaURL.path)
            )
        guard hasResolvedMedia else {
            logAutomation(
                "whisper_menu_vad_preflight_skipped",
                fields: [
                    "vad_preflight_status": .string("missing_media"),
                    "media_filename": .string(recognitionSource.displayName),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "status": .string("skipped")
                ]
            )
            return "missing_media"
        }

        startManualWaveformSpeechRegionDetection(reason: .recognitionPreflight)
        let status: String
        if case .loading = waveformSpeechRegionLoadState,
           waveformSpeechRegionSession.loadTask != nil {
            status = "started"
        } else {
            status = "unavailable"
        }
        logAutomation(
            "whisper_menu_vad_preflight_requested",
            fields: [
                "vad_preflight_status": .string(status),
                "media_filename": .string(recognitionSource.displayName),
                "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                "status": .string(status)
            ]
        )
        return status
    }

    private func currentWhisperMenuRecognitionSource() -> WhisperMenuRecognitionMediaSource? {
        if nleTimelineClips.count > 1,
           let runtimeOverrides = loadedMediaRuntimeOverrides,
           runtimeOverrides.prefersPlayerAssetWaveformReload,
           runtimeOverrides.waveformSourceID == "nle_multisource_composition",
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "\(nleTimelineClips.count) clips"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-nle://multisource-composition/current")!,
                displayName: displayName,
                recognitionMediaSource: "nle_player_asset",
                sharedAudioCacheSourceKey: [
                    "nle_multisource_composition",
                    runtimeOverrides.waveformCacheKey ?? "current"
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        if let selectedVideoURL {
            return WhisperMenuRecognitionMediaSource(
                mediaURL: selectedVideoURL,
                displayName: selectedVideoURL.lastPathComponent,
                recognitionMediaSource: "file_url",
                sharedAudioCacheSourceKey: Self.whisperSharedClipAudioSourceKey(for: selectedVideoURL),
                playerAsset: nil
            )
        }

        if let selectedPhotoLibraryVideoIdentifier,
           let asset = player?.currentItem?.asset {
            let displayName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Photos video"
                : videoState.sourceName
            return WhisperMenuRecognitionMediaSource(
                mediaURL: URL(string: "taption-photos://selected-video/current")!,
                displayName: displayName,
                recognitionMediaSource: "photo_library_player_asset",
                sharedAudioCacheSourceKey: [
                    "photo_library",
                    selectedPhotoLibraryVideoIdentifier
                ].joined(separator: "|"),
                playerAsset: asset
            )
        }

        return nil
    }

    func stopWhisperRecognition() {
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = whisperRecognitionMenuState.usesSTT2Candidate ? .queued : .off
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

    private func fallbackWhisperRecognitionModelID(
        after error: Error,
        failedModelID: WhisperRecognitionModelID,
        fallbackDepth: Int
    ) -> WhisperRecognitionModelID? {
        guard fallbackDepth == 0,
              failedModelID != .smallMultilingual,
              Self.whisperRecognitionErrorCanFallbackToSmall(error),
              whisperMenuModelIsReadyForRecognition(.smallMultilingual) || whisperMenuModelCanDownload(.smallMultilingual) else {
            return nil
        }
        return .smallMultilingual
    }

    nonisolated private static func whisperRecognitionErrorCanFallbackToSmall(_ error: Error) -> Bool {
        let message = String(describing: error).lowercased()
        return message.contains("failed to build the model execution plan")
            || message.contains("error code: -14")
            || (message.contains("coreml") && message.contains("model.mil"))
            || (message.contains("core ml") && message.contains("model.mil"))
    }

    private func fallbackWhisperRecognitionPerformanceProfile(
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval
    ) -> WhisperRecognitionPerformanceProfile {
        let resourceProfile = DeviceResourceManager.currentProfile()
        let liveProfile = WhisperRecognitionPerformanceProfile.progressiveProof(
            for: resourceProfile,
            modelID: modelID,
            duration: duration
        ).accuracyFirstLiveDraftPublishing(modelID: modelID)
        return WhisperRecognitionResourceGovernor.governedProfile(
            baseProfile: liveProfile,
            modelID: modelID,
            playbackActive: isPlaying || playbackController.isPlaying,
            editActive: timelineDragSession != nil,
            memoryPressureStage: PlaybackResourceSampler.memoryOnlySample().pressureStage
        ).profile
    }

    private func performWhisperMenuRecognition(
        recognitionSource: WhisperMenuRecognitionMediaSource,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        fallbackDepth: Int
    ) async {
        let mediaURL = recognitionSource.mediaURL
        defer { whisperUserRecognitionTask = nil }
        let stt2CandidateEnabled = whisperRecognitionMenuState.usesSTT2Candidate
        let stt2Status: WhisperRecognitionEnsembleLaneStatus = stt2CandidateEnabled ? .queued : .off
        var recognitionModelURL: URL?
        do {
            let record = try await ensureWhisperMenuModelDownloaded(modelID)
            guard let modelURL = record.localURL ?? whisperMenuModelURLsByID[modelID] else {
                throw WhisperKitRecognitionRuntimeError.unsupportedModel
            }
            recognitionModelURL = modelURL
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
            let sharedClipAudioCacheKey = Self.whisperSharedClipAudioCacheKey(
                sourceKey: recognitionSource.sharedAudioCacheSourceKey,
                duration: duration
            )
            logAutomation(
                "whisper_menu_recognition_background_lane_started",
                fields: [
                    "model_id": .string(modelID.rawValue),
                    "shared_clip_audio_cache_task_priority": .string(backgroundTaskPriorityLabel),
                    "shared_clip_audio_cache_key_length": .int(sharedClipAudioCacheKey.count),
                    "shared_clip_audio_cache_ttl_sec": .double(Self.whisperSharedClipAudioCacheTTL),
                    "resource_governor_playback_active": .bool(backgroundPlaybackActive),
                    "resource_governor_edit_active": .bool(backgroundEditActive),
                    "status": .string("started")
                ]
            )
            let sharedClipAudioTask = Task.detached(priority: backgroundTaskPriority) {
                try await Self.whisperSharedClipAudioCacheStore.acquire(key: sharedClipAudioCacheKey) {
                    try await Self.prepareWhisperRecognitionSharedClipAudioCache(
                        mediaURL: mediaURL,
                        sourceAsset: recognitionSource.playerAsset,
                        duration: duration,
                        scratchDirectory: scratchURL
                    )
                }
            }
            defer { sharedClipAudioTask.cancel() }
            let vadTask = Task { @MainActor [weak self] in
                guard let sharedClipAudioLease = try? await sharedClipAudioTask.value else {
                    return WhisperRecognitionVADWindowPlan(
                        runtimeStatus: "unavailable",
                        source: "shared_clip_audio_cache_failed",
                        vadWindowPolicy: .productionDefault,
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
                    sharedClipAudioCache: sharedClipAudioLease.cache
                ) ?? WhisperRecognitionVADWindowPlan(
                    runtimeStatus: "unavailable",
                    source: "view_model_released",
                    vadWindowPolicy: .productionDefault,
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
            let sharedClipAudioLease = try await sharedClipAudioTask.value
            defer {
                Task { @MainActor [weak self] in
                    let release = await Self.whisperSharedClipAudioCacheStore.release(
                        sharedClipAudioLease,
                        ttl: Self.whisperSharedClipAudioCacheTTL
                    )
                    self?.logAutomation(
                        "whisper_shared_clip_audio_cache_released",
                        fields: [
                            "key_length": .int(release.key.count),
                            "reference_count_after_release": .int(release.referenceCountAfterRelease),
                            "scheduled_for_removal": .bool(release.scheduledForRemoval),
                            "ttl_sec": .double(release.ttl),
                            "status": .string("ok")
                        ]
                    )
                }
            }
            let sharedClipAudioCache = sharedClipAudioLease.cache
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
                vadWindowPolicy: vadPlan.vadWindowPolicy,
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
            let checksumRefresh = await whisperMenuModelInstallChecksumForRefresh(
                modelID: modelID,
                modelURL: modelURL
            )
            let finalInstallChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
                modelID: modelID,
                modelURL: modelURL,
                checksum: checksumRefresh.checksum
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
                "model_install_checksum_source": .string(checksumRefresh.source),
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
            fields["shared_clip_audio_cache_key_length"] = .int(sharedClipAudioCacheKey.count)
            fields["shared_clip_audio_cache_hit"] = .bool(sharedClipAudioLease.cacheHit)
            fields["shared_clip_audio_cache_ref_count_after_acquire"] = .int(sharedClipAudioLease.referenceCountAfterAcquire)
            fields["shared_clip_audio_cache_ttl_sec"] = .double(Self.whisperSharedClipAudioCacheTTL)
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
            let completionMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: modelURL,
                    memoryPressureStage: completionMemoryPressureStage,
                    trigger: "recognition_completed"
                ),
                uniquingKeysWith: { _, new in new }
            )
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
                "checksum": .string(cancelInstallChecksum.checksum),
                "model_install_checksum_source": .string(cancelInstallChecksum.source),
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
            let cancellationMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: cancellationMemoryPressureStage,
                    trigger: "recognition_cancelled"
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation(
                "whisper_menu_recognition_cancelled",
                fields: fields
            )
        } catch {
            if let fallbackModelID = fallbackWhisperRecognitionModelID(
                after: error,
                failedModelID: modelID,
                fallbackDepth: fallbackDepth
            ) {
                let failedInstallChecksum = await refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(modelID: modelID)
                let removedTemporaryRows = cleanupWhisperProgressiveTemporaryRows(reason: "model_runtime_fallback")
                pendingWhisperProgressiveSnapshot = nil
                latestWhisperProgressiveSnapshot = nil
                whisperProgressiveRecognizingSegmentIDs.removeAll()
                whisperProgressivePlaceholderSegmentIDs.removeAll()
                whisperProgressiveRecognitionDuration = duration
                let fallbackStartedUptime = ProcessInfo.processInfo.systemUptime
                whisperProgressiveRecognitionStartUptime = fallbackStartedUptime
                whisperProgressivePlaceholderInstalledUptime = nil
                whisperProgressiveLastAppliedSnapshotUptime = nil
                whisperProgressiveLatestRuntimeMetricFields = [:]
                whisperProgressiveLatestVADMetricFields = [:]
                pendingSpeechAutoCaptionReplacement = nil
                let fallbackProfile = fallbackWhisperRecognitionPerformanceProfile(
                    modelID: fallbackModelID,
                    duration: duration
                )
                updateWhisperRecognitionMenuState(
                    selectedModelID: fallbackModelID,
                    phase: .recognizing,
                    progressFraction: Self.whisperMenuInitialRecognitionProgress,
                    detailText: "Auto Caption retrying with \(whisperMenuModelDisplayName(fallbackModelID))",
                    ensembleIndicators: Self.whisperMenuEnsembleIndicators(stt1: .running, stt2: stt2Status, vad: .on)
                )
                statusMessage = "Auto Caption retrying with \(whisperMenuModelDisplayName(fallbackModelID))"
                installWhisperProgressivePlaceholderTimeline(
                    duration: duration,
                    reason: "recognition_model_runtime_fallback",
                    startedUptime: fallbackStartedUptime
                )
                var fields: [String: AutomationLogValue] = [
                    "failed_model_id": .string(modelID.rawValue),
                    "fallback_model_id": .string(fallbackModelID.rawValue),
                    "checksum": .string(failedInstallChecksum.checksum),
                    "model_install_checksum_source": .string(failedInstallChecksum.source),
                    "error": .string(String(describing: error)),
                    "removed_temporary_row_count": .int(removedTemporaryRows),
                    "recognition_media_source": .string(recognitionSource.recognitionMediaSource),
                    "media_filename": .string(recognitionSource.displayName),
                    "fallback_depth": .int(fallbackDepth + 1),
                    "status": .string("retrying")
                ]
                fields.merge(Self.whisperMenuEnsembleFields(stt1: .running, stt2: stt2Status, vad: .on), uniquingKeysWith: { _, new in new })
                fields.merge(
                    Self.whisperMenuRecognitionComputeFields(workerCount: fallbackProfile.transcriptionWorkerCount),
                    uniquingKeysWith: { _, new in new }
                )
                let fallbackMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
                fields.merge(
                    await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                        modelURL: recognitionModelURL,
                        memoryPressureStage: fallbackMemoryPressureStage,
                        trigger: "recognition_model_runtime_fallback"
                    ),
                    uniquingKeysWith: { _, new in new }
                )
                logAutomation("whisper_menu_recognition_model_runtime_fallback", fields: fields)
                await performWhisperMenuRecognition(
                    recognitionSource: recognitionSource,
                    modelID: fallbackModelID,
                    duration: duration,
                    performanceProfile: fallbackProfile,
                    fallbackDepth: fallbackDepth + 1
                )
                return
            }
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
                "checksum": .string(failureInstallChecksum.checksum),
                "model_install_checksum_source": .string(failureInstallChecksum.source),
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
            let failureMemoryPressureStage = PlaybackResourceSampler.memoryOnlySample().pressureStage
            fields.merge(
                await releaseWhisperRecognitionRuntimeCacheIfNeeded(
                    modelURL: recognitionModelURL,
                    memoryPressureStage: failureMemoryPressureStage,
                    trigger: "recognition_failed"
                ),
                uniquingKeysWith: { _, new in new }
            )
            logAutomation("whisper_menu_recognition_failed", fields: fields)
        }
    }

    nonisolated static func prepareWhisperRecognitionSharedClipAudioCache(
        mediaURL: URL,
        sourceAsset: AVAsset? = nil,
        duration: TimeInterval,
        scratchDirectory: URL,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice
    ) async throws -> WhisperRecognitionSharedClipAudioCache {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let extractor = WhisperRecognitionMediaAudioExtractor()
        let maximumDuration = duration > 0 ? duration : nil
        let result: WhisperRecognitionAudioExtractionResult
        if let sourceAsset {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioAssetExtractionRequest(
                    sourceAsset: sourceAsset,
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                )
            )
        } else {
            result = try await extractor.extractAudio(
                request: WhisperRecognitionAudioExtractionRequest(
                    sourceMediaURL: mediaURL,
                    outputDirectory: scratchDirectory,
                    maximumDuration: maximumDuration,
                    startTime: 0,
                    preprocessingMode: preprocessingMode
                )
            )
        }
        return WhisperRecognitionSharedClipAudioCache(
            audioResult: result,
            elapsed: ProcessInfo.processInfo.systemUptime - startedAt
        )
    }

    nonisolated static func removeWhisperRecognitionTemporaryAudio(
        _ result: WhisperRecognitionAudioExtractionResult,
        fileManager: FileManager = .default
    ) {
        for url in result.temporaryAudioURLs where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) async -> WhisperRecognitionVADWindowPlan {
        await prepareWhisperRecognitionVADWindowPlan(
            mediaURL: mediaURL,
            duration: duration,
            sharedClipAudioCache: nil,
            vadWindowPolicy: vadWindowPolicy
        )
    }

    func prepareWhisperRecognitionVADWindowPlan(
        mediaURL: URL,
        duration: TimeInterval,
        sharedClipAudioCache: WhisperRecognitionSharedClipAudioCache? = nil,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) async -> WhisperRecognitionVADWindowPlan {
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
                sharedClipAudioCacheElapsed: 0,
                vadWindowPolicy: vadWindowPolicy
            )
            let fields = Self.whisperRecognitionVADFields(plan)
            whisperProgressiveLatestVADMetricFields = fields
            logAutomation("whisper_menu_vad_completed", fields: fields)
            return plan
        }

        if case .loading = waveformSpeechRegionLoadState,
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
                elapsedOverride: ProcessInfo.processInfo.systemUptime - startedAt,
                vadWindowPolicy: vadWindowPolicy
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
            sharedClipAudioCacheElapsed: sharedClipAudioCache?.elapsed ?? 0,
            vadWindowPolicy: vadWindowPolicy
        )
    }

    private func applyWhisperRecognitionVADResult(
        _ result: WaveformSpeechRegionLoadResult,
        source: String,
        duration: TimeInterval,
        elapsedOverride: TimeInterval? = nil,
        usesSharedClipAudioCache: Bool = false,
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionVADWindowPlan {
        let elapsed = max(0, elapsedOverride ?? (Double(result.elapsedMilliseconds) / 1000))
        if result.isCancelled {
            let plan = WhisperRecognitionVADWindowPlan(
                runtimeStatus: "cancelled",
                source: source,
                vadWindowPolicy: vadWindowPolicy,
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
            sharedClipAudioCacheElapsed: sharedClipAudioCacheElapsed,
            vadWindowPolicy: vadWindowPolicy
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
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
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
                checksumSource: WhisperRecognitionModelChecksumSource.cachedInstallInfo,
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
                checksumSource: record.checksumSource,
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

    static func reusableWhisperMenuModelInstallInfoChecksum(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        installInfo: WhisperRecognitionModelInstallInfo?
    ) -> String? {
        guard let installInfo,
              !installInfo.checksum.isEmpty else {
            return nil
        }
        let currentInstallInfo = whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: installInfo.checksum,
            installedVersion: installInfo.installedVersion,
            installedAtISO8601: installInfo.installedAtISO8601
        )
        guard installInfo == currentInstallInfo else {
            return nil
        }
        return installInfo.checksum
    }

    private func whisperMenuModelInstallChecksumForRefresh(
        modelID: WhisperRecognitionModelID,
        modelURL: URL
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        if let checksum = Self.reusableWhisperMenuModelInstallInfoChecksum(
            for: modelID,
            modelURL: modelURL,
            installInfo: whisperRecognitionMenuState.modelInstallInfosByID[modelID]
        ) {
            return WhisperMenuInstallChecksumRefreshResult(
                checksum: checksum,
                source: "cached_install_info"
            )
        }
        let checksum = await Self.whisperMenuModelArtifactChecksum(for: modelURL)
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: checksum,
            source: "artifact_digest"
        )
    }

    @discardableResult
    private func refreshWhisperMenuModelInstallInfoAfterPrepareIfAvailable(
        modelID: WhisperRecognitionModelID
    ) async -> WhisperMenuInstallChecksumRefreshResult {
        guard let modelURL = whisperMenuModelURLsByID[modelID] else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "missing_model_url")
        }
        let refresh = await whisperMenuModelInstallChecksumForRefresh(
            modelID: modelID,
            modelURL: modelURL
        )
        let appliedChecksum = refreshWhisperMenuModelInstallInfoAfterPrepare(
            modelID: modelID,
            modelURL: modelURL,
            checksum: refresh.checksum
        )
        guard !appliedChecksum.isEmpty else {
            return WhisperMenuInstallChecksumRefreshResult(checksum: "", source: "empty_checksum")
        }
        return WhisperMenuInstallChecksumRefreshResult(
            checksum: appliedChecksum,
            source: refresh.source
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
        sharedClipAudioCacheElapsed: TimeInterval = 0,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID = .productionDefault
    ) -> WhisperRecognitionVADWindowPlan {
        let coverage = speechRanges.reduce(0) { total, range in
            total + max(0, range.end - range.start)
        }
        return WhisperRecognitionVADWindowPlan(
            runtimeStatus: speechRanges.isEmpty ? "empty" : "complete",
            source: source,
            vadWindowPolicy: vadWindowPolicy,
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

    static func whisperRecognitionDisabledVADWindowPlan(
        duration: TimeInterval
    ) -> WhisperRecognitionVADWindowPlan {
        WhisperRecognitionVADWindowPlan(
            runtimeStatus: "disabled",
            source: "proof_policy_disabled",
            vadWindowPolicy: .disabled,
            speechRanges: [],
            rawRangeCount: 0,
            rangeCount: 0,
            coverage: 0,
            duration: max(0, duration),
            elapsed: 0,
            detectorLabel: "",
            detectorSource: "",
            usesSharedClipAudioCache: false,
            sharedClipAudioCacheElapsed: 0
        )
    }

    static func whisperRecognitionVADFields(
        _ plan: WhisperRecognitionVADWindowPlan
    ) -> [String: AutomationLogValue] {
        [
            "vad_runtime_status": .string(plan.runtimeStatus),
            "vad_source": .string(plan.source),
            "vad_window_policy": .string(plan.vadWindowPolicy.rawValue),
            "vad_policy": .string(plan.vadWindowPolicy.rawValue),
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
}
