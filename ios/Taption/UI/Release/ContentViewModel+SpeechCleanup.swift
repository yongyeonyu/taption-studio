import Foundation
import TaptionSpeechPolicy

/// Narrow app bridge for filler/silence cleanup (`AIASST1128` Part B). Builds
/// the frame-native snapshot from existing model state and applies an
/// accepted cut plan as one timeline edit (one undo step). Selection, stale
/// rejection and popup state live in
/// `UI/Release/Features/AIAssist/SpeechCleanupCoordinator.swift`; detection
/// lives in `TaptionSpeechPolicy` `SpeechCleanupCandidateDetector`.
extension ContentViewModel {
    func presentSpeechCleanup() {
        FinalierAnalytics.screen(.ai_tools)
        speechCleanup.dependencies = SpeechCleanupCoordinator.Dependencies(
            snapshot: { [weak self] in self?.speechCleanupSnapshot() ?? .unavailable(.noMedia) },
            currentRevision: { [weak self] in self?.speechCleanupRevision },
            applyCutPlan: { [weak self] plan in
                await self?.applySpeechCleanupCutPlan(plan) ?? .refused
            },
            undo: { [weak self] in self?.undoSubtitleEdit() ?? false },
            log: { [weak self] event, fields in
                self?.logAutomation(event, fields: fields.mapValues { .int($0) })
            }
        )
        speechCleanup.present()
    }

    var speechCleanupRevision: SpeechCleanupRevision {
        SpeechCleanupRevision(
            subtitles: subtitleSourceRevision,
            speech: waveformSpeechRangesRevision,
            timeline: nleTimelineClipsRevision
        )
    }

    /// Stored-timeline frames. Refused while clips are hidden or transitions
    /// exist (drawn and stored frames differ there), and without a completed
    /// speech detection: captions alone cannot prove a stretch is silent.
    func speechCleanupSnapshot() -> SpeechCleanupSnapshotResult {
        let fps = nleTimelinePrimaryFPS
        let totalFrames = videoState.totalFrames
        guard !nleTimelineClips.isEmpty, fps.isFinite, fps > 0, totalFrames > 0 else {
            return .unavailable(.noMedia)
        }
        guard !nleTimelineDisplay.isCompressed,
              nleClipTransitions.isEmpty,
              nleClipTransitionDetailsByPair.isEmpty else {
            return .unavailable(.hiddenClipsOrTransitions)
        }
        guard case .loaded(_, let count, _) = waveformSpeechRegionLoadState,
              count == waveformSpeechRanges.count else {
            return .unavailable(.speechDetectionMissing)
        }
        let cues = subtitles.compactMap { segment -> SpeechCleanupCue? in
            guard !segment.isGap, !segment.isBlankSubtitle else { return nil }
            return SpeechCleanupCue(
                id: segment.id,
                range: Self.speechCleanupFrames(start: segment.start, end: segment.end, fps: fps),
                text: segment.text
            )
        }
        let speech = waveformSpeechRanges.map {
            Self.speechCleanupFrames(start: $0.start, end: $0.end, fps: fps)
        }
        return .ready(SpeechCleanupInput(
            cues: cues,
            speechRegions: speech,
            totalFrames: totalFrames,
            fps: fps,
            revision: speechCleanupRevision
        ))
    }

    nonisolated static func speechCleanupFrames(start: TimeInterval, end: TimeInterval, fps: Double) -> SpeechCleanupFrameRange {
        SpeechCleanupFrameRange(
            start: FrameClockSync.frame(for: start, fps: fps, mode: .nearest),
            end: FrameClockSync.frame(for: end, fps: fps, mode: .nearest)
        )
    }

