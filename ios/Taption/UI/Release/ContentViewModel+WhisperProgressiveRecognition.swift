@preconcurrency import AVFoundation
import Foundation
import TaptionSpeechRuntimeKit
import UIKit

nonisolated struct WhisperMenuRecognitionMediaSource: @unchecked Sendable {
    let mediaURL: URL
    let displayName: String
    let recognitionMediaSource: String
    let sharedAudioCacheSourceKey: String
    let playerAsset: AVAsset?
}

nonisolated private struct WhisperProgressiveSnapshotApplyPlan: Sendable {
    let merged: [SubtitleSegment]
    let generatedSegments: [SubtitleSegment]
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
    let cutBoundaryMagnetEnabled: Bool
    let cutBoundarySnappedEdgeCount: Int
    let dlFinalTimingMetrics: SubtitleDLFinalTimingMetrics
    let speechTimelineAnalysis: SpeechTimelineAnalysis?
}

nonisolated private struct WhisperProgressiveGeneratedSegmentDiagnosticStats: Sendable {
    var oneLineViolationCount = 0
    var shortDurationRowCount = 0
    var longDurationRowCount = 0
}

nonisolated private struct WhisperProgressiveSnapshotRowStats: Sendable {
    let recognizingRowIDs: Set<UUID>
    let stableDraftRowCount: Int
    let recognizingDraftRowCount: Int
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

nonisolated struct WhisperMenuInstallChecksumRefreshResult: Sendable {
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
    let failureCategory: String?
    let provenance: SpeechAnalysisProvenance?
    let usesSharedClipAudioCache: Bool
    let sharedClipAudioCacheElapsed: TimeInterval

    init(
        runtimeStatus: String,
        source: String,
        vadWindowPolicy: WhisperRecognitionVADWindowPolicyID,
        speechRanges: [RecognitionTimeRange],
        rawRangeCount: Int,
        rangeCount: Int,
        coverage: TimeInterval,
        duration: TimeInterval,
        elapsed: TimeInterval,
        detectorLabel: String,
        detectorSource: String,
        failureCategory: String? = nil,
        provenance: SpeechAnalysisProvenance? = nil,
        usesSharedClipAudioCache: Bool,
        sharedClipAudioCacheElapsed: TimeInterval
    ) {
        self.runtimeStatus = runtimeStatus
        self.source = source
        self.vadWindowPolicy = vadWindowPolicy
        self.speechRanges = speechRanges
        self.rawRangeCount = rawRangeCount
        self.rangeCount = rangeCount
        self.coverage = coverage
        self.duration = duration
        self.elapsed = elapsed
        self.detectorLabel = detectorLabel
        self.detectorSource = detectorSource
        self.failureCategory = failureCategory
        self.provenance = provenance
        self.usesSharedClipAudioCache = usesSharedClipAudioCache
        self.sharedClipAudioCacheElapsed = sharedClipAudioCacheElapsed
    }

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
    let key: String
    let cache: WhisperRecognitionSharedClipAudioCache
    let cacheHit: Bool
    let referenceCountAfterAcquire: Int
    fileprivate let entryID: UUID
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
        let id: UUID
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
        validate: @escaping @Sendable (WhisperRecognitionSharedClipAudioCache) async -> Bool = { _ in true },
        create: @escaping @Sendable () async throws -> WhisperRecognitionSharedClipAudioCache
    ) async throws -> WhisperRecognitionSharedClipAudioCacheLease {
        let resolvedKey = key.isEmpty ? "unknown" : key
        if let lease = await cachedLease(key: resolvedKey, validate: validate) {
            return lease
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
            if let lease = await cachedLease(key: resolvedKey, validate: validate) {
                return lease
            }
            let entryID = UUID()
            entries[resolvedKey] = Entry(
                id: entryID,
                cache: cache,
                referenceCount: 1,
                generation: 0,
                cleanupTask: nil
            )
            return WhisperRecognitionSharedClipAudioCacheLease(
                key: resolvedKey,
                cache: cache,
                cacheHit: false,
                referenceCountAfterAcquire: 1,
                entryID: entryID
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
        guard var entry = entries[lease.key], entry.id == lease.entryID else {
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

    private func cachedLease(
        key: String,
        validate: @escaping @Sendable (WhisperRecognitionSharedClipAudioCache) async -> Bool
    ) async -> WhisperRecognitionSharedClipAudioCacheLease? {
        while let snapshot = entries[key] {
            let isValid = await validate(snapshot.cache)
            guard let current = entries[key] else { continue }
            guard current.id == snapshot.id else { continue }
            if !isValid {
                current.cleanupTask?.cancel()
                entries.removeValue(forKey: key)
                ContentViewModel.removeWhisperRecognitionTemporaryAudio(
                    current.cache.audioResult
                )
                continue
            }

            guard var entry = entries[key] else { continue }
            entry.cleanupTask?.cancel()
            entry.cleanupTask = nil
            entry.referenceCount += 1
            entries[key] = entry
            return WhisperRecognitionSharedClipAudioCacheLease(
                key: key,
                cache: entry.cache,
                cacheHit: true,
                referenceCountAfterAcquire: entry.referenceCount,
                entryID: entry.id
            )
        }
        return nil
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
    nonisolated static let whisperMenuInitialDownloadProgress = 0.02
    nonisolated static let whisperMenuInitialRecognitionProgress = 0.12
    nonisolated static let whisperMenuPreparationProgressCeiling = 0.28
    nonisolated static let whisperMenuRecognitionPendingPostpassProgressCeiling = 0.96
    nonisolated private static let whisperProgressivePlaybackCoalesceInterval: TimeInterval = 0.35
    nonisolated private static let whisperProgressiveInteractiveEditActiveWindow: TimeInterval = 1.5
    nonisolated static let whisperSharedClipAudioCacheTTL: TimeInterval = 30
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
        videoDuration.isFinite && videoDuration > 0 ? videoDuration : max(1, proofClipLimit)
    }

    nonisolated static func nextWhisperMenuDownloadDisplayProgress(current: Double) -> Double {
        let clampedCurrent = min(max(current, whisperMenuInitialDownloadProgress), 0.985)
        if clampedCurrent < 0.84 {
            return min(0.84, clampedCurrent + 0.045)
        }
        return min(0.985, clampedCurrent + max(0.002, (0.985 - clampedCurrent) * 0.12))
    }

    /// Small, bounded display-only creep while model/audio/VAD preparation has
    /// no real packet progress to publish yet. It wakes only a handful of times
    /// and never claims more than 28%; the 22% presentation floor otherwise
    /// hides all preparation motion. Packet progress remains authoritative.
    nonisolated static func nextWhisperMenuPreparationDisplayProgress(current: Double) -> Double {
        let clampedCurrent = min(
            max(current, whisperMenuInitialRecognitionProgress),
            whisperMenuPreparationProgressCeiling
        )
        return min(whisperMenuPreparationProgressCeiling, clampedCurrent + 0.06)
    }

    /// Download progress belongs to the download phase. When that phase hands
    /// off to recognition, begin the recognition scale at its normal starting
    /// point; otherwise retain progress already published for this request.
    nonisolated static func whisperMenuRecognitionProgressAfterModelPreparation(
        previousPhase: WhisperRecognitionMenuPhase,
        currentProgress: Double
    ) -> Double {
        guard previousPhase != .downloading else {
            return whisperMenuInitialRecognitionProgress
        }
        let safeCurrent = currentProgress.isFinite ? min(1, max(0, currentProgress)) : 0
        return max(whisperMenuInitialRecognitionProgress, safeCurrent)
    }

    /// Keep the published value monotonic within one recognition request.
    /// The owner resets progress to the initial value before opening STT1 and
    /// captures `stt2Pending` for that request, so the current value is below
    /// the postpass ceiling whenever that ceiling applies.
    nonisolated static func whisperMenuRecognitionDisplayProgress(
        reported: Double,
        current: Double,
        stt2Pending: Bool = false
    ) -> Double {
        let ceiling = stt2Pending
            ? whisperMenuRecognitionPendingPostpassProgressCeiling
            : 1
        let safeCurrent = current.isFinite ? min(1, max(0, current)) : 0
        let safeReported = reported.isFinite ? min(1, max(0, reported)) : safeCurrent
        return min(ceiling, max(safeReported, safeCurrent))
    }

    nonisolated static func whisperSTT2PreparationCacheClearTarget(
        primaryModelURL: URL,
        secondaryModelURL: URL?
    ) -> URL? {
        guard let secondaryModelURL else { return nil }
        let primaryPath = primaryModelURL.standardizedFileURL.path
        let secondaryURL = secondaryModelURL.standardizedFileURL
        guard secondaryURL.path != primaryPath else { return nil }
        return secondaryURL
    }

    nonisolated static func whisperMenuDownloadDisplayStage(_ progress: Double) -> String {
        progress >= 0.9 ? "Finalizing" : "Downloading"
    }

    func applyWhisperProgressiveSnapshot(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel
    ) {
        latestWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
        if let dragSession = timelineDragSession {
            let replacedPending = pendingWhisperProgressiveSnapshot != nil
            pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
            statusMessage = AppUIStrings.autoCaptionWaitingForEditMessage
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
        if shouldCoalesceWhisperProgressiveSnapshotDuringPlayback() {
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
        let canonicalFPS = videoState.normalizedFPS
        let plan = Self.makeWhisperProgressiveSnapshotApplyPlan(
            packet: packet,
            sourceLabel: sourceLabel,
            currentSubtitles: subtitles,
            protectedRangesByID: whisperProgressiveProtectedRanges,
            maintainsPlaceholderTimeline: whisperProgressiveRecognitionDuration != nil
                || !whisperProgressivePlaceholderSegmentIDs.isEmpty,
            recognitionDuration: whisperProgressiveRecognitionDuration,
            fallbackDuration: videoState.duration,
            fps: canonicalFPS,
            totalFrames: videoState.totalFrames,
            sourceFrameMaps: Self.speechTimelineSourceFrameMaps(
                from: nleTimelineClips,
                canonicalFPS: canonicalFPS
            ),
            speechAnalysisProvenances: SpeechAnalysisProvenance.normalized(
                packet.speechAnalysisProvenances
            ),
            cutCandidates: timelineMagneticCutBoundaryCandidates(),
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep,
            appliesCutBoundaryMagnet: appliesAutoCaptionCutBoundaryMagnetNow,
            publishesRecognizingRows: shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
        )
        applyWhisperProgressiveSnapshotPlan(
            plan,
            packet: packet,
            selectedBefore: selectedBefore,
            playheadFrameBefore: playheadFrameBefore,
            preparationElapsed: 0,
            applyMode: "inline_main_actor"
        )
    }

    func applyWhisperProgressiveSnapshotPreparingOffMain(
        _ packet: WhisperRecognitionProgressiveSnapshotPacket,
        sourceLabel: String = ContentViewModel.whisperProgressiveRecognitionSourceLabel,
        bypassPlaybackCoalescing: Bool = false,
        requiresLatestSnapshotMatch: Bool = false,
        recognitionRequestID: UUID? = nil
    ) async {
        guard recognitionRequestID.map(isCurrentWhisperRecognitionRequest) ?? true else {
            return
        }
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
            statusMessage = AppUIStrings.autoCaptionWaitingForEditMessage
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
        if !bypassPlaybackCoalescing && shouldCoalesceWhisperProgressiveSnapshotDuringPlayback() {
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

        var preparationAttempt = 0
        while true {
            preparationAttempt += 1
            let sourceRevisionAtPrepare = subtitleSourceRevision
            let selectedBefore = selectedSubtitleID
            let playheadFrameBefore = whisperProgressiveCurrentPlaybackFrame()
            let currentSubtitles = subtitles
            let protectedRangesByID = whisperProgressiveProtectedRanges
            let maintainsPlaceholderTimeline = whisperProgressiveRecognitionDuration != nil
                || !whisperProgressivePlaceholderSegmentIDs.isEmpty
            let recognitionDuration = whisperProgressiveRecognitionDuration
            let fallbackDuration = videoState.duration
            let fps = videoState.normalizedFPS
            let totalFrames = videoState.totalFrames
            let sourceFrameMaps = Self.speechTimelineSourceFrameMaps(
                from: nleTimelineClips,
                canonicalFPS: fps
            )
            let analysisProvenances = SpeechAnalysisProvenance.normalized(
                packet.speechAnalysisProvenances
            )
            let cutCandidates = timelineMagneticCutBoundaryCandidates()
            let magnetSnappingStrengthStep = editorInterfaceSettings
                .magnetSnappingStrengthStep
            let appliesCutBoundaryMagnet = appliesAutoCaptionCutBoundaryMagnetNow
            let publishesRecognizingRows =
                shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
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
                    totalFrames: totalFrames,
                    sourceFrameMaps: sourceFrameMaps,
                    speechAnalysisProvenances: analysisProvenances,
                    cutCandidates: cutCandidates,
                    magnetSnappingStrengthStep: magnetSnappingStrengthStep,
                    appliesCutBoundaryMagnet: appliesCutBoundaryMagnet,
                    publishesRecognizingRows: publishesRecognizingRows
                )
            }.value
            guard recognitionRequestID.map(isCurrentWhisperRecognitionRequest) ?? true else {
                return
            }
            let preparationElapsed = max(
                0,
                ProcessInfo.processInfo.systemUptime - preparationStarted
            )

            guard timelineDragSession == nil else {
                let replacedPending = pendingWhisperProgressiveSnapshot != nil
                pendingWhisperProgressiveSnapshot = (packet: packet, sourceLabel: sourceLabel)
                statusMessage = AppUIStrings.autoCaptionWaitingForEditMessage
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
            if !bypassPlaybackCoalescing
                && shouldCoalesceWhisperProgressiveSnapshotDuringPlayback() {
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
                        "coalesce_interval_sec": .double(
                            whisperProgressivePlaybackCoalesceInterval(for: packet)
                        ),
                        "snapshot_prepare_elapsed_ms": .double(
                            preparationElapsed * 1_000
                        ),
                        "coalesce_stage": .string("after_background_prepare"),
                        "status": .string("coalesced")
                    ]
                )
                return
            }
            guard isLatestWhisperProgressiveSnapshot(
                packet,
                sourceLabel: sourceLabel
            ) else {
                logStaleWhisperProgressiveSnapshotDropped(
                    packet: packet,
                    stage: "after_background_prepare",
                    preparationElapsed: preparationElapsed
                )
                return
            }

            let foregroundEditChangedSource =
                sourceRevisionAtPrepare != subtitleSourceRevision
            let presentationPolicyChanged = publishesRecognizingRows
                != shouldPublishWhisperProgressiveRecognizingRowsDuringPlayback()
            if foregroundEditChangedSource || presentationPolicyChanged {
                logAutomation(
                    "whisper_progressive_snapshot_prepare_retried",
                    fields: [
                        "window_sequence": .int(packet.sequence),
                        "preparation_attempt": .int(preparationAttempt),
                        "source_revision_at_prepare": .int(sourceRevisionAtPrepare),
                        "source_revision_current": .int(subtitleSourceRevision),
                        "foreground_edit_changed_source": .bool(
                            foregroundEditChangedSource
                        ),
                        "presentation_policy_changed": .bool(
                            presentationPolicyChanged
                        ),
                        "status": .string("rebasing")
                    ]
                )
                continue
            }

            applyWhisperProgressiveSnapshotPlan(
                plan,
                packet: packet,
                selectedBefore: selectedBefore,
                playheadFrameBefore: playheadFrameBefore,
                preparationElapsed: preparationElapsed,
                applyMode: preparationAttempt == 1
                    ? "detached_worker"
                    : "detached_worker_rebased"
            )
            return
        }
    }

    private func applyWhisperProgressiveSnapshotPlan(
        _ plan: WhisperProgressiveSnapshotApplyPlan,
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        selectedBefore: UUID?,
        playheadFrameBefore: Int,
        preparationElapsed: TimeInterval,
        applyMode: String
    ) {
        let publishStarted = ProcessInfo.processInfo.systemUptime
        // Materialized during the same pre-publish plan that ran learned timing,
        // model/50:50 VAD-gap midpoint resolution, and the final cut magnet. Installing
        // this plain project state first prevents a later timing pass.
        if packet.isFinal {
            let timelineProvenances = plan.speechTimelineAnalysis?
                .provenanceTable.map(\.provenance) ?? []
            transcriptStore.replace(
                analysis: plan.speechTimelineAnalysis,
                provenances: packet.speechAnalysisProvenances + timelineProvenances
            )
        }
        let publishPatch = Self.makeWhisperProgressiveSubtitlePublishPatch(
            current: subtitles,
            planned: plan.merged
        )
        if !publishPatch.isNoop {
            subtitles = publishPatch.subtitles
            invalidateTimelineCachesForProgressiveSubtitlePublish()
        }
        // R5 — accumulate low-confidence recognized rows from this snapshot and
        // prune to the rows currently present, for the editor review highlight.
        whisperLowConfidenceSegmentIDs = SubtitleConfidenceHighlightPolicy
            .updating(whisperLowConfidenceSegmentIDs, withRows: packet.snapshot.rows)
            .intersection(Set(subtitles.map(\.id)))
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
            "auto_caption_timing_pipeline": .string(
                "vad>whisper_vad>language_packaging>learned_timing>boundary_model_or_midpoint_50_50>cut_exact>publish"
            ),
            "cut_boundary_magnet_enabled": .bool(plan.cutBoundaryMagnetEnabled),
            "cut_boundary_snapped_edge_count": .int(plan.cutBoundarySnappedEdgeCount),
            "cut_boundary_edge_alignment_policy": .string("generated_rows_exact_cut_only"),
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
        if let analysis = plan.speechTimelineAnalysis {
            fields["speech_timeline_word_count"] = .int(analysis.wordCount)
            fields["speech_timeline_grapheme_count"] = .int(analysis.graphemeCount)
            fields["speech_timeline_silence_count"] = .int(analysis.silenceCount)
            fields["speech_timeline_unknown_count"] = .int(analysis.unknownCount)
            fields["speech_timeline_cue_count"] = .int(analysis.subtitleCues.count)
            fields["speech_timeline_vad_status"] = .string(analysis.vadStatus)
        }
        for (index, provenance) in packet.speechAnalysisProvenances.enumerated() {
            fields.merge(
                provenance.automationFields(prefix: "speech_analysis_\(index)"),
                uniquingKeysWith: { _, new in new }
            )
        }
        fields.merge(
            plan.dlFinalTimingMetrics.automationFields,
            uniquingKeysWith: { _, new in new }
        )
        logAutomation("whisper_progressive_review_snapshot", fields: fields)
        recordWhisperWindowAccuracyProbe(packet: packet, merged: plan.merged)
        refreshPlaybackProjectionAfterWhisperProgressivePublishIfNeeded(
            publishPatch: publishPatch,
            playheadFrame: playheadFrameAtApply
        )
        if packet.isFinal {
            SubtitleProofreadingScanCoordinator.shared.scan(
                SubtitleProofreadingScanSnapshot(
                    sourceName: videoState.sourceName,
                    sourceRevision: subtitleSourceRevision,
                    cues: plan.generatedSegments
                        .filter { !$0.isGap }
                        .map {
                            SubtitleProofreadingScanCue(
                                segmentID: $0.id,
                                text: $0.text
                            )
                        }
                )
            )
        } else {
            SubtitleProofreadingScanCoordinator.shared.cancelAndClear()
        }
    }

    /// Emits the per-window `stt_window_accuracy_probe` record for the Whisper
    /// path. One record per published window, never per frame — the counting is
    /// linear in this window's cue count and the record itself is encoded and
    /// written off this thread by `AutomationLogger`.
    ///
    /// `producedCues` are the rows the recognizer generated for this window;
    /// `mergedCues` are the rows that actually reached the canonical timeline.
    /// The difference is what the publish stage discarded, which is the number
    /// the boundary-defect diagnosis needs.
    private func recordWhisperWindowAccuracyProbe(
        packet: WhisperRecognitionProgressiveSnapshotPacket,
        merged: [SubtitleSegment]
    ) {
        let windowIndex = max(0, packet.sequence - 1)
        let probe = STTWindowAccuracyProbe.shared
        // Measured, not assumed: `WhisperRecognitionProgressivePlanner` emits
        // abutting windows today (each window starts where the previous ended),
        // so this normally reports 0. If the planner ever gains a real overlap
        // band the probe reports it without another code change.
        let previousWindowEnd = probe.previousWindowEnd(
            jobID: packet.jobID,
            before: windowIndex
        )
        let overlapSeconds = previousWindowEnd.map {
            max(0, $0 - packet.windowRange.start)
        } ?? 0
        let window = STTWindowAccuracyProbeWindow(
            index: windowIndex,
            start: packet.windowRange.start,
            end: packet.windowRange.end,
            overlapSeconds: overlapSeconds
        )
        var producedCues: [STTWindowAccuracyProbeCue] = []
        var confidenceByRowID: [UUID: Double] = [:]
        for row in packet.snapshot.rows {
            if let confidence = row.confidence {
                confidenceByRowID[row.id] = confidence
            }
            guard row.start < window.end, window.start < row.end else { continue }
            producedCues.append(
                STTWindowAccuracyProbeCue(
                    start: row.start,
                    end: row.end,
                    text: row.text,
                    confidence: row.confidence
                )
            )
        }
        let mergedCues = merged
            .filter { !$0.isGap && $0.start < window.end && window.start < $0.end }
            .map { segment in
                STTWindowAccuracyProbeCue(
                    start: segment.start,
                    end: segment.end,
                    text: segment.text,
                    confidence: confidenceByRowID[segment.id]
                )
            }
        // The Apple SpeechTranscriber run publishes through this same
        // progressive path as one whole-file window, so the engine label cannot
        // be hard-coded. It was, which is why the 2026-07-28 device log contains
        // an `engine: whisper` record for `model_id: apple_speech_transcriber`
        // (job B1F54FC4). Apple also does its own internal long-form
        // segmentation, so that single window is an analysis bucket, never a
        // decode boundary.
        let selectedModelID = whisperRecognitionMenuState.selectedModelID
        let isAppleEngine = selectedModelID == .appleSpeechTranscriber
        let probeModelID: String
        if !isAppleEngine, selectedModelID.isOptionalEngine, packet.plannedWindowCount > 0,
           let fallbackModelID = SpeechRecognitionInstalledModelResolution.onDeviceExecutionModelID(
               order: whisperRecognitionMenuState.modelSelectionOrder,
               installedModelIDs: whisperRecognitionMenuState.installedModelIDs,
               appleSpeechEnabled: AppleSpeechTranscriberModelAvailability.isEnabledOnCurrentDevice
           ) {
            probeModelID = fallbackModelID.rawValue
        } else {
            probeModelID = selectedModelID.rawValue
        }
        probe.record(
            jobID: packet.jobID,
            engine: isAppleEngine ? .apple : .whisper,
            modelID: probeModelID,
            windowStrategy: packet.windowStrategyID.rawValue,
            windowSource: isAppleEngine ? .measurementGrid : .engineWindow,
            windowDurationSeconds: packet.effectiveWindowDuration,
            vadWindowPolicy: packet.vadWindowPolicy.rawValue,
            plannedWindowCount: packet.plannedWindowCount,
            window: window,
            producedCues: producedCues,
            mergedCues: mergedCues,
            mediaDurationSeconds: whisperProgressiveRecognitionDuration ?? videoState.duration,
            decodeContext: STTWindowAccuracyProbeDecodeContext(
                decodeWindowSeconds: packet.runtimeMetrics?.decodeWindowDuration ?? 0,
                decodeOverlapSeconds: packet.runtimeMetrics?.decodeOverlapDuration ?? 0,
                decodeWindowIndex: max(0, (packet.runtimeMetrics?.decodeWindowSequence ?? 0) - 1),
                promptContextCharacterCount: packet.runtimeMetrics?.promptContextCharacterCount ?? 0,
                promptTokenCount: packet.runtimeMetrics?.promptTokenCount ?? 0
            )
        )
        // Retained window state is released by the recognition executor, not
        // here: the R2 silence-hallucination post-pass runs after the final
        // packet and needs those windows to amend its records.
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
            ? FrameTimeQuantizer.time(for: playheadFrame, fps: fps)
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
    func prewarmWhisperPostRecognitionPlaybackTimelineCache(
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
            "post_stt_playback_render_clock_throttled": .bool(false),
            "post_stt_playback_render_clock_display_fps": .int(
                PlaybackRefreshClock.supportedDisplayFPS()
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

    private func shouldCoalesceWhisperProgressiveSnapshotDuringPlayback() -> Bool {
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

    func whisperRecognitionResourceGovernorState() -> WhisperRecognitionResourceGovernorState {
        let editActive = timelineDragSession != nil || whisperProgressiveInteractiveEditIsActive()
        let adaptiveGovernor = AdaptiveResourceGovernor.shared
        let effectiveSignals = adaptiveGovernor.currentEffectiveSignals
        return WhisperRecognitionResourceGovernorState(
            playbackActive: isPlaying || playbackController.isPlaying,
            editActive: editActive,
            interactionActive: BackgroundAnalysisInteractionGate.shared.isInteractionActive,
            thermalState: effectiveSignals.thermalState,
            lowPowerModeEnabled: effectiveSignals.lowPowerModeEnabled,
            memoryPressureStage: effectiveSignals.memoryPressureStage,
            prefersMaximumPerformance: whisperUserRecognitionTask != nil
                && cutBoundaryDetectionTask != nil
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
        whisperProgressiveRecognitionDuration = max(
            1 / videoState.normalizedFPS,
            duration.isFinite ? duration : 0
        )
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

    func syncWhisperProgressiveProtectedRanges(afterUserEditFrom before: [SubtitleSegment]) {
        guard !subtitles.isEmpty else {
            whisperProgressiveProtectedRanges.removeAll()
            whisperProgressiveRecognizingSegmentIDs.removeAll()
            return
        }
        let hasProgressiveRows = before.contains {
            $0.source == Self.whisperProgressiveRecognitionSourceLabel
        } || subtitles.contains {
            $0.source == Self.whisperProgressiveRecognitionSourceLabel
        }
        guard hasProgressiveRows
                || latestWhisperProgressiveSnapshot != nil
                || !whisperProgressiveProtectedRanges.isEmpty
                || !whisperProgressiveRecognizingSegmentIDs.isEmpty
        else {
            return
        }

        var beforeByID: [UUID: SubtitleSegment] = [:]
        beforeByID.reserveCapacity(before.count)
        for segment in before {
            beforeByID[segment.id] = segment
        }
        var latestDraftRangesByID: [UUID: RecognitionTimeRange] = [:]
        if let latestSnapshot = latestWhisperProgressiveSnapshot?.packet.snapshot {
            latestDraftRangesByID.reserveCapacity(latestSnapshot.rows.count)
            for row in latestSnapshot.rows {
                latestDraftRangesByID[row.id] = RecognitionTimeRange(
                    start: row.start,
                    end: row.end
                )
            }
        }

        let currentIDs = Set(subtitles.map(\.id))
        whisperProgressiveProtectedRanges = whisperProgressiveProtectedRanges.filter { currentIDs.contains($0.key) }
        whisperProgressiveRecognizingSegmentIDs = whisperProgressiveRecognizingSegmentIDs.intersection(currentIDs)

        for segment in subtitles where segment.source == Self.whisperProgressiveRecognitionSourceLabel {
            if let previous = beforeByID[segment.id] {
                guard Self.didUserEditWhisperProgressiveSegment(previous, segment) else { continue }
                let timingChanged =
                    abs(previous.start - segment.start) > 0.000_001
                    || abs(previous.end - segment.end) > 0.000_001
                let protectedRange = timingChanged
                    ? RecognitionTimeRange(start: segment.start, end: segment.end)
                    : latestDraftRangesByID[segment.id]
                protectWhisperProgressiveSegment(
                    segment,
                    range: protectedRange,
                    reason: "changed"
                )
            } else {
                let sourceRange = latestDraftRangesByID.values.first { range in
                    range.start <= segment.start + 0.000_001
                        && range.end > segment.start
                }
                let protectedRange = sourceRange.map { range in
                    RecognitionTimeRange(
                        start: segment.start,
                        end: max(segment.end, range.end)
                    )
                }
                protectWhisperProgressiveSegment(
                    segment,
                    range: protectedRange,
                    reason: "derived"
                )
            }
        }
    }

    /// Bounded edit fast path. When no recognition draft/protection state is
    /// active, only the replaced rows can introduce or mutate a progressive
    /// caption, so ordinary local edits avoid two full-document scans.
    func syncWhisperProgressiveProtectedRanges(
        afterUserEditFrom before: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>
    ) {
        if latestWhisperProgressiveSnapshot == nil,
           whisperProgressiveProtectedRanges.isEmpty,
           whisperProgressiveRecognizingSegmentIDs.isEmpty {
            let boundedBefore = beforeRange.clamped(to: before.indices)
            let boundedAfter = afterRange.clamped(to: subtitles.indices)
            let touchesProgressiveRow =
                before[boundedBefore].contains {
                    $0.source == Self.whisperProgressiveRecognitionSourceLabel
                }
                || subtitles[boundedAfter].contains {
                    $0.source == Self.whisperProgressiveRecognitionSourceLabel
                }
            guard touchesProgressiveRow else { return }
        }
        syncWhisperProgressiveProtectedRanges(afterUserEditFrom: before)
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
        totalFrames: Int,
        sourceFrameMaps: [SpeechTimelineSourceFrameMap],
        speechAnalysisProvenances: [SpeechAnalysisProvenance],
        cutCandidates: TimelineCutBoundaryCandidateStore,
        magnetSnappingStrengthStep: Int,
        appliesCutBoundaryMagnet: Bool,
        publishesRecognizingRows: Bool
    ) -> WhisperProgressiveSnapshotApplyPlan {
        let protectedSegments = currentSubtitles.filter { segment in
            protectedRangesByID[segment.id] != nil
        }
        let protectedRanges = protectedRangesByID.values.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
        let rowStats = whisperProgressiveSnapshotRowStats(packet.snapshot)
        let generatedSegments = subtitleSegments(
            from: packet.snapshot,
            sourceLabel: sourceLabel,
            includesRecognizingRows: publishesRecognizingRows,
            fps: fps
        )
        let cutSnapThresholdFrames = whisperProgressiveCutBoundarySnapThresholdFrames(
            fps: fps
        )
        // STT1's decoder-final packet is deliberately republished as
        // non-final while an optional STT2 pass runs. Resolve its authoritative
        // VAD boundary immediately so the visible timeline does not sit at the
        // old 0:100 edge during that wait. Learned duration/CPS timing, exact
        // cuts and Transcript persistence remain final-publication-only.
        let resolvesCompletedRecognitionBoundaries = packet.isFinal || packet.progress.isComplete
        let finalTiming = resolvesCompletedRecognitionBoundaries
            ? SubtitleAutoCaptionFinalTimingPipeline.finalized(
                generatedSegments,
                profile: packet.isFinal ? packet.dlTimingProfile : nil,
                boundaryDLDecisions: packet.boundaryDLDecisions,
                runsBundledBoundaryModel: packet.dlTimingProfile != nil,
                framesPerSecond: fps,
                exactCutFrames: packet.isFinal && appliesCutBoundaryMagnet
                    ? Set(cutCandidates.subtitleAutoSnapFrames)
                    : [],
                cutSnapThresholdFrames: cutSnapThresholdFrames,
                vadSpeechRanges: packet.vadSpeechRanges,
                vadAnalysisStatus: packet.vadAnalysisStatus,
                totalFrames: totalFrames,
                protectedSegments: protectedSegments
            )
            : SubtitleAutoCaptionFinalTimingResult(
                segments: generatedSegments,
                metrics: SubtitleDLFinalTimingMetrics(),
                cutSnappedEdgeCountsByID: [:],
                boundaryDecisions: [],
                boundaryProvenances: []
            )
        let unprotectedSegments = finalTiming.segments
            .filter { segment in
                guard protectedRangesByID[segment.id] == nil else { return false }
                return !protectedRangesOverlap(segment, protectedRanges)
            }
        let editedIDs = Set(packet.snapshot.rows.lazy.filter { $0.state == .userEdited }.map(\.id))
        let visibleGeneratedSegments = SubtitleDocumentDeduplicationPolicy.publishableCaptions(
            unprotectedSegments, fps: FrameClockSync.normalizeFPS(fps), editedIDs: editedIDs
        )
        let cutBoundarySnappedEdgeCount = visibleGeneratedSegments.reduce(0) { partialResult, segment in
            partialResult + (finalTiming.cutSnappedEdgeCountsByID[segment.id] ?? 0)
        }
        let stableDraftRowCount = rowStats.stableDraftRowCount
        let recognizingDraftRowCount = rowStats.recognizingDraftRowCount
        let publishedRecognizingRowCount = publishesRecognizingRows ? recognizingDraftRowCount : 0
        let hiddenRecognizingRowCount = max(0, recognizingDraftRowCount - publishedRecognizingRowCount)
        let liveAccuracyPolicy = publishesRecognizingRows
            ? "playback_visible_recognizing_rows"
            : "stable_rows_only"
        let recognizedSegments = (visibleGeneratedSegments + protectedSegments).sorted { lhs, rhs in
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
        let recognizingSegmentIDs = rowStats.recognizingRowIDs
            .intersection(currentIDs)
            .subtracting(Set(protectedRangesByID.keys))
        let diagnosticStats = whisperProgressiveGeneratedSegmentDiagnosticStats(visibleGeneratedSegments)
        let speechTimelineAnalysis = packet.isFinal
            ? SpeechTimelineAnalysisBuilder.make(
                recognitionJobID: packet.jobID,
                wordTimings: packet.snapshot.wordTimings,
                vadSpeechRanges: packet.vadSpeechRanges,
                vadStatus: packet.vadAnalysisStatus,
                subtitleCues: recognizedSegments.filter { !$0.isGap },
                canonicalFPS: fps,
                totalCanonicalFrames: totalFrames,
                sourceFrameMaps: sourceFrameMaps,
                provenances: speechAnalysisProvenances + finalTiming.boundaryProvenances,
                boundaryDecisions: finalTiming.boundaryDecisions
            )
            : nil

        return WhisperProgressiveSnapshotApplyPlan(
            merged: merged,
            generatedSegments: visibleGeneratedSegments,
            placeholderSegmentIDs: placeholderSegmentIDs,
            recognizingSegmentIDs: recognizingSegmentIDs,
            generatedSegmentCount: visibleGeneratedSegments.count,
            recognizedSubtitleCount: recognizedSegments.filter { !$0.isGap }.count,
            protectedSegmentCount: protectedSegments.count,
            stableDraftRowCount: stableDraftRowCount,
            recognizingDraftRowCount: recognizingDraftRowCount,
            publishedRecognizingRowCount: publishedRecognizingRowCount,
            hiddenRecognizingRowCount: hiddenRecognizingRowCount,
            liveAccuracyPolicy: liveAccuracyPolicy,
            placeholderGapCoverage: coverageDuration(of: placeholderSegments),
            oneLineViolationCount: diagnosticStats.oneLineViolationCount,
            shortDurationRowCount: diagnosticStats.shortDurationRowCount,
            longDurationRowCount: diagnosticStats.longDurationRowCount,
            cutBoundaryMagnetEnabled: appliesCutBoundaryMagnet,
            cutBoundarySnappedEdgeCount: cutBoundarySnappedEdgeCount,
            dlFinalTimingMetrics: finalTiming.metrics,
            speechTimelineAnalysis: speechTimelineAnalysis
        )
    }

    nonisolated private static func speechTimelineSourceFrameMaps(
        from clips: [AISSProjectMappedClip],
        canonicalFPS: Double
    ) -> [SpeechTimelineSourceFrameMap] {
        let canonicalRate = SpeechTimelineFrameRate(fps: canonicalFPS)
        return clips
            .filter {
                $0.isVideoTimelineClip
                    && $0.timelineEndFrame > $0.timelineStartFrame
                    && $0.sourceEndFrame > $0.sourceStartFrame
            }
            .map { clip in
                SpeechTimelineSourceFrameMap(
                    clipID: clip.id,
                    sourceID: clip.sourceInstanceID,
                    canonicalFrameRate: canonicalRate,
                    canonicalFrameRange: SpeechTimelineFrameRange(
                        start: clip.timelineStartFrame,
                        end: clip.timelineEndFrame
                    ),
                    sourceFrameRate: SpeechTimelineFrameRate(fps: clip.fps),
                    sourceFrameRange: SpeechTimelineFrameRange(
                        start: clip.sourceStartFrame,
                        end: clip.sourceEndFrame
                    )
                )
            }
    }

    nonisolated private static func whisperProgressiveCutBoundarySnapThresholdFrames(
        fps: Double
    ) -> Int {
        // Final analysis alignment is independent of the interactive magnet.
        return max(1, FrameClockSync.frame(for: 3.0, fps: fps, mode: .floor))
    }

    nonisolated private static func subtitleSegments(
        from snapshot: WhisperRecognitionDraftTimelineSnapshot,
        sourceLabel: String,
        includesRecognizingRows: Bool,
        fps: Double
    ) -> [SubtitleSegment] {
        let minimumStructuralDuration = 1 / FrameClockSync.normalizeFPS(fps)
        return snapshot.rows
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
                let normalizedText = row.text
                    .split(whereSeparator: { $0.isWhitespace })
                    .joined(separator: " ")
                let start = row.start.isFinite ? max(0, row.start) : 0
                let rawEnd = row.end.isFinite ? row.end : start
                return SubtitleSegment(
                    id: row.id,
                    index: offset + 1,
                    start: start,
                    end: max(start + minimumStructuralDuration, rawEnd),
                    text: normalizedText,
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
        let totalFrames = max(1, FrameClockSync.frameCount(
            duration: duration.isFinite ? max(0, duration) : 0,
            fps: normalizedFPS
        ))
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

    nonisolated private static func whisperProgressiveGeneratedSegmentDiagnosticStats(
        _ segments: [SubtitleSegment]
    ) -> WhisperProgressiveGeneratedSegmentDiagnosticStats {
        let minimumDuration = WhisperSubtitlePackagingProfile.koreanInitial.minDurationSec
        let maximumDuration = WhisperSubtitlePackagingProfile.koreanInitial.hardMaxDurationSec
        var stats = WhisperProgressiveGeneratedSegmentDiagnosticStats()
        for segment in segments {
            if segment.text.contains("\n") || segment.text.contains("\r") {
                stats.oneLineViolationCount += 1
            }
            let duration = segment.end - segment.start
            if duration < minimumDuration - 0.001 {
                stats.shortDurationRowCount += 1
            }
            if duration > maximumDuration + 0.001 {
                stats.longDurationRowCount += 1
            }
        }
        return stats
    }

    nonisolated private static func whisperProgressiveSnapshotRowStats(
        _ snapshot: WhisperRecognitionDraftTimelineSnapshot
    ) -> WhisperProgressiveSnapshotRowStats {
        var recognizingRowIDs = Set<UUID>()
        var stableDraftRowCount = 0
        var recognizingDraftRowCount = 0

        for row in snapshot.rows {
            guard !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            switch row.state {
            case .stableDraft, .userEdited, .finalized:
                stableDraftRowCount += 1
            case .recognizing:
                recognizingDraftRowCount += 1
                recognizingRowIDs.insert(row.id)
            case .pending, .failedRange:
                break
            }
        }

        return WhisperProgressiveSnapshotRowStats(
            recognizingRowIDs: recognizingRowIDs,
            stableDraftRowCount: stableDraftRowCount,
            recognizingDraftRowCount: recognizingDraftRowCount
        )
    }

    nonisolated private static func protectedRangesOverlap(
        _ segment: SubtitleSegment,
        _ protectedRanges: [RecognitionTimeRange]
    ) -> Bool {
        for range in protectedRanges {
            if range.end <= segment.start { continue }
            if range.start >= segment.end { return false }
            if rangesOverlap(segment, range) { return true }
        }
        return false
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
            "runtime_audio_extraction_route": .string(metrics.audioExtractionRoute.rawValue),
            "runtime_audio_extraction_attempt_count": .int(metrics.audioExtractionAttemptCount),
            "runtime_audio_extraction_recovered": .bool(
                metrics.audioExtractionRecoveredFailure != nil
            ),
            "runtime_clip_audio_cache_elapsed_sec": .double(metrics.clipAudioCacheElapsed),
            "runtime_clip_audio_cache_used": .bool(metrics.usesClipAudioCache),
            "runtime_vad_elapsed_sec": .double(metrics.vadElapsed),
            "runtime_transcription_elapsed_sec": .double(metrics.transcriptionElapsed),
            "runtime_packaging_elapsed_sec": .double(metrics.packagingElapsed),
            "runtime_window_elapsed_sec": .double(metrics.windowElapsed),
            "runtime_batch_window_count": .int(metrics.batchWindowCount),
            "runtime_decode_window_sec": .double(metrics.decodeWindowDuration),
            "runtime_decode_overlap_sec": .double(metrics.decodeOverlapDuration),
            "runtime_decode_window_sequence": .int(metrics.decodeWindowSequence),
            "runtime_prompt_context_char_count": .int(metrics.promptContextCharacterCount),
            "runtime_prompt_token_count": .int(metrics.promptTokenCount),
            // Running totals for the decode window this snapshot belongs to, so
            // the same values repeat across its publish windows. Summing them
            // over records double counts — that is what turned 65 decoded
            // segments into an apparent 682 while reading the 660 log. The
            // authoritative per-decode-window copy is
            // `whisper_aggregated_decode_window_completed`.
            "runtime_decoded_segment_count_cumulative": .int(metrics.decodedSegmentCount),
            "runtime_empty_decoded_segment_count_cumulative": .int(metrics.emptyDecodedSegmentCount),
            "runtime_discarded_overlap_cue_count_cumulative": .int(metrics.discardedOverlapCueCount),
            "resource_governor_policy": .string(metrics.resourceGovernorPolicyID),
            "resource_governor_throttled": .bool(metrics.resourceGovernorThrottled),
            "resource_governor_worker_count": .int(metrics.resourceGovernorWorkerCount),
            "resource_governor_publish_interval_sec": .double(metrics.resourceGovernorPublishMinimumInterval),
            "resource_governor_playback_active": .bool(metrics.resourceGovernorPlaybackActive),
            "resource_governor_edit_active": .bool(metrics.resourceGovernorEditActive),
            "resource_governor_memory_pressure_stage": .string(metrics.resourceGovernorMemoryPressureStage)
        ]
        if let failure = metrics.audioExtractionRecoveredFailure {
            fields["runtime_audio_extraction_recovered_stage"] = .string(failure.stage.rawValue)
            if let domain = failure.errorDomain {
                fields["runtime_audio_extraction_recovered_error_domain"] = .string(domain)
            }
            if let code = failure.errorCode {
                fields["runtime_audio_extraction_recovered_error_code"] = .int(code)
            }
            if let domain = failure.underlyingErrorDomain {
                fields["runtime_audio_extraction_recovered_underlying_domain"] = .string(domain)
            }
            if let code = failure.underlyingErrorCode {
                fields["runtime_audio_extraction_recovered_underlying_code"] = .int(code)
            }
        }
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
        if let count = metrics.whisperEncodingRunCount {
            fields["whisper_encoding_run_count"] = .int(count)
        }
        if let count = metrics.whisperDecodingLoopCount {
            fields["whisper_decoding_loop_count"] = .int(count)
        }
        if let count = metrics.whisperDecodingFallbackCount {
            fields["whisper_decoding_fallback_count"] = .int(count)
        }
        if let seconds = metrics.whisperInputAudioSeconds, seconds.isFinite {
            fields["whisper_input_audio_sec"] = .double(seconds)
        }
        // The one-field verdict: three decoder forward passes per 30s acoustic
        // window is the prefill-abort signature, a real decode needs tens.
        if let loops = metrics.whisperDecodingLoopCount,
           let encoderRuns = metrics.whisperEncodingRunCount,
           encoderRuns > 0 {
            fields["decoder_loops_per_encoder_window"] = .double(
                Double(loops) / Double(encoderRuns)
            )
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
        range: RecognitionTimeRange? = nil,
        reason: String
    ) {
        let resolvedRange = range ?? RecognitionTimeRange(
            start: segment.start,
            end: segment.end
        )
        whisperProgressiveRecognizingSegmentIDs.remove(segment.id)
        whisperProgressiveProtectedRanges[segment.id] = resolvedRange
        logAutomation(
            "whisper_progressive_user_edit_protected",
            fields: [
                "segment_id": .string(segment.id.uuidString),
                "start_sec": .double(resolvedRange.start),
                "end_sec": .double(resolvedRange.end),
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

    static func whisperProgressiveStatusMessage(
        progress: WhisperRecognitionProgressState,
        subtitleCount: Int,
        displayProgress: Double? = nil
    ) -> String {
        let fraction = displayProgress.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
            ?? progress.fraction
        let percent = Int((fraction * 100).rounded())
        return AppUIStrings.autoCaptionProgress(percent: percent, rowCount: subtitleCount)
    }
}
