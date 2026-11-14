import Foundation

nonisolated struct ProgressiveClipAnalysisBoundaryApplicationResult: Equatable, Sendable {
    let boundaryFrame: Int
    let splitCount: Int
    let reconciledExistingClipBoundary: Bool
    let fallbackSnappedSubtitleEdgeCount: Int
    let subtitleSourceRevisionBefore: Int
    let subtitleSourceRevisionAfter: Int

    var didPublishSubtitleAlignment: Bool {
        subtitleSourceRevisionAfter != subtitleSourceRevisionBefore
    }
}
nonisolated struct ProgressiveClipAnalysisCutSourceKey: Equatable, Sendable {
    let sourceInstanceID: String
    let sourceFrame: Int
}

extension ContentViewModel {
    /// vad-auto-split-clips: after a manual-VAD scan confirms cut boundaries, split
    /// the timeline clips at each confirmed boundary automatically (owner decision
    /// "자동 분할까지"). Each boundary reuses the fully-reconciled single-split path
    /// (`splitNLEClip`) so subtitle edge snapping, speech-range splitting, undo
    /// registration, and player rebuild all match a manual split. Frames are applied
    /// in ascending order and the containing clip is re-resolved each step because a
    /// split changes the clip set. Frames already on a clip boundary are skipped
    /// (`splittingClip` returns nil), so re-running a scan does not duplicate splits.
    @discardableResult
    func autoSplitNLETimelineAtConfirmedCutBoundaries(
        _ timelineFrames: [Int],
        defersExpensiveMediaRefresh: Bool = false,
        allowsSubtitleAutoSnap: Bool = true
    ) -> Int {
        let uniqueSortedFrames = Array(Set(timelineFrames)).sorted()
        guard !uniqueSortedFrames.isEmpty else { return 0 }
        let subtitleRangesBefore = SubtitleBoundaryAdjustment.frameRangesByID(
            from: subtitles,
            fps: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
        var splitCount = 0
        for frame in uniqueSortedFrames {
            guard let containingClip = nleTimelineClips.first(where: { clip in
                (clip.kind == .video || clip.timelineTrackType == "video")
                    && clip.timelineStartFrame < frame
                    && frame < clip.timelineEndFrame
            }) else {
                continue
            }
            if splitNLEClip(
                containingClip.id,
                atFrame: frame,
                defersExpensiveMediaRefresh: defersExpensiveMediaRefresh,
                allowsSubtitleAutoSnap: allowsSubtitleAutoSnap,
                cutOrigin: .analysis
            ) {
                splitCount += 1
                if progressiveClipAnalysisEditSnapshot != nil,
                   let opened = nleTimelineClips.first(where: {
                       ($0.kind == .video || $0.timelineTrackType == "video")
                           && $0.timelineStartFrame == frame
                   }) {
                    progressiveClipAnalysisCutSourceKeys.append(
                        ProgressiveClipAnalysisCutSourceKey(
                            sourceInstanceID: opened.sourceInstanceID,
                            sourceFrame: opened.sourceStartFrame
                        )
                    )
                }
            }
        }
        let subtitleRangesAfter = SubtitleBoundaryAdjustment.frameRangesByID(
            from: subtitles,
            fps: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
        var snappedSubtitleIDs: [UUID] = []
        var snappedSubtitleEdgeCount = 0
        for (segmentID, beforeRange) in subtitleRangesBefore {
            guard let afterRange = subtitleRangesAfter[segmentID] else { continue }
            let changedStart = beforeRange.startFrame != afterRange.startFrame
            let changedEnd = beforeRange.endFrame != afterRange.endFrame
            guard changedStart || changedEnd else { continue }
            snappedSubtitleIDs.append(segmentID)
            snappedSubtitleEdgeCount += (changedStart ? 1 : 0) + (changedEnd ? 1 : 0)
        }
        logAutomation(
            "nle_clip_vad_auto_split_completed",
            fields: [
                "requested_boundary_count": .int(uniqueSortedFrames.count),
                "split_count": .int(splitCount),
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_auto_snap_enabled": .bool(subtitleAutoSnapToCutEnabled),
                "subtitle_auto_snap_allowed": .bool(allowsSubtitleAutoSnap),
                "snapped_subtitle_count": .int(snappedSubtitleIDs.count),
                "snapped_subtitle_edge_count": .int(snappedSubtitleEdgeCount),
                "snapped_subtitle_ids": .string(AutomationLogger.idList(snappedSubtitleIDs)),
                "subtitle_snap_priority": .string("cut_exact"),
                "deferred_expensive_media_refresh": .bool(defersExpensiveMediaRefresh),
                "status": .string(splitCount > 0 ? "ok" : "no_split")
            ]
        )
        return splitCount
    }

    /// Applies one precision-detector boundary on the main actor and publishes
    /// any subtitle timing change immediately. When the clip was already split
    /// (for example Auto Caption preserves an earlier manual edit), the normal
    /// split path is a no-op; explicitly re-run the cut-edge alignment so the
    /// current subtitle snapshot still reaches the same exact boundary.
    @discardableResult
    func applyProgressiveClipAnalysisBoundary(
        _ boundaryFrame: Int
    ) -> ProgressiveClipAnalysisBoundaryApplicationResult {
        let preservesConcurrentSubtitleEdits =
            detectProgressiveClipAnalysisConcurrentSubtitleEdit()
        let defersSubtitleAlignment =
            autoCaptionDefersCutAlignmentUntilBothComplete
        let revisionBefore = subtitleSourceRevision
        let splitCount = autoSplitNLETimelineAtConfirmedCutBoundaries(
            [boundaryFrame],
            defersExpensiveMediaRefresh: true,
            allowsSubtitleAutoSnap: !preservesConcurrentSubtitleEdits
                && !defersSubtitleAlignment
        )
        let reconcilesExistingBoundary = splitCount == 0
            && isExistingNLEVideoClipBoundary(at: boundaryFrame)
        let fallbackAlignment = reconcilesExistingBoundary
            && timelineCutBoundaryCandidates.subtitleAutoSnapFrames.contains(boundaryFrame)
            && !preservesConcurrentSubtitleEdits
            && !defersSubtitleAlignment
            ? snapSubtitleEdgesToNLEClipBoundary(atTimelineFrame: boundaryFrame)
            : .empty
        progressiveClipAnalysisExpectedSubtitleRevision = subtitleSourceRevision
        let result = ProgressiveClipAnalysisBoundaryApplicationResult(
            boundaryFrame: boundaryFrame,
            splitCount: splitCount,
            reconciledExistingClipBoundary: reconcilesExistingBoundary,
            fallbackSnappedSubtitleEdgeCount: fallbackAlignment.snappedEdgeCount,
            subtitleSourceRevisionBefore: revisionBefore,
            subtitleSourceRevisionAfter: subtitleSourceRevision
        )
        logAutomation(
            "clip_analysis_subtitle_alignment_published_progressively",
            fields: [
                "boundary_frame": .int(boundaryFrame),
                "split_applied": .bool(splitCount > 0),
                "reconciled_existing_clip_boundary": .bool(reconcilesExistingBoundary),
                "fallback_snapped_subtitle_edge_count": .int(fallbackAlignment.snappedEdgeCount),
                "fallback_merged_subtitle_count": .int(fallbackAlignment.mergedSubtitleCount),
                "subtitle_source_revision_before": .int(revisionBefore),
                "subtitle_source_revision_after": .int(subtitleSourceRevision),
                "subtitle_alignment_published": .bool(result.didPublishSubtitleAlignment),
                "subtitle_alignment_deferred_until_both_complete": .bool(
                    defersSubtitleAlignment
                ),
                "concurrent_subtitle_edits_preserved": .bool(
                    preservesConcurrentSubtitleEdits
                ),
                "subtitle_count_after": .int(subtitles.count),
                "display_status": .string(
                    result.didPublishSubtitleAlignment ? "published" : "unchanged"
                ),
                "status": .string("displayed")
            ]
        )
        return result
    }

    private func isExistingNLEVideoClipBoundary(at frame: Int) -> Bool {
        let totalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        guard frame > 0, frame < totalFrames else { return false }
        return nleTimelineClips.contains { clip in
            (clip.kind == .video || clip.timelineTrackType == "video")
                && (clip.timelineStartFrame == frame || clip.timelineEndFrame == frame)
        }
    }

    /// Whether results of the run that reported `requestedTotalFrames` still
    /// belong on this timeline. A run that opened an edit batch stays valid
    /// through the user's own trims, deletes and reorders; it goes stale only
    /// when none of the footage it started from is left.
    func progressiveClipAnalysisAcceptsResults(requestedTotalFrames: Int) -> Bool {
        guard let projection = progressiveClipAnalysisProjection else {
            return videoState.totalFrames == requestedTotalFrames
        }
        return !projection.isStale(in: nleTimelineClips)
    }

    /// Where a frame reported by the running analysis is on the timeline now.
    /// Nil when the user removed that footage while the analysis was running.
    func progressiveClipAnalysisTimelineFrame(forAnalysisFrame frame: Int) -> Int? {
        guard let projection = progressiveClipAnalysisProjection else { return frame }
        return projection.timelineFrame(forAnalysisFrame: frame, in: nleTimelineClips)
    }

    /// The cut-candidate store follows the drawn timeline, where hidden clips
    /// take no width. Nil for a cut inside a clip the user hid.
    func drawnCutCandidateFrame(forTimelineFrame frame: Int) -> Int? {
        let display = nleTimelineDisplay
        guard display.isCompressed else { return frame }
        guard !nleTimelineClips.contains(where: {
            $0.isDeleted && $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame
        }) else { return nil }
        return display.displayFrame(forTimelineFrame: frame)
    }

    func beginProgressiveClipAnalysisEditBatch() {
        guard progressiveClipAnalysisEditSnapshot == nil else { return }
        progressiveClipAnalysisEditSnapshot = currentNLETimelineEditSnapshot()
        progressiveClipAnalysisSubtitlesBefore = subtitles
        progressiveClipAnalysisCutBoundaryCandidatesBefore = timelineCutBoundaryCandidates
        progressiveClipAnalysisExpectedSubtitleRevision = subtitleSourceRevision
        progressiveClipAnalysisHasConcurrentSubtitleEdits = false
        progressiveClipAnalysisProjection = VideoClipAnalysisTimelineProjection(
            clips: nleTimelineClips, timelineFPS: nleTimelinePrimaryFPS
        )
        progressiveClipAnalysisCutSourceKeys = []
        progressiveClipAnalysisBatchWasRebased = false
        logAutomation(
            "clip_analysis_edit_batch_started",
            fields: [
                "clip_count_before": .int(nleTimelineClips.count),
                "subtitle_count_before": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    /// A user edit made while the analysis batch is open gets its own undo
    /// step. Commit the analysis cuts made so far as the step before it, so the
    /// history stays one line: analysis so far, the user's edit, analysis after.
    /// Without this the batch's single step would undo the user's edit with it.
    func commitProgressiveClipAnalysisCutsBeforeUserEdit(
        userEditBefore: NLETimelineEditSnapshot,
        userEditBeforeSubtitles: [SubtitleSegment]?
    ) {
        guard let snapshot = progressiveClipAnalysisEditSnapshot,
              snapshot != userEditBefore else { return }
        let subtitlesAfterAnalysis = userEditBeforeSubtitles ?? subtitles
        subtitleEditHistory.registerChange(
            before: progressiveClipAnalysisSubtitlesBefore ?? subtitlesAfterAnalysis,
            after: subtitlesAfterAnalysis,
            beforeNLE: snapshot,
            afterNLE: userEditBefore,
            beforeSourceOverlays: nil,
            afterSourceOverlays: nil,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        logAutomation(
            "clip_analysis_edit_batch_committed_before_user_edit",
            fields: [
                "clip_count_after": .int(userEditBefore.nleTimelineClips.count),
                "status": .string("ok")
            ]
        )
    }

    /// The batch continues from the timeline the user's edit left.
    func rebaseProgressiveClipAnalysisEditBatchAfterUserEdit() {
        guard progressiveClipAnalysisEditSnapshot != nil else { return }
        progressiveClipAnalysisEditSnapshot = currentNLETimelineEditSnapshot()
        progressiveClipAnalysisSubtitlesBefore = subtitles
        progressiveClipAnalysisCutBoundaryCandidatesBefore = timelineCutBoundaryCandidates
        progressiveClipAnalysisBatchWasRebased = true
    }

    /// Joins the two clips a cut separates, when they still continue each other.
    @discardableResult
    private func healProgressiveClipAnalysisCut(atTimelineFrame frame: Int) -> Bool {
        func isVideo(_ clip: AISSProjectMappedClip) -> Bool {
            clip.kind == .video || clip.timelineTrackType == "video"
        }
        let candidateFrame = drawnCutCandidateFrame(forTimelineFrame: frame)
        guard !timelineCutBoundaryCandidates.candidates.contains(where: {
                $0.frame == candidateFrame && $0.origin == .manual
            }),
            let left = nleTimelineClips.first(where: {
                isVideo($0) && $0.timelineEndFrame == frame
            }),
            let right = nleTimelineClips.first(where: {
                isVideo($0) && $0.timelineStartFrame == frame
            }),
            left.isDeleted == right.isDeleted,
            let joined = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                clipID: left.id, direction: .next, in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
            ),
            joined.leftClipID == left.id, joined.rightClipID == right.id
        else { return false }
        let previousClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: joined.clips)
        nleTimelineClips = joined.clips
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: timelineCutBoundaryCandidates.candidates.filter {
                $0.frame != candidateFrame
            },
            totalFrames: timelineCutBoundaryCandidates.totalFrames
        )
        _ = applyNLETimelineSpeechRangeRemap(
            previousClips: previousClips, updatedClips: joined.clips
        )
        if selectedNLEClipID == joined.removedClipID {
            selectedNLEClipID = joined.keptClipID
        }
        return true
    }

    /// Precise recovery replaced some provisional cuts with nearby exact ones.
    /// On a timeline the user left alone, rebuild from the batch baseline as
    /// before. Once the user edited it, that baseline would discard their edit,
    /// so take out only the superseded cuts in place.
    @discardableResult
    func reconcileProgressiveClipAnalysisCutsForPreciseRecovery(
        intent: VideoClipAnalysisRunIntent,
        supersededAnalysisFrames: [Int]
    ) -> Bool {
        guard let projection = progressiveClipAnalysisProjection,
              progressiveClipAnalysisBatchWasRebased
                || !projection.isUndisturbed(in: nleTimelineClips) else {
            return restoreProgressiveClipAnalysisBaselineForPreciseRecovery(intent: intent)
        }
        guard progressiveClipAnalysisEditSnapshot != nil else { return false }
        // Only a cut this run made is healed, so a cut that was on the timeline
        // before the run, or one the user made, stays.
        let madeByThisRun = progressiveClipAnalysisCutSourceKeys
        var removedCount = 0
        for analysisFrame in supersededAnalysisFrames {
            guard let frame = projection.timelineFrame(
                forAnalysisFrame: analysisFrame, in: nleTimelineClips
            ),
                let opened = nleTimelineClips.first(where: {
                    ($0.kind == .video || $0.timelineTrackType == "video")
                        && $0.timelineStartFrame == frame
                }),
                madeByThisRun.contains(ProgressiveClipAnalysisCutSourceKey(
                    sourceInstanceID: opened.sourceInstanceID,
                    sourceFrame: opened.sourceStartFrame
                )),
                healProgressiveClipAnalysisCut(atTimelineFrame: frame)
            else { continue }
            removedCount += 1
        }
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        logAutomation(
            "clip_analysis_superseded_cuts_removed_in_place",
            fields: [
                "superseded_count": .int(supersededAnalysisFrames.count),
                "removed_count": .int(removedCount),
                "clip_count_after": .int(nleTimelineClips.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func restoreProgressiveClipAnalysisBaselineForPreciseRecovery(
        intent: VideoClipAnalysisRunIntent
    ) -> Bool {
        guard let baseline = progressiveClipAnalysisEditSnapshot,
              let candidatesBefore = progressiveClipAnalysisCutBoundaryCandidatesBefore else {
            return false
        }
        let preservesConcurrentSubtitleEdits =
            detectProgressiveClipAnalysisConcurrentSubtitleEdit()
        let subtitlesBeforeAnalysis = preservesConcurrentSubtitleEdits
            ? subtitles
            : progressiveClipAnalysisSubtitlesBefore ?? subtitles
        // A split the user made while this analysis was running is in neither
        // the batch baseline nor the confirmed analysis frames. Replay it once
        // the baseline is back so the reconciliation does not discard it.
        let manualFramesBefore = Set(
            candidatesBefore.candidates.filter { $0.origin == .manual }.map(\.frame)
        )
        let currentVideoBoundaries = Set(nleTimelineClips.filter {
            $0.kind == .video || $0.timelineTrackType == "video"
        }.map(\.timelineStartFrame))
        let concurrentManualSplitFrames = timelineCutBoundaryCandidates.candidates.filter {
            $0.origin == .manual && !manualFramesBefore.contains($0.frame)
                && currentVideoBoundaries.contains($0.frame)
        }.map(\.frame).sorted()
        func replayConcurrentManualSplits() {
            for frame in concurrentManualSplitFrames {
                guard let clip = nleTimelineClips.first(where: {
                    ($0.kind == .video || $0.timelineTrackType == "video")
                        && $0.timelineStartFrame < frame && frame < $0.timelineEndFrame
                }) else { continue }
                splitNLEClip(
                    clip.id, atFrame: frame, defersExpensiveMediaRefresh: true,
                    cutOrigin: .manual
                )
            }
        }
        // Replay final analysis cuts over the original edit instead of merging
        // its clips. This keeps deleted/reordered source spans, clip identities,
        // transitions and manual/silence boundary provenance intact. Keep the
        // batch snapshot alive so completion/cancellation still owns one edit.
        func restoreBaselineEdit() -> Bool {
            guard NLEClipTransitionEngineAdapter.validatedDetailsIndex(
                baseline.nleClipTransitionDetails,
                matching: baseline.nleClipTransitions
            ) != nil else { return false }
            restoreNLETimelineEditSnapshot(
                baseline,
                reason: "clip_analysis_precise_recovery_baseline",
                restoresPlayback: false
            )
            timelineCutBoundaryCandidates = candidatesBefore
            subtitles = subtitlesBeforeAnalysis
            progressiveClipAnalysisExpectedSubtitleRevision = subtitleSourceRevision
            replayConcurrentManualSplits()
            return true
        }
        if !intent.resetsExistingSplits {
            return restoreBaselineEdit()
        }
        let progressiveVideoClipCount = nleTimelineClips.filter {
            $0.kind == .video || $0.timelineTrackType == "video"
        }.count
        let mayRebuild = VideoClipAnalysisPreciseRecoveryPolicy.mayRebuildProgressiveSplits(
            intent: intent,
            baselineVideoClipCount: baseline.nleTimelineClips.filter {
                $0.kind == .video || $0.timelineTrackType == "video"
            }.count,
            baselineCutBoundaryCount: baseline.cutBoundaries.count,
            baselineCandidateCount: candidatesBefore.candidates.count
        )
        guard mayRebuild else { return false }
        if progressiveVideoClipCount > 1,
           !resetNLETimelineToSingleClipForFreshVAD(defersEditCommit: true) {
            // Clips from different sources cannot merge into one, and the reset
            // at the start of this run declined for the same reason, so the
            // batch baseline is the timeline the analysis started from.
            return restoreBaselineEdit()
        }
        if progressiveVideoClipCount <= 1 {
            timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
                clips: nleTimelineClips,
                cutBoundaries: [],
                totalFrames: videoState.totalFrames
            )
        }
        subtitles = subtitlesBeforeAnalysis
        progressiveClipAnalysisExpectedSubtitleRevision = subtitleSourceRevision
        replayConcurrentManualSplits()
        return true
    }

    func completeProgressiveClipAnalysisEditBatch(focusFrame: Int?) {
        guard let snapshot = progressiveClipAnalysisEditSnapshot else { return }
        let preservesConcurrentSubtitleEdits =
            detectProgressiveClipAnalysisConcurrentSubtitleEdit()
        let defersSubtitleAlignment =
            autoCaptionDefersCutAlignmentUntilBothComplete
        let subtitlesBefore = progressiveClipAnalysisSubtitlesBefore ?? subtitles
        let candidatesBefore = progressiveClipAnalysisCutBoundaryCandidatesBefore
            ?? timelineCutBoundaryCandidates
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        progressiveClipAnalysisCutBoundaryCandidatesBefore = nil
        progressiveClipAnalysisExpectedSubtitleRevision = nil
        progressiveClipAnalysisHasConcurrentSubtitleEdits = false
        progressiveClipAnalysisProjection = nil
        let cutSourceKeys = progressiveClipAnalysisCutSourceKeys
        let batchWasRebased = progressiveClipAnalysisBatchWasRebased
        progressiveClipAnalysisCutSourceKeys = []
        progressiveClipAnalysisBatchWasRebased = false

        // Detector callbacks are intentionally progressive, but a final
        // document-wide pass catches any callback that arrived against an
        // already-split boundary and makes the completed result deterministic.
        var finalAlignmentChangedEdgeCount = 0
        if subtitleAutoSnapToCutEnabled,
           !defersSubtitleAlignment,
           !preservesConcurrentSubtitleEdits,
           !subtitles.isEmpty {
            let finalAlignment = subtitleCutGapAlignment(for: subtitles)
            logSubtitleCutGapAlignment(
                finalAlignment,
                context: "clip_analysis_final_commit",
                mode: "completed_clip_analysis"
            )
            if finalAlignment.didChange {
                subtitles = finalAlignment.subtitles
                finalAlignmentChangedEdgeCount = finalAlignment.changedEdgeCount
            }
        }

        let snappedSubtitles = subtitles
        let recordedSourceAutoSnap = subtitleAutoSnapToCutEnabled
            && !preservesConcurrentSubtitleEdits
            && recordSourceSubtitleClipAnalysisAutoSnap(
                before: subtitlesBefore,
                after: snappedSubtitles
            )
        prepareNLEClipEditProjectionCache(reason: "cut_analysis_final_commit")
        let nleDidChange = snapshot != currentNLETimelineEditSnapshot()
            || (!preservesConcurrentSubtitleEdits && subtitlesBefore != subtitles)
        let candidatesDidChange = candidatesBefore != timelineCutBoundaryCandidates
        let didChange = nleDidChange || candidatesDidChange
        // A batch of pure same-source splits inserts cut boundaries only, so the media
        // output stays byte-identical. Keep exactly one undo registration and one
        // persistence, and route media finalize through the rev430 zero-rebuild path
        // (which fails closed to a single composition rebuild for any non-pure or
        // multi-source change). The finalize outcome drives the batch log so it
        // reports whether a composition rebuild was actually requested.
        var mediaOutcome: NLEClipSplitMediaOutcome?
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        _ = (cutSourceKeys, batchWasRebased)
        if nleDidChange {
            isCommittingProgressiveClipAnalysisBatch = true
            registerNLETimelineEdit(
                before: snapshot,
                beforeSubtitles: preservesConcurrentSubtitleEdits
                    ? nil
                    : subtitlesBefore
            )
            isCommittingProgressiveClipAnalysisBatch = false
            refreshNLETimelineUnsavedChanges()
            mediaOutcome = finalizeNLEClipSplitMedia(
                previousClips: snapshot.nleTimelineClips,
                updatedClips: nleTimelineClips,
                focusFrame: focusFrame,
                reason: "clip_analysis_batch_completed"
            )
        } else if candidatesDidChange {
            refreshCutBoundaryUnsavedChanges()
        }
        let compositionRebuildRequested = nleDidChange
            && !(mediaOutcome?.tookZeroRebuildRoute ?? false)
        logAutomation(
            "clip_analysis_edit_batch_completed",
            fields: [
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_count_after": .int(subtitles.count),
                "single_composition_rebuild_requested": .bool(compositionRebuildRequested),
                "composition_rebuild_requested": .bool(compositionRebuildRequested),
                "media_output_unchanged": .bool(mediaOutcome?.mediaOutputUnchanged ?? true),
                "single_loaded_source_identity": .bool(mediaOutcome?.singleLoadedSourceIdentity ?? false),
                "final_alignment_changed_edge_count": .int(finalAlignmentChangedEdgeCount),
                "subtitle_alignment_deferred_until_both_complete": .bool(
                    defersSubtitleAlignment
                ),
                "source_subtitle_auto_snap_recorded": .bool(recordedSourceAutoSnap),
                "concurrent_subtitle_edits_preserved": .bool(
                    preservesConcurrentSubtitleEdits
                ),
                "subtitle_auto_snap_retained_after_commit": .bool(
                    !subtitleAutoSnapToCutEnabled || subtitles == snappedSubtitles
                ),
                "status": .string(didChange ? "ok" : "unchanged")
            ]
        )
        if defersSubtitleAlignment && !autoCaptionRunAlignsCutsAndGaps {
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            autoCaptionDeferredCutAnalysisRequestID = nil
        }
    }

    func cancelProgressiveClipAnalysisEditBatch(
        reason: String,
        restoresPlayback: Bool = true
    ) {
        guard let snapshot = progressiveClipAnalysisEditSnapshot else { return }
        let preservesConcurrentSubtitleEdits =
            detectProgressiveClipAnalysisConcurrentSubtitleEdit()
        let subtitlesAtCancellation = subtitles
        let subtitlesBefore = progressiveClipAnalysisSubtitlesBefore ?? subtitles
        let candidatesBefore = progressiveClipAnalysisCutBoundaryCandidatesBefore
            ?? timelineCutBoundaryCandidates
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        progressiveClipAnalysisCutBoundaryCandidatesBefore = nil
        progressiveClipAnalysisExpectedSubtitleRevision = nil
        progressiveClipAnalysisHasConcurrentSubtitleEdits = false
        progressiveClipAnalysisProjection = nil
        let cutSourceKeys = progressiveClipAnalysisCutSourceKeys
        let batchWasRebased = progressiveClipAnalysisBatchWasRebased
        progressiveClipAnalysisCutSourceKeys = []
        progressiveClipAnalysisBatchWasRebased = false
        let didChange = snapshot != currentNLETimelineEditSnapshot()
            || (!preservesConcurrentSubtitleEdits && subtitlesBefore != subtitles)
            || candidatesBefore != timelineCutBoundaryCandidates
        if didChange {
            restoreNLETimelineEditSnapshot(
                snapshot,
                reason: "clip_analysis_batch_cancelled",
                restoresPlayback: restoresPlayback
            )
            let restoredSubtitles = preservesConcurrentSubtitleEdits
                ? subtitlesAtCancellation
                : subtitlesBefore
            if subtitles != restoredSubtitles {
                subtitles = restoredSubtitles
            }
            timelineCutBoundaryCandidates = candidatesBefore
            refreshSubtitleUnsavedChanges()
            refreshCutBoundaryUnsavedChanges()
        }
        // The cuts made before the user's edit were committed as their own
        // undo step. Cancelling takes those out too, as one more step, and
        // leaves the user's edit.
        if batchWasRebased {
            let beforeHeal = currentNLETimelineEditSnapshot()
            progressiveClipAnalysisCutSourceKeys = cutSourceKeys
            for key in cutSourceKeys {
                guard let opened = nleTimelineClips.first(where: {
                    ($0.kind == .video || $0.timelineTrackType == "video")
                        && $0.sourceInstanceID == key.sourceInstanceID
                        && $0.sourceStartFrame == key.sourceFrame
                }) else { continue }
                healProgressiveClipAnalysisCut(atTimelineFrame: opened.timelineStartFrame)
            }
            progressiveClipAnalysisCutSourceKeys = []
            if beforeHeal != currentNLETimelineEditSnapshot() {
                isCommittingProgressiveClipAnalysisBatch = true
                registerNLETimelineEdit(before: beforeHeal)
                isCommittingProgressiveClipAnalysisBatch = false
                refreshNLETimelineUnsavedChanges()
                refreshCutBoundaryUnsavedChanges()
            }
        }
        logAutomation(
            "clip_analysis_edit_batch_cancelled",
            fields: [
                "reason": .string(reason),
                "rolled_back": .bool(didChange),
                "playback_restored": .bool(didChange && restoresPlayback),
                "concurrent_subtitle_edits_preserved": .bool(
                    preservesConcurrentSubtitleEdits
                ),
                "status": .string("cancelled")
            ]
        )
        if autoCaptionDefersCutAlignmentUntilBothComplete {
            autoCaptionRunAlignsCutsAndGaps = false
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            autoCaptionDeferredCutAnalysisRequestID = nil
        }
    }

    @discardableResult
    func detectProgressiveClipAnalysisConcurrentSubtitleEdit() -> Bool {
        guard progressiveClipAnalysisEditSnapshot != nil else { return false }
        if let expectedRevision = progressiveClipAnalysisExpectedSubtitleRevision,
           expectedRevision != subtitleSourceRevision {
            progressiveClipAnalysisHasConcurrentSubtitleEdits = true
        }
        if progressiveClipAnalysisHasConcurrentSubtitleEdits,
           autoCaptionDefersCutAlignmentUntilBothComplete,
           autoCaptionRunAlignsCutsAndGaps {
            autoCaptionRunAlignsCutsAndGaps = false
            logAutomation(
                "auto_caption_cut_alignment_readiness",
                fields: [
                    "reason": .string("foreground_edit_conflict"),
                    "status": .string("not_ready")
                ]
            )
        }
        return progressiveClipAnalysisHasConcurrentSubtitleEdits
    }

    /// vad-fresh-reset (owner "새로 시작하면 다시 첨부터"): collapse every video clip
    /// back into a single clip and clear the cut-boundary candidates so a fresh VAD
    /// scan re-splits from scratch. Declines (returns false) when the clips cannot be
    /// cleanly merged, so a reordered/edited timeline is never corrupted.
    @discardableResult
    func resetNLETimelineToSingleClipForFreshVAD(
        defersEditCommit: Bool = false
    ) -> Bool {
        let videoClipCount = nleTimelineClips.filter {
            $0.kind == .video || $0.timelineTrackType == "video"
        }.count
        guard videoClipCount > 1,
              let merged = NLEMulticlipTimelinePlanner.mergingAllVideoClipsToSingle(
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            return false
        }
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: merged)
        nleTimelineClips = merged
        selectedNLEClipID = merged.first {
            $0.kind == .video || $0.timelineTrackType == "video"
        }?.id
        let totalFrames = merged.map(\.timelineEndFrame).max() ?? 0
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: merged,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: !defersEditCommit)
        if !defersEditCommit {
            registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
        }
        let preservesActivePlaybackPresentation = defersEditCommit
            && (isPlaying || playbackController.isPlaying)
        if !preservesActivePlaybackPresentation {
            refreshNLETimelinePresentation(
                focusFrame: videoState.currentFrame,
                sourceName: merged.first?.displayName ?? videoState.sourceName,
                resolution: videoState.resolution,
                details: videoState.details,
                sourceTimecode: videoState.sourceTimecode
            )
        }
        if !defersEditCommit {
            scheduleNLEMultisourcePlayerRebuild(
                reason: "vad_fresh_reset",
                focusFrame: videoState.currentFrame,
                preservesExistingSpeechRanges: true
            )
        }
        logAutomation(
            "nle_timeline_reset_to_single_clip",
            fields: [
                "previous_clip_count": .int(previousClips.count),
                "clip_count_after": .int(merged.count),
                "edit_commit_deferred": .bool(defersEditCommit),
                "active_playback_presentation_preserved": .bool(preservesActivePlaybackPresentation),
                "status": .string("ok")
            ]
        )
        return true
    }
}