    /// Ripple-deletes every range in one timeline edit, using the same
    /// planner, rebuild and subtitle trim path as the VAD silence cut.
    func applySpeechCleanupCutPlan(_ plan: [SpeechCleanupFrameRange]) async -> SpeechCleanupApplyResult {
        let fps = nleTimelinePrimaryFPS
        let totalFrames = videoState.totalFrames
        let ranges = plan
            .map { max(0, $0.start)..<min(totalFrames, $0.end) }
            .filter { !$0.isEmpty }
        guard !ranges.isEmpty, !nleTimelineDisplay.isCompressed,
              nleClipTransitions.isEmpty, nleClipTransitionDetailsByPair.isEmpty else {
            logAutomation("speech_cleanup_apply_refused", fields: ["reason": .string("precondition")])
            return .refused
        }
        let revision = speechCleanupRevision
        let sourceRevision = metadataRequestID
        let originalClips = nleTimelineClips
        let packageClips = originalClips.map(packageClip)
        let planningTask = Task.detached(priority: .userInitiated) {
            try SilenceCutEditPlanner.plan(
                clips: packageClips,
                silenceRanges: ranges,
                totalFrames: totalFrames,
                fps: fps,
                autoDelete: true
            )
        }
        let edit: SilenceCutEditPlan
        do {
            edit = try await planningTask.value
        } catch {
            logAutomation("speech_cleanup_apply_refused", fields: [
                "reason": .string("planner_failed"),
                "error_type": .string(String(reflecting: type(of: error)))
            ])
            return .refused
        }
        guard !Task.isCancelled,
              metadataRequestID == sourceRevision,
              speechCleanupRevision == revision,
              edit.removedFrameCount > 0,
              let rebuilt = NLESingleVideoTrackEngineAdapter.rebuild(
                edit.clips,
                originals: originalClips,
                timelineFPS: fps
              ) else {
            logAutomation("speech_cleanup_apply_refused", fields: ["reason": .string("stale_or_invalid")])
            return .refused
        }
        let beforeTimeline = currentNLETimelineEditSnapshot()
        let beforeSubtitles = subtitles
        let removed = edit.removedRanges.sorted { $0.lowerBound < $1.lowerBound }
        let remainingFrames = totalFrames - edit.removedFrameCount
        let mappedCandidates = timelineCutBoundaryCandidates.candidates.compactMap { candidate
            -> TimelineCutBoundaryCandidate? in
            guard let mapped = SilenceCutEditPlanner.survivingFrame(candidate.frame, removedRanges: removed),
                  mapped > 0, mapped < remainingFrames else { return nil }
            return TimelineCutBoundaryCandidate(frame: mapped, kind: candidate.kind, origin: candidate.origin)
        }
        reconcileNLERuntimeAssets(previousClips: originalClips, updatedClips: rebuilt)
        nleTimelineClips = rebuilt
        let joins = edit.joinFrames.map {
            TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .silence)
        }
        _ = applyNLETimelineSpeechRangeRemap(previousClips: originalClips, updatedClips: rebuilt)
        subtitles = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: originalClips,
            updatedClips: rebuilt,
            subtitles: beforeSubtitles,
            fps: fps
        )
        if let selectedNLEClipID, !rebuilt.contains(where: { $0.id == selectedNLEClipID }) {
            self.selectedNLEClipID = rebuilt.first?.id
        }
        let focusFrame = SilenceCutEditPlanner.playbackFrame(
            afterRemoving: removed,
            previousFrame: videoState.currentFrame,
            remainingFrames: remainingFrames
        )
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: rebuilt.first(where: { $0.id == selectedNLEClipID })?.displayName
                ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode,
            cutCandidatesOverride: TimelineCutBoundaryCandidateStore(
                candidates: mappedCandidates + joins,
                totalFrames: remainingFrames
            )
        )
        registerNLETimelineEdit(before: beforeTimeline, beforeSubtitles: beforeSubtitles)
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        refreshNLETimelineUnsavedChanges()
        scheduleNLEMultisourcePlayerRebuild(
            reason: "speech_cleanup_cut",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true,
            forcesEditedQueueComposition: true
        )
        logAutomation("speech_cleanup_apply_completed", fields: [
            "range_count": .int(ranges.count),
            "deleted_frame_count": .int(edit.removedFrameCount),
            "clip_count_after": .int(rebuilt.count)
        ])
        return .applied(removedFrames: edit.removedFrameCount)
    }
}
