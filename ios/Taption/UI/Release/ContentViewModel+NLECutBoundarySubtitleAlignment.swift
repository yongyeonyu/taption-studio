import Foundation

extension ContentViewModel {
    /// Enabling the switch after analysis is an explicit edit of the current
    /// document. Active analysis retains its own timing/undo transaction.
    func alignCurrentSubtitlesToExistingCutsAfterEnablingAutoSnap() {
        let skipReason: String?
        if cutBoundaryDetectionTask != nil
            || progressiveClipAnalysisEditSnapshot != nil
            || whisperUserRecognitionTask != nil
            || sourceSubtitleRecognitionTask != nil
            || autoCaptionDefersCutAlignmentUntilBothComplete {
            skipReason = "analysis_in_progress"
        } else if isSubtitleEditingSessionActive || isNLEClipReorderPreviewSessionActive {
            skipReason = "edit_in_progress"
        } else if !subtitleAutoSnapToCutEnabled {
            skipReason = "disabled"
        } else {
            skipReason = nil
        }
        if let skipReason {
            logAutomation("subtitle_auto_snap_existing_cuts", fields: [
                "status": .string("skipped"), "reason": .string(skipReason)
            ])
            return
        }

        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        )
        // Project endpoints alone do not establish an analyzed cut.
        let cuts = exactSubtitleAlignmentCutFrames().filter { $0 > 0 && $0 < totalFrames }
        guard !cuts.isEmpty, subtitles.contains(where: { !$0.isGap }) else {
            logAutomation("subtitle_auto_snap_existing_cuts", fields: [
                "status": .string("skipped"),
                "reason": .string(cuts.isEmpty ? "no_cuts" : "no_subtitles")
            ])
            return
        }

        let before = subtitles
        let fps = currentImportedSubtitleNormalizationFPS
        let result = SubtitleCutGapAlignmentPolicy.align(
            before,
            fps: fps,
            totalFrames: totalFrames,
            exactCutFrames: cuts,
            speechRanges: [],
            nearbyCutSnapThresholdFrames: max(1, FrameClockSync.frame(
                for: 3.0, fps: fps, mode: .floor
            )),
            alignsNonCutGaps: false
        )
        guard result.didChange else {
            logAutomation("subtitle_auto_snap_existing_cuts", fields: [
                "status": .string("unchanged"), "cut_count": .int(cuts.count)
            ])
            return
        }

        // Stage source overlays before publishing, so projection cannot undo
        // the snap and each consumer receives one canonical visible revision.
        let writeBack = applySourceSubtitleWriteBackIfNeeded(before: before, after: result.subtitles)
        if writeBack?.projectionApplied != true {
            subtitles = result.subtitles
        }
        registerSubtitleEditAfterSourceWriteBack(before: before, overlayCommit: writeBack?.overlayCommit)
        logSubtitleCutGapAlignment(result, context: "subtitle_auto_snap_enabled", mode: "existing_cuts")
        logAutomation("subtitle_auto_snap_existing_cuts", fields: [
            "status": .string("applied"),
            "cut_count": .int(cuts.count),
            "changed_edge_count": .int(result.changedEdgeCount),
            "subtitle_revision": .int(subtitleSourceRevision)
        ])
    }

    struct CutBoundarySubtitleAlignmentResult {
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
    func snapSubtitleEdgesToNLEClipBoundary(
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
        let snapThreshold = max(1, FrameClockSync.frame(for: 3.0, fps: fps, mode: .floor))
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
        guard totalSnappedEdgeCount > 0 || reconciliation.mergedSubtitleCount > 0
                || gapAlignment.didChange else {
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
        // A cut snap must never delete a subtitle boundary. If two nearby
        // captions independently snap onto the same cut, keep both rows and
        // revert only the edge that introduced the overlap below.
        let mergedSubtitleCount = 0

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

            // Revert only the edge that introduced the overlap and preserve
            // both rows, their text, identities, and speaker assignments.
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
        result.reserveCapacity(subtitles.count)
        for segment in subtitles {
            if let replacement = replacementByID[segment.id] {
                result.append(replacement)
            } else {
                result.append(segment)
            }
        }
        return (result, mergedSubtitleCount)
    }
}
