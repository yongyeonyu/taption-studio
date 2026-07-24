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
extension ContentViewModel {
    @discardableResult
    func splitNLEClip(
        _ clipID: String,
        atFrame splitFrame: Int,
        defersExpensiveMediaRefresh: Bool = false
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard case let .success(.cutAdded(result)) = NLESingleVideoTrackEditor.apply(
            .addCut(clipID: clipID, timelineFrame: splitFrame, minimumSideFrames: 1),
            to: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_clip_split_ignored",
                fields: [
                    "clip_id": .string(clipID),
                    "split_frame": .int(splitFrame),
                    "ignore_reason": .string(
                        nleClipSplitIgnoredReason(clipID: clipID, splitFrame: splitFrame)
                    ),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let subtitlesBefore = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.rightClipID
        let speechRangeCountAfter = splitWaveformSpeechRanges(atTimelineFrame: result.splitFrame)
        let subtitleAlignment = snapSubtitleEdgesToNLEClipBoundary(
            atTimelineFrame: result.splitFrame
        )
        if !defersExpensiveMediaRefresh {
            registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
        }
        refreshNLETimelinePresentation(
            focusFrame: result.splitFrame,
            sourceName: result.clips.first(where: { $0.id == result.rightClipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if !defersExpensiveMediaRefresh {
            // rev430 pure clip split: inserting a cut boundary does not change any
            // source sample, the timeline duration or the playback output, so keep the
            // current player/`currentItem` asset, the resident waveform peaks/cache and
            // any in-flight waveform load exactly — no AVComposition/player rebuild, no
            // waveform reload, no re-decode. The exact seek to the cut still runs, and
            // a change that is NOT a proven-pure split falls back to the full rebuild.
            finalizeNLEClipSplitMedia(
                previousClips: previousClips,
                updatedClips: result.clips,
                focusFrame: result.splitFrame,
                reason: "clip_split"
            )
        }
        logAutomation(
            "nle_clip_split",
            fields: [
                "clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "clip_count_after": .int(nleTimelineClips.count),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(speechRangeCountAfter),
                "snapped_subtitle_edge_count": .int(subtitleAlignment.snappedEdgeCount),
                "merged_subtitle_count": .int(subtitleAlignment.mergedSubtitleCount),
                "closed_short_gap_count": .int(subtitleAlignment.closedGapCount),
                "deferred_expensive_media_refresh": .bool(defersExpensiveMediaRefresh),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_split_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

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
        defersExpensiveMediaRefresh: Bool = false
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
                defersExpensiveMediaRefresh: defersExpensiveMediaRefresh
            ) {
                splitCount += 1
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
        let revisionBefore = subtitleSourceRevision
        let splitCount = autoSplitNLETimelineAtConfirmedCutBoundaries(
            [boundaryFrame],
            defersExpensiveMediaRefresh: true
        )
        let reconcilesExistingBoundary = splitCount == 0
            && isExistingNLEVideoClipBoundary(at: boundaryFrame)
        let fallbackAlignment = reconcilesExistingBoundary
            ? snapSubtitleEdgesToNLEClipBoundary(atTimelineFrame: boundaryFrame)
            : .empty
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

    func beginProgressiveClipAnalysisEditBatch() {
        guard progressiveClipAnalysisEditSnapshot == nil else { return }
        progressiveClipAnalysisEditSnapshot = currentNLETimelineEditSnapshot()
        progressiveClipAnalysisSubtitlesBefore = subtitles
        logAutomation(
            "clip_analysis_edit_batch_started",
            fields: [
                "clip_count_before": .int(nleTimelineClips.count),
                "subtitle_count_before": .int(subtitles.count),
                "status": .string("ok")
            ]
        )
    }

    func completeProgressiveClipAnalysisEditBatch(focusFrame: Int?) {
        guard let snapshot = progressiveClipAnalysisEditSnapshot else { return }
        let subtitlesBefore = progressiveClipAnalysisSubtitlesBefore ?? subtitles
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        let didChange = snapshot != currentNLETimelineEditSnapshot() || subtitlesBefore != subtitles
        // A batch of pure same-source splits inserts cut boundaries only, so the media
        // output stays byte-identical. Keep exactly one undo registration and one
        // persistence, and route media finalize through the rev430 zero-rebuild path
        // (which fails closed to a single composition rebuild for any non-pure or
        // multi-source change). The finalize outcome drives the batch log so it
        // reports whether a composition rebuild was actually requested.
        var mediaOutcome: NLEClipSplitMediaOutcome?
        if didChange {
            registerNLETimelineEdit(before: snapshot, beforeSubtitles: subtitlesBefore)
            refreshNLETimelineUnsavedChanges()
            mediaOutcome = finalizeNLEClipSplitMedia(
                previousClips: snapshot.nleTimelineClips,
                updatedClips: nleTimelineClips,
                focusFrame: focusFrame,
                reason: "clip_analysis_batch_completed"
            )
        }
        let compositionRebuildRequested = didChange && !(mediaOutcome?.tookZeroRebuildRoute ?? false)
        logAutomation(
            "clip_analysis_edit_batch_completed",
            fields: [
                "clip_count_after": .int(nleTimelineClips.count),
                "subtitle_count_after": .int(subtitles.count),
                "single_composition_rebuild_requested": .bool(compositionRebuildRequested),
                "composition_rebuild_requested": .bool(compositionRebuildRequested),
                "media_output_unchanged": .bool(mediaOutcome?.mediaOutputUnchanged ?? true),
                "single_loaded_source_identity": .bool(mediaOutcome?.singleLoadedSourceIdentity ?? false),
                "status": .string(didChange ? "ok" : "unchanged")
            ]
        )
    }

    func cancelProgressiveClipAnalysisEditBatch(reason: String) {
        let hadBatch = progressiveClipAnalysisEditSnapshot != nil
        progressiveClipAnalysisEditSnapshot = nil
        progressiveClipAnalysisSubtitlesBefore = nil
        guard hadBatch else { return }
        logAutomation(
            "clip_analysis_edit_batch_cancelled",
            fields: [
                "reason": .string(reason),
                "status": .string("cancelled")
            ]
        )
    }

    /// vad-fresh-reset (owner "새로 시작하면 다시 첨부터"): collapse every video clip
    /// back into a single clip and clear the cut-boundary candidates so a fresh VAD
    /// scan re-splits from scratch. Declines (returns false) when the clips cannot be
    /// cleanly merged, so a reordered/edited timeline is never corrupted.
    @discardableResult
    func resetNLETimelineToSingleClipForFreshVAD() -> Bool {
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
        refreshCutBoundaryUnsavedChanges()
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: videoState.currentFrame,
            sourceName: merged.first?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "vad_fresh_reset",
            focusFrame: videoState.currentFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_timeline_reset_to_single_clip",
            fields: [
                "previous_clip_count": .int(previousClips.count),
                "clip_count_after": .int(merged.count),
                "status": .string("ok")
            ]
        )
        return true
    }

    private struct CutBoundarySubtitleAlignmentResult {
        let snappedEdgeCount: Int
        let mergedSubtitleCount: Int
        let closedGapCount: Int

        static let empty = CutBoundarySubtitleAlignmentResult(
            snappedEdgeCount: 0,
            mergedSubtitleCount: 0,
            closedGapCount: 0
        )
    }

    @discardableResult
    private func snapSubtitleEdgesToNLEClipBoundary(
        atTimelineFrame boundaryFrame: Int
    ) -> CutBoundarySubtitleAlignmentResult {
        guard subtitleAutoSnapToCutEnabled, !subtitles.isEmpty else { return .empty }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let totalFrames = max(
            videoState.totalFrames,
            max(nleTimelineClips.map(\.timelineEndFrame).max() ?? 0, boundaryFrame)
        )
        guard totalFrames > 1 else { return .empty }
        let boundary = FrameClockSync.clampedFrame(boundaryFrame, totalFrames: totalFrames)
        // Cut-boundary alignment is deliberately more generous than the interactive
        // magnet threshold (owner: "컷경계에 자막이 근처에 있으면 경계 기준으로 이전,
        // 이후 자막 스냅해서 정렬"): a subtitle edge within ~3.0s of a new cut snaps
        // onto it so the previous subtitle ends AT the cut and the next starts AT it.
        let magnetThreshold = SubtitleBoundarySnapping.snapThresholdFrames(
            fps: fps,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        let snapThreshold = max(
            magnetThreshold,
            max(1, FrameClockSync.frame(for: 3.0, fps: fps, mode: .ceil))
        )
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
        var snappedEdgeCount = 0
        var changedSegmentIDs: Set<UUID> = []
        var originalRangesByID: [UUID: ClosedRange<Int>] = [:]
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(subtitles.count)

        for segment in subtitles {
            guard !segment.isGap else {
                updated.append(segment)
                continue
            }

            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            originalRangesByID[segment.id] = range
            var startFrame = range.lowerBound
            var endFrame = range.upperBound

            if startFrame != boundary,
               abs(startFrame - boundary) <= snapThreshold,
               boundary <= endFrame - minimumFrames {
                startFrame = boundary
                snappedEdgeCount += 1
            }
            if endFrame != boundary,
               abs(endFrame - boundary) <= snapThreshold,
               boundary >= startFrame + minimumFrames {
                endFrame = boundary
                snappedEdgeCount += 1
            }

            if startFrame != range.lowerBound || endFrame != range.upperBound {
                changedSegmentIDs.insert(segment.id)
                updated.append(
                    segment.updatingTiming(
                        start: FrameClockSync.time(for: startFrame, fps: fps),
                        end: FrameClockSync.time(for: endFrame, fps: fps)
                    )
                )
            } else {
                updated.append(segment)
            }
        }

        let reconciliation = snappedEdgeCount > 0
            ? reconcileSubtitleOverlapsCreatedByCutSnap(
                in: updated,
                changedSegmentIDs: changedSegmentIDs,
                originalRangesByID: originalRangesByID,
                fps: fps,
                minimumFrames: minimumFrames
            )
            : (subtitles: updated, mergedSubtitleCount: 0)
        let gapAlignment = subtitleCutGapAlignment(
            for: reconciliation.subtitles,
            additionalExactCutFrames: [boundary],
            alignsNearbyCutEdges: false
        )
        let totalSnappedEdgeCount = snappedEdgeCount + gapAlignment.changedEdgeCount
        guard totalSnappedEdgeCount > 0 || reconciliation.mergedSubtitleCount > 0 else {
            return .empty
        }
        let subtitleCountBeforeEdgeSnap = subtitles.count
        subtitles = SubtitleTimelineRows.renumber(gapAlignment.subtitles)
        logNLESubtitleMutation(
            reason: reconciliation.mergedSubtitleCount > 0
                ? "subtitle_merge_before_cut_edge_snap"
                : "subtitle_edge_snap",
            before: subtitleCountBeforeEdgeSnap
        )
        logAutomation(
            "subtitle_cut_boundary_alignment_completed",
            fields: [
                "boundary_frame": .int(boundary),
                "snapped_subtitle_edge_count": .int(totalSnappedEdgeCount),
                "merged_subtitle_count": .int(reconciliation.mergedSubtitleCount),
                "closed_short_gap_count": .int(gapAlignment.closedGapCount),
                "cut_exact_gap_count": .int(gapAlignment.cutAlignedGapCount),
                "vad_gap_count": .int(gapAlignment.vadAlignedGapCount),
                "midpoint_gap_count": .int(gapAlignment.midpointAlignedGapCount),
                "subtitle_source_revision": .int(subtitleSourceRevision),
                "status": .string("ok")
            ]
        )
        logSubtitleCutGapAlignment(
            gapAlignment,
            context: "progressive_cut_boundary_\(boundary)",
            mode: "progressive_clip_analysis"
        )
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        return CutBoundarySubtitleAlignmentResult(
            snappedEdgeCount: totalSnappedEdgeCount,
            mergedSubtitleCount: reconciliation.mergedSubtitleCount,
            closedGapCount: gapAlignment.closedGapCount
        )
    }

    private func reconcileSubtitleOverlapsCreatedByCutSnap(
        in subtitles: [SubtitleSegment],
        changedSegmentIDs: Set<UUID>,
        originalRangesByID: [UUID: ClosedRange<Int>],
        fps: Double,
        minimumFrames: Int
    ) -> (subtitles: [SubtitleSegment], mergedSubtitleCount: Int) {
        let orderedReal = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        var reconciled: [SubtitleSegment] = []
        reconciled.reserveCapacity(orderedReal.count)
        var removedIDs: Set<UUID> = []
        var mergedSubtitleCount = 0

        for candidate in orderedReal {
            guard let previous = reconciled.last else {
                reconciled.append(candidate)
                continue
            }
            let previousRange = FrameClockSync.segmentFrameRange(for: previous, fps: fps)
            let candidateRange = FrameClockSync.segmentFrameRange(for: candidate, fps: fps)
            let wasChanged = changedSegmentIDs.contains(previous.id)
                || changedSegmentIDs.contains(candidate.id)
            guard wasChanged, previousRange.upperBound > candidateRange.lowerBound else {
                reconciled.append(candidate)
                continue
            }

            if shouldMergeCutSnappedSubtitles(previous, candidate, fps: fps) {
                reconciled.removeLast()
                reconciled.append(
                    SubtitleSegment(
                        id: previous.id,
                        index: previous.index,
                        start: min(previous.start, candidate.start),
                        end: max(previous.end, candidate.end),
                        text: [previous.text, candidate.text]
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: " "),
                        speaker: previous.speaker ?? candidate.speaker,
                        speakerLineAssignments: previous.speakerLineAssignments
                            ?? candidate.speakerLineAssignments,
                        isGap: false,
                        source: previous.source ?? candidate.source
                    )
                )
                removedIDs.insert(candidate.id)
                mergedSubtitleCount += 1
                continue
            }

            // A long pair should not be merged into an unreadable caption. Revert
            // only the edge that introduced the overlap and preserve both rows.
            var resolvedCandidate = candidate
            if changedSegmentIDs.contains(candidate.id),
               let original = originalRangesByID[candidate.id],
               original.lowerBound >= previousRange.upperBound,
               original.upperBound >= original.lowerBound + minimumFrames {
                resolvedCandidate = candidate.updatingTiming(
                    start: FrameClockSync.time(for: original.lowerBound, fps: fps),
                    end: candidate.end
                )
            } else if changedSegmentIDs.contains(previous.id),
                      let original = originalRangesByID[previous.id],
                      original.upperBound <= candidateRange.lowerBound,
                      original.upperBound >= original.lowerBound + minimumFrames {
                reconciled[reconciled.count - 1] = previous.updatingTiming(
                    start: previous.start,
                    end: FrameClockSync.time(for: original.upperBound, fps: fps)
                )
            }
            reconciled.append(resolvedCandidate)
        }

        let replacementByID = Dictionary(uniqueKeysWithValues: reconciled.map { ($0.id, $0) })
        var result: [SubtitleSegment] = []
        result.reserveCapacity(max(0, subtitles.count - removedIDs.count))
        for segment in subtitles {
            if removedIDs.contains(segment.id) { continue }
            if let replacement = replacementByID[segment.id] {
                result.append(replacement)
            } else {
                result.append(segment)
            }
        }
        return (result, mergedSubtitleCount)
    }

    private func shouldMergeCutSnappedSubtitles(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment,
        fps: Double
    ) -> Bool {
        if let leftSpeaker = lhs.speaker,
           let rightSpeaker = rhs.speaker,
           leftSpeaker != rightSpeaker {
            return false
        }
        let leftCharacters = lhs.text.filter { !$0.isWhitespace }.count
        let rightCharacters = rhs.text.filter { !$0.isWhitespace }.count
        let leftFrames = FrameClockSync.segmentFrameRange(for: lhs, fps: fps).count
        let rightFrames = FrameClockSync.segmentFrameRange(for: rhs, fps: fps).count
        let microDurationFrames = max(1, FrameClockSync.frame(for: 0.3, fps: fps, mode: .ceil))
        return leftCharacters <= 4
            || rightCharacters <= 4
            || leftFrames <= microDurationFrames
            || rightFrames <= microDurationFrames
            || leftCharacters + rightCharacters <= 24
    }

    private func nleClipSplitIgnoredReason(clipID: String, splitFrame: Int) -> String {
        guard let clip = nleTimelineClips.first(where: { $0.id == clipID }) else {
            return "unknown_clip"
        }
        guard clip.sourceEndFrame - clip.sourceStartFrame >= 2 else {
            return "source_too_short"
        }
        if splitFrame <= clip.timelineStartFrame || splitFrame >= clip.timelineEndFrame {
            return "outside_clip_bounds"
        }
        return "unavailable"
    }
}
