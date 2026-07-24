import Foundation

extension ContentViewModel {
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
}
