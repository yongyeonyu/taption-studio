import Foundation
import Combine

// MARK: - Subtitle Merge & Overwrite & Selection Extension
extension ContentViewModel {
    func mergeSubtitleSegments(leftSegmentID: UUID, rightSegmentID: UUID) {
        mergeSubtitleSegments(
            leftSegmentID: leftSegmentID,
            rightSegmentID: rightSegmentID,
            proposal: nil,
            mergeStyle: .singleLine
        )
    }

    private func normalizedMultiLineMergeText(_ texts: [String]) -> String {
        texts
            .map { normalizedMergeText([$0]) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private func mergedLineMetadata(
        from segments: [SubtitleSegment],
        mergeStyle: SubtitleMergeStyle,
        primary: SubtitleSegment,
        secondary: SubtitleSegment?
    ) -> (speakerLineAssignments: [String?]?, speakerAvatarLinePerformances: [SpeakerAvatarCuePerformance?]?) {
        guard mergeStyle == .multiLine else {
            return (
                primary.speakerLineAssignments ?? secondary?.speakerLineAssignments,
                primary.speakerAvatarLinePerformances ?? secondary?.speakerAvatarLinePerformances
            )
        }

        // Multi-line merge emits one normalized display line per non-empty
        // source cue. Preserve each cue's line-zero metadata at the matching
        // output line, including nil slots between populated entries.
        let contributingSegments = segments.filter {
            !normalizedMergeText([$0.text]).isEmpty
        }
        let hasLineAssignments = contributingSegments.contains {
            $0.speakerLineAssignments?.contains(where: { $0 != nil }) == true
        }
        let assignments: [String?]? = hasLineAssignments
            ? contributingSegments.map {
                $0.speakerLineAssignments?.first ?? $0.speaker
            }
            : nil
        let hasAvatarPerformances = contributingSegments.contains {
            $0.speakerAvatarPerformance(at: 0) != nil
        }
        let performances: [SpeakerAvatarCuePerformance?]? = hasAvatarPerformances
            ? contributingSegments.map { $0.speakerAvatarPerformance(at: 0) }
            : nil
        return (assignments, performances)
    }

    private func mergedSubtitleFrameRange(
        for segments: [SubtitleSegment]
    ) -> SubtitleBoundaryFrameRange? {
        let ranges = SubtitleBoundaryAdjustment.frameRangesByID(
            from: segments,
            fps: videoState.normalizedFPS
        )
        return SubtitleSegmentInteractionEngineAdapter.mergedRange(
            segments.compactMap { ranges[$0.id] }
        )
    }

    private func renumberedSubtitles(
        replacing selectedIDs: Set<UUID>,
        with merged: SubtitleSegment
    ) -> [SubtitleSegment] {
        guard !selectedIDs.isEmpty else {
            return preservingSubtitlePersistentIndices(subtitles + [merged], basedOn: subtitles)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(max(1, subtitles.count - selectedIDs.count + 1))
        var didInsertMergedSegment = false

        for segment in subtitles {
            if selectedIDs.contains(segment.id) {
                if !didInsertMergedSegment {
                    updated.append(merged)
                    didInsertMergedSegment = true
                }
            } else {
                updated.append(segment)
            }
        }

        if !didInsertMergedSegment {
            updated.append(merged)
        }
        return preservingSubtitlePersistentIndices(updated, basedOn: subtitles)
    }

    /// Bounded equivalent of `renumberedSubtitles` for a two-row merge: when
    /// the document is already in timeline order and the merged row keeps that
    /// order locally, the general re-sort/re-index pass would return exactly
    /// this splice. Returns nil otherwise so the caller keeps the general path.
    private func splicedMergeSubtitles(
        _ before: [SubtitleSegment],
        replacing range: Range<Int>,
        with merged: SubtitleSegment
    ) -> [SubtitleSegment]? {
        guard range.count >= 2,
              SubtitleTimelineRows.areSortedByStartTime(before) else {
            return nil
        }
        var replacement: [SubtitleSegment] = [merged]
        for offset in (range.lowerBound + 1)..<(range.upperBound - 1) {
            replacement.append(before[offset])
        }
        var updated = before
        updated.replaceSubrange(range, with: replacement)
        let windowLower = max(0, range.lowerBound - 1)
        let windowUpper = min(updated.count, range.lowerBound + replacement.count + 1)
        guard SubtitleTimelineRows.areSortedByStartTime(
            Array(updated[windowLower..<windowUpper])
        ) else {
            return nil
        }
        return updated
    }

    func mergeSubtitleSegments(_ proposal: SubtitleSegmentMergeProposal, mergeStyle: SubtitleMergeStyle = .singleLine) {
        if proposal.presentation == .silenceNeighbor {
            mergeSilenceNeighbor(proposal)
            return
        }
        let ordered = orderedRealSubtitleSegments(withIDs: proposal.selectedSegmentIDs)
        guard ordered.count >= 2 else { return }

        let before = subtitles
        let primary = ordered.first(where: { $0.id == proposal.keepSegmentID }) ?? ordered[0]
        let secondary = ordered.first(where: { $0.id != primary.id })
        let mergedText = mergeStyle == .singleLine
            ? normalizedMergeText(ordered.map { $0.text })
            : normalizedMultiLineMergeText(ordered.map { $0.text })
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != primary.id }

        if !proposal.previewSubtitles.isEmpty,
           let keepIndex = proposal.previewSubtitles.firstIndex(where: { $0.id == proposal.keepSegmentID && !$0.isGap }) {
            var previewRows = proposal.previewSubtitles
            let keep = previewRows[keepIndex]
            let lineMetadata = mergedLineMetadata(
                from: ordered,
                mergeStyle: mergeStyle,
                primary: keep,
                secondary: secondary
            )
            let mergedFrameRange = mergedSubtitleFrameRange(for: ordered)
            let originalStart = mergedFrameRange.map {
                FrameClockSync.time(
                    for: $0.startFrame,
                    fps: videoState.normalizedFPS
                )
            } ?? ordered.map(\.start).min() ?? keep.start
            let originalEnd = mergedFrameRange.map {
                FrameClockSync.time(
                    for: $0.endFrame,
                    fps: videoState.normalizedFPS
                )
            } ?? ordered.map(\.end).max() ?? keep.end
            previewRows[keepIndex] = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                id: keep.id,
                index: keep.index,
                start: originalStart,
                end: originalEnd,
                text: mergedText.isEmpty ? keep.text : mergedText,
                speaker: keep.speaker ?? secondary?.speaker,
                speakerLineAssignments: lineMetadata.speakerLineAssignments,
                speakerAvatarLinePerformances: lineMetadata.speakerAvatarLinePerformances,
                isGap: false,
                source: keep.source ?? secondary?.source
            ))
            syncVoiceScriptRecordingState(
                replacing: primary.id,
                removing: removedSegmentIDs
            )
            if let fitted = SubtitleTimelineRows.fittingStoredSilenceRows(
                in: previewRows,
                fps: videoState.normalizedFPS
            ) {
                previewRows = fitted
            }
            subtitles = preservingSubtitlePersistentIndices(previewRows, basedOn: before)
        } else {
            mergeSubtitleSegments(
                leftSegmentID: proposal.mergeSegmentIDs.left,
                rightSegmentID: proposal.mergeSegmentIDs.right,
                proposal: proposal,
                mergeStyle: mergeStyle
            )
            return
        }

        selectedSubtitleID = proposal.keepSegmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = proposal.keepSegmentID
        }
        registerSubtitleEdit(
            before: before,
            changedSegmentIDs: Set(proposal.coveredSegmentIDs + [proposal.keepSegmentID])
        )
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields: [String: AutomationLogValue] = [
            "left_segment_id": .string(proposal.mergeSegmentIDs.left.uuidString),
            "right_segment_id": .string(proposal.mergeSegmentIDs.right.uuidString),
            "merged_segment_id": .string(proposal.keepSegmentID.uuidString),
            "selection_count": .int(proposal.selectionCount),
            "status": .string("ok")
        ]
        fields["target"] = .string(proposal.target.rawValue)
        fields["dragged_segment_id"] = .string(proposal.draggedSegmentID.uuidString)
        fields["covered_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
        fields["covered_segment_count"] = .int(proposal.coveredSegmentIDs.count)
        fields["proposed_start_frame"] = .int(proposal.proposedStartFrame)
        fields["proposed_end_frame"] = .int(proposal.proposedEndFrame)
        fields["presentation"] = .string(proposal.presentation.rawValue)
        fields["merge_style"] = .string(mergeStyle.rawValue)
        fields.merge(AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal), uniquingKeysWith: { _, new in new })
        logAutomation(
            "subtitle_segments_merged",
            fields: fields
        )
    }

    private func mergeSilenceNeighbor(_ proposal: SubtitleSegmentMergeProposal) {
        // Re-resolve against the live projection: a popup must not commit old
        // frame ranges after another edit changed either of its target rows.
        guard let currentProposal = SubtitleSegmentMergeProposal.resolveForKeyboardMerge(
            from: timelineSubtitles,
            segmentID: proposal.draggedSegmentID,
            target: proposal.target,
            fps: videoState.normalizedFPS,
            totalFrames: videoState.totalFrames
        ), currentProposal == proposal,
              let keep = subtitle(for: proposal.keepSegmentID) else { return }
        let before = subtitles
        let merged = keep.updatingTiming(
            start: FrameClockSync.time(for: proposal.proposedStartFrame, fps: videoState.normalizedFPS),
            end: FrameClockSync.time(for: proposal.proposedEndFrame, fps: videoState.normalizedFPS)
        )
        let updated = renumberedSubtitles(
            replacing: Set(proposal.selectedSegmentIDs),
            with: merged
        )
        guard commitSubtitleDragRows(
            updated,
            before: before,
            rowsAlreadyPreservePersistentIndices: true
        ) else { return }
        syncVoiceScriptRecordingState(
            replacing: keep.id,
            removing: proposal.coveredSegmentIDs
        )
        selectedSubtitleID = merged.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = merged.id
        }
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["merged_segment_id"] = .string(merged.id.uuidString)
        fields["merged_is_gap"] = .bool(merged.isGap)
        fields["status"] = .string("ok")
        logAutomation("silence_segment_merged", fields: fields)
    }

    func mergeSubtitleSegments(
        leftSegmentID: UUID,
        rightSegmentID: UUID,
        proposal: SubtitleSegmentMergeProposal?,
        mergeStyle: SubtitleMergeStyle = .singleLine
    ) {
        let leftOffset = subtitleIndex(for: leftSegmentID)
        let rightOffset = subtitleIndex(for: rightSegmentID)
        // SUB927P245: both rows resolve through the cached id index, so the
        // two-row merge no longer scans the whole document to find them.
        let candidates: [SubtitleSegment]
        if let leftOffset, let rightOffset, leftOffset != rightOffset {
            candidates = [subtitles[leftOffset], subtitles[rightOffset]]
        } else {
            candidates = subtitles.filter { $0.id == leftSegmentID || $0.id == rightSegmentID }
        }
        let ordered = candidates
            .filter { !$0.isGap && ($0.id == leftSegmentID || $0.id == rightSegmentID) }
            .sorted { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
        guard ordered.count == 2 else { return }

        let before = subtitles
        let left = ordered[0]
        let right = ordered[1]
        let primary = proposal
            .flatMap { proposal in ordered.first(where: { $0.id == proposal.keepSegmentID }) }
            ?? left
        let secondary = ordered.first(where: { $0.id != primary.id }) ?? right
        let removedSegmentIDs = [left.id, right.id].filter { $0 != primary.id }
        let lineMetadata = mergedLineMetadata(
            from: ordered,
            mergeStyle: mergeStyle,
            primary: primary,
            secondary: secondary
        )
        let mergedFrameRange = mergedSubtitleFrameRange(for: ordered)
        let mergedStart = mergedFrameRange.map {
            FrameClockSync.time(
                for: $0.startFrame,
                fps: videoState.normalizedFPS
            )
        } ?? min(left.start, right.start)
        let mergedEnd = mergedFrameRange.map {
            FrameClockSync.time(
                for: $0.endFrame,
                fps: videoState.normalizedFPS
            )
        } ?? max(left.end, right.end)
        let mergedText = mergeStyle == .singleLine
            ? normalizedMergeText([left.text, right.text])
            : normalizedMultiLineMergeText([left.text, right.text])
        let merged = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
            id: primary.id,
            index: primary.index,
            start: min(mergedStart, mergedEnd),
            end: max(mergedStart, mergedEnd),
            text: mergedText.isEmpty ? primary.text : mergedText,
            speaker: primary.speaker ?? secondary.speaker,
            speakerLineAssignments: lineMetadata.speakerLineAssignments,
            speakerAvatarLinePerformances: lineMetadata.speakerAvatarLinePerformances,
            isGap: false,
            source: primary.source ?? secondary.source
        ))

        let selectedIDs = Set([left.id, right.id])
        let lowerOffset: Int
        let upperOffset: Int
        if let leftOffset, let rightOffset, leftOffset != rightOffset {
            lowerOffset = min(leftOffset, rightOffset)
            upperOffset = max(leftOffset, rightOffset)
        } else {
            let affectedOffsets = before.indices.filter {
                selectedIDs.contains(before[$0].id)
            }
            guard let lower = affectedOffsets.min(),
                  let upper = affectedOffsets.max() else {
                return
            }
            lowerOffset = lower
            upperOffset = upper
        }
        let beforeRange = lowerOffset..<(upperOffset + 1)
        syncVoiceScriptRecordingState(
            replacing: primary.id,
            removing: removedSegmentIDs
        )
        let updated = splicedMergeSubtitles(
            before,
            replacing: beforeRange,
            with: merged
        ) ?? renumberedSubtitles(
            replacing: selectedIDs,
            with: merged
        )
        // SEGEDT1130: a stored silence row between the two subtitles is now
        // inside the merged one and goes with them. It sits inside
        // `beforeRange`, so the replacement script still describes the edit.
        let fitted = SubtitleTimelineRows.fittingStoredSilenceRows(
            in: updated,
            fps: videoState.normalizedFPS
        )
        let committed = fitted ?? updated
        commitSubtitles(committed, replacingBeforeRange: beforeRange)
        selectedSubtitleID = merged.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = merged.id
        }
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            afterRange: lowerOffset..<(lowerOffset + beforeRange.count - (before.count - committed.count))
        )
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields: [String: AutomationLogValue] = [
            "left_segment_id": .string(leftSegmentID.uuidString),
            "right_segment_id": .string(rightSegmentID.uuidString),
            "merged_segment_id": .string(merged.id.uuidString),
            "status": .string("ok")
        ]
        if let proposal {
            fields["target"] = .string(proposal.target.rawValue)
            fields["dragged_segment_id"] = .string(proposal.draggedSegmentID.uuidString)
            fields["covered_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
            fields["proposed_start_frame"] = .int(proposal.proposedStartFrame)
            fields["proposed_end_frame"] = .int(proposal.proposedEndFrame)
            fields["presentation"] = .string(proposal.presentation.rawValue)
            fields["merge_style"] = .string(mergeStyle.rawValue)
            fields.merge(AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal), uniquingKeysWith: { _, new in new })
        }
        logAutomation(
            "subtitle_segments_merged",
            fields: fields
        )
    }

    func deleteCoveredSubtitleSegment(_ proposal: SubtitleSegmentMergeProposal) {
        guard proposal.allowsOverwrite else { return }
        if proposal.presentation == .overwriteSweep,
           let expectedRevision = proposal.sourceRevision {
            let currentRanges = SubtitleBoundaryAdjustment.frameRangesByID(
                from: subtitles,
                fps: videoState.normalizedFPS
            )
            let currentRevision = SubtitleSegmentUXSourceRevision.resolve(
                source: subtitles,
                sourceFrameRanges: currentRanges
            )
            guard currentRevision == expectedRevision else {
                var staleFields = AutomationLogger.proposalFields(
                    prefix: "proposal",
                    proposal: proposal
                )
                staleFields["actual_source_revision"] = .string(
                    String(currentRevision)
                )
                staleFields["status"] = .string("stale_source_revision")
                logAutomation(
                    "subtitle_overwrite_commit_rejected",
                    fields: staleFields
                )
                return
            }
        }
        let before = subtitles
        if usesSourceSubtitleStructure,
           latestSourceSubtitleProjection != nil {
            guard let staged = stagedSourceBackedOverwrite(
                proposal: proposal,
                before: before
            ) else {
                return
            }
            guard commitSubtitleDragRows(staged.rows, before: before) else {
                var failedFields = AutomationLogger.proposalFields(
                    prefix: "proposal",
                    proposal: proposal
                )
                failedFields["status"] = .string(
                    "source_projection_failed_closed"
                )
                logAutomation(
                    "subtitle_overwrite_commit_rejected",
                    fields: failedFields
                )
                return
            }
            finalizeSubtitleOverwrite(
                proposal: proposal,
                before: before,
                removedSegmentIDs: staged.removedSegmentIDs
            )
            return
        }
        let removedSegmentIDs: [UUID]
        var boundedEditRanges: (before: Range<Int>, after: Range<Int>)?
        if !proposal.previewSubtitles.isEmpty,
           proposal.previewSubtitles.contains(where: { $0.id == proposal.keepSegmentID && !$0.isGap }) {
            subtitles = preservingSubtitlePersistentIndices(
                normalizedOverwritePreviewSubtitles(for: proposal),
                basedOn: before
            )
            removedSegmentIDs = proposal.coveredSegmentIDs.filter { $0 != proposal.keepSegmentID }
        } else {
            guard let keepIndex = subtitleIndex(for: proposal.keepSegmentID),
                  before.indices.contains(keepIndex),
                  !before[keepIndex].isGap else {
                return
            }
            let coveredIDs = Set(proposal.coveredSegmentIDs)
            guard coveredIDs.contains(where: { id in
                id != proposal.keepSegmentID
                    && subtitleIndex(for: id).map {
                        before.indices.contains($0) && !before[$0].isGap
                    } == true
            }) else {
                return
            }

            let fps = videoState.normalizedFPS
            let keep = before[keepIndex]
            let retained = SubtitleSegment(
                id: keep.id,
                index: keep.index,
                start: FrameClockSync.time(for: proposal.proposedStartFrame, fps: fps),
                end: FrameClockSync.time(for: proposal.proposedEndFrame, fps: fps),
                text: keep.text,
                speaker: keep.speaker,
                speakerLineAssignments: keep.speakerLineAssignments,
                speakerAvatarLinePerformances: keep.speakerAvatarLinePerformances,
                isGap: false,
                source: keep.source
            )
            let affectedIDs = coveredIDs.union([keep.id])
            let affectedOffsets = affectedIDs.compactMap { segmentID in
                subtitleIndex(for: segmentID)
            }
            let lowerBound = affectedOffsets.min() ?? keepIndex
            let upperBound = (affectedOffsets.max() ?? keepIndex) + 1
            let affectedRange = lowerBound..<upperBound
            if affectedOffsets.count == affectedRange.count {
                // Materialize the smaller post-delete document once at its
                // final capacity. Copy-on-write followed by replaceSubrange
                // first copied the 1,000-caption source buffer and then shifted
                // its suffix inside the input callback.
                var updated: [SubtitleSegment] = []
                updated.reserveCapacity(before.count - affectedRange.count + 1)
                updated.append(contentsOf: before[..<affectedRange.lowerBound])
                updated.append(retained)
                updated.append(contentsOf: before[affectedRange.upperBound...])
                if SubtitleTimelineRows.areSortedByStartTime(updated) {
                    commitSubtitles(
                        updated,
                        replacingBeforeRange: affectedRange
                    )
                    boundedEditRanges = (
                        before: affectedRange,
                        after: lowerBound..<(lowerBound + 1)
                    )
                } else {
                    subtitles = preservingSubtitlePersistentIndices(
                        updated,
                        basedOn: before
                    )
                }
            } else {
                subtitles = preservingSubtitlePersistentIndices(
                    before.filter {
                        !coveredIDs.contains($0.id) && $0.id != keep.id
                    } + [retained],
                    basedOn: before
                )
            }
            removedSegmentIDs = Array(coveredIDs)
        }

        if let boundedEditRanges {
            registerSubtitleEdit(
                before: before,
                beforeRange: boundedEditRanges.before,
                afterRange: boundedEditRanges.after
            )
        } else {
            registerSubtitleEdit(
                before: before,
                changedSegmentIDs: Set(proposal.coveredSegmentIDs + [proposal.keepSegmentID])
            )
        }
        finalizeSubtitleOverwrite(
            proposal: proposal,
            before: before,
            removedSegmentIDs: removedSegmentIDs
        )
    }

    private func stagedSourceBackedOverwrite(
        proposal: SubtitleSegmentMergeProposal,
        before: [SubtitleSegment]
    ) -> (rows: [SubtitleSegment], removedSegmentIDs: [UUID])? {
        if !proposal.previewSubtitles.isEmpty,
           proposal.previewSubtitles.contains(where: {
               $0.id == proposal.keepSegmentID && !$0.isGap
           }) {
            return (
                preservingSubtitlePersistentIndices(
                    normalizedOverwritePreviewSubtitles(for: proposal),
                    basedOn: before
                ),
                proposal.coveredSegmentIDs.filter {
                    $0 != proposal.keepSegmentID
                }
            )
        }
        guard let keep = before.first(where: {
            $0.id == proposal.keepSegmentID && !$0.isGap
        }) else {
            return nil
        }
        let coveredIDs = Set(proposal.coveredSegmentIDs)
        guard coveredIDs.contains(where: { id in
            id != proposal.keepSegmentID
                && before.contains(where: { $0.id == id && !$0.isGap })
        }) else {
            return nil
        }
        let retained = SubtitleSegment(
            id: keep.id,
            index: keep.index,
            start: FrameClockSync.time(
                for: proposal.proposedStartFrame,
                fps: videoState.normalizedFPS
            ),
            end: FrameClockSync.time(
                for: proposal.proposedEndFrame,
                fps: videoState.normalizedFPS
            ),
            text: keep.text,
            speaker: keep.speaker,
            speakerLineAssignments: keep.speakerLineAssignments,
            speakerAvatarLinePerformances: keep.speakerAvatarLinePerformances,
            isGap: false,
            source: keep.source
        )
        let staged = before.filter {
            !coveredIDs.contains($0.id) && $0.id != keep.id
        } + [retained]
        return (
            preservingSubtitlePersistentIndices(staged, basedOn: before),
            Array(coveredIDs)
        )
    }

    private func finalizeSubtitleOverwrite(
        proposal: SubtitleSegmentMergeProposal,
        before: [SubtitleSegment],
        removedSegmentIDs: [UUID]
    ) {
        if removedSegmentIDs.contains(where: { segmentID in
            voiceScriptState.recordedSegmentIDs.contains(segmentID)
                || voiceScriptState.recordingArtifactsBySegmentID[segmentID] != nil
                || voiceScriptState.archivedRecordingArtifactsBySegmentID[segmentID] != nil
                || voiceScriptState.recordingSegmentID == segmentID
                || voiceScriptState.selectedSegmentID == segmentID
        }) {
            syncVoiceScriptRecordingState(
                replacing: proposal.keepSegmentID,
                removing: removedSegmentIDs
            )
        }
        if selectedSubtitleID != proposal.keepSegmentID {
            selectedSubtitleID = proposal.keepSegmentID
        }
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = proposal.keepSegmentID
        }
        if statusMessage != AppUIStrings.subtitleSegmentOverwriteAppliedMessage {
            statusMessage = AppUIStrings.subtitleSegmentOverwriteAppliedMessage
        }
        // Boundary overwrites are a high-frequency commit path. Keep the
        // behavior-relevant fields but avoid serializing the proposal's full
        // duplicate ID payload on the input frame; long-press diagnostics keep
        // their full record for interaction audits.
        var fields = proposal.presentation == .boundary
            ? [String: AutomationLogValue]()
            : AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["keep_segment_id"] = .string(proposal.keepSegmentID.uuidString)
        fields["deleted_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
        if proposal.presentation != .boundary {
            fields["deleted_segment_ids"] = .string(AutomationLogger.idList(removedSegmentIDs))
            fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(proposal.coveredSegmentIDs))
        }
        fields["deleted_segment_count"] = .int(proposal.coveredSegmentIDs.count)
        fields["selection_count"] = .int(proposal.selectionCount)
        fields["target"] = .string(proposal.target.rawValue)
        fields["presentation"] = .string(proposal.presentation.rawValue)
        fields["used_preview_subtitles"] = .bool(!proposal.previewSubtitles.isEmpty)
        fields["before_count"] = .int(before.count)
        fields["after_count"] = .int(subtitles.count)
        fields["status"] = .string("ok")
        logAutomation(
            "subtitle_segment_overwrite_applied",
            fields: fields
        )
    }

    func deleteSubtitleMergeProposal(_ proposal: SubtitleSegmentMergeProposal) {
        guard proposal.allowsDelete else { return }
        let targetIDs = proposal.coveredSegmentIDs
        guard !targetIDs.isEmpty else { return }
        guard targetIDs.contains(where: { id in subtitles.contains(where: { $0.id == id && !$0.isGap }) }) else { return }

        let before = subtitles
        subtitles.removeAll { targetIDs.contains($0.id) }
        if let selectedSubtitleID, targetIDs.contains(selectedSubtitleID) {
            self.selectedSubtitleID = nil
        }
        syncVoiceScriptRecordingState(
            replacing: nil,
            removing: targetIDs
        )
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSelectionDeletedMessage
        var fields = AutomationLogger.proposalFields(prefix: "proposal", proposal: proposal)
        fields["deleted_segment_id"] = .string(proposal.deleteSegmentID.uuidString)
        fields["deleted_segment_ids"] = .string(AutomationLogger.idList(targetIDs))
        fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(targetIDs))
        fields["deleted_segment_count"] = .int(targetIDs.count)
        fields["selection_count"] = .int(proposal.selectionCount)
        fields["target"] = .string(proposal.target.rawValue)
        fields["presentation"] = .string(proposal.presentation.rawValue)
        fields["before_count"] = .int(before.count)
        fields["after_count"] = .int(subtitles.count)
        fields["status"] = .string("ok")
        logAutomation(
            "subtitle_merge_proposal_deleted",
            fields: fields
        )
    }

    func mergeSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState, mergeStyle: SubtitleMergeStyle = .singleLine) {
        let ordered = orderedRealSubtitleSelection(for: selection)
        guard ordered.count >= 2 else { return }

        let before = subtitles
        let anchor = ordered.first(where: { $0.id == selection.anchorSegmentID }) ?? ordered[0]
        let fallback = ordered.first(where: { $0.id != anchor.id })
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != anchor.id }
        let lineMetadata = mergedLineMetadata(
            from: ordered,
            mergeStyle: mergeStyle,
            primary: anchor,
            secondary: fallback
        )
        let fps = videoState.normalizedFPS
        let selectionRange = SubtitleBoundaryFrameRange(
            startFrame: selection.startFrame,
            endFrame: selection.endFrame
        )
        let mergedFrameRange = SubtitleSegmentInteractionEngineAdapter.mergedRange(
            [selectionRange]
        ) ?? selectionRange
        let mergedText = mergeStyle == .singleLine
            ? normalizedMergeText(ordered.map(\.text))
            : normalizedMultiLineMergeText(ordered.map(\.text))
        let merged = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
            id: anchor.id,
            index: anchor.index,
            start: FrameClockSync.time(for: mergedFrameRange.startFrame, fps: fps),
            end: FrameClockSync.time(for: mergedFrameRange.endFrame, fps: fps),
            text: mergedText.isEmpty ? anchor.text : mergedText,
            speaker: anchor.speaker ?? fallback?.speaker,
            speakerLineAssignments: lineMetadata.speakerLineAssignments,
            speakerAvatarLinePerformances: lineMetadata.speakerAvatarLinePerformances,
            isGap: false,
            source: anchor.source ?? fallback?.source
        ))

        let selectedIDs = Set(selection.selectedSegmentIDs)
        subtitles = renumberedSubtitles(
            replacing: selectedIDs,
            with: merged
        )

        syncVoiceScriptRecordingState(
            replacing: anchor.id,
            removing: removedSegmentIDs
        )
        selectedSubtitleID = merged.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = merged.id
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentsMergedMessage
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["merged_segment_id"] = .string(merged.id.uuidString)
        fields["anchor_segment_id"] = .string(selection.anchorSegmentID.uuidString)
        fields["selection_count"] = .int(selection.selectionCount)
        fields["target_segment_id"] = .string(selection.targetSegmentID?.uuidString ?? "")
        fields["presentation"] = .string("segmentLongPressSelection")
        fields["merge_style"] = .string(mergeStyle.rawValue)
        fields["removed_segment_ids"] = .string(AutomationLogger.idList(removedSegmentIDs))
        fields["before_count"] = .int(before.count)
        fields["after_count"] = .int(subtitles.count)
        fields["status"] = .string("ok")
        logAutomation("subtitle_segments_merged", fields: fields)
    }

    func overwriteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        let ordered = orderedRealSubtitleSelection(for: selection)
        guard let anchor = ordered.first(where: { $0.id == selection.anchorSegmentID }) ?? ordered.first else {
            return
        }
        guard ordered.count >= 2 || selection.selectionCount >= 2 else { return }

        let before = subtitles
        let fps = videoState.normalizedFPS
        let removedSegmentIDs = ordered
            .map { $0.id }
            .filter { $0 != anchor.id }
        let retained = SubtitleSegment(
            id: anchor.id,
            index: anchor.index,
            start: FrameClockSync.time(for: selection.startFrame, fps: fps),
            end: FrameClockSync.time(for: selection.endFrame, fps: fps),
            text: anchor.text,
            speaker: anchor.speaker,
            speakerLineAssignments: anchor.speakerLineAssignments,
            speakerAvatarLinePerformances: anchor.speakerAvatarLinePerformances,
            isGap: false,
            source: anchor.source
        )

        let selectedIDs = Set(selection.selectedSegmentIDs)
        subtitles = preservingSubtitlePersistentIndices(
            subtitles.filter { !selectedIDs.contains($0.id) } + [retained],
            basedOn: before
        )

        syncVoiceScriptRecordingState(
            replacing: anchor.id,
            removing: removedSegmentIDs
        )
        selectedSubtitleID = retained.id
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = retained.id
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSegmentOverwriteAppliedMessage
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["keep_segment_id"] = .string(selection.anchorSegmentID.uuidString)
        fields["deleted_segment_ids"] = .string(AutomationLogger.idList(removedSegmentIDs))
        fields["overwritten_segment_ids"] = .string(AutomationLogger.idList(removedSegmentIDs))
        fields["deleted_segment_count"] = .int(max(0, selection.selectionCount - 1))
        fields["selection_count"] = .int(selection.selectionCount)
        fields["presentation"] = .string("segmentLongPressSelection")
        fields["before_count"] = .int(before.count)
        fields["after_count"] = .int(subtitles.count)
        fields["status"] = .string("ok")
        logAutomation("subtitle_segment_overwrite_applied", fields: fields)
    }

    private func normalizedOverwritePreviewSubtitles(
        for proposal: SubtitleSegmentMergeProposal
    ) -> [SubtitleSegment] {
        let coveredIDs = Set(proposal.coveredSegmentIDs)
        let fps = videoState.normalizedFPS
        let proposedStart = FrameClockSync.time(for: proposal.proposedStartFrame, fps: fps)
        let proposedEnd = FrameClockSync.time(for: proposal.proposedEndFrame, fps: fps)
        return proposal.previewSubtitles.compactMap { segment in
            guard !segment.isGap else { return nil }
            if segment.id == proposal.keepSegmentID {
                return SubtitleSegment(
                    id: segment.id,
                    index: segment.index,
                    start: min(proposedStart, proposedEnd),
                    end: max(proposedStart, proposedEnd),
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                    isGap: false,
                    source: segment.source
                )
            }
            return coveredIDs.contains(segment.id) ? nil : segment
        }
    }

    func deleteSubtitleSelection(_ selection: SubtitleSegmentSelectionActionState) {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        guard !selectedIDs.isEmpty else { return }
        let realSelectionCount = subtitles.filter { selectedIDs.contains($0.id) && !$0.isGap }.count
        guard realSelectionCount > 0 else { return }

        let before = subtitles
        subtitles.removeAll { selectedIDs.contains($0.id) }
        syncVoiceScriptRecordingState(
            replacing: nil,
            removing: Array(selectedIDs)
        )
        if let selectedSubtitleID, selectedIDs.contains(selectedSubtitleID) {
            self.selectedSubtitleID = nil
        }
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleSelectionDeletedMessage
        var fields = AutomationLogger.selectionFields(prefix: "selection", selection: selection)
        fields["deleted_segment_ids"] = .string(AutomationLogger.idList(Array(selectedIDs)))
        fields["real_selection_count"] = .int(realSelectionCount)
        fields["selection_count"] = .int(selection.selectionCount)
        fields["before_count"] = .int(before.count)
        fields["after_count"] = .int(subtitles.count)
        fields["status"] = .string("ok")
        logAutomation("subtitle_selection_deleted", fields: fields)
    }
}
