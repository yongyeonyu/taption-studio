import Foundation
import Combine

// MARK: - Subtitle Edit & Undo & Autosave Extension
extension ContentViewModel {
        func subtitleIndexByIDCache(for subtitles: [SubtitleSegment]) -> SubtitleIndexByIDCache {
            let signature = Self.timelineSourceFingerprint(for: subtitles)
            if let cache = subtitleIndexByIDCache,
               cache.signature == signature {
                return cache
            }

            var indexByID: [UUID: Int] = [:]
            indexByID.reserveCapacity(subtitles.count)
            for (index, segment) in subtitles.enumerated() {
                indexByID[segment.id] = index
            }
            let cache = SubtitleIndexByIDCache(signature: signature, indexByID: indexByID)
            subtitleIndexByIDCache = cache
            return cache
        }

        func subtitleIndex(for segmentID: UUID) -> Int? {
            return subtitleIndexByIDCache(for: subtitles).indexByID[segmentID]
        }

        func subtitle(for segmentID: UUID) -> SubtitleSegment? {
            if let index = subtitleIndex(for: segmentID) {
                return subtitles[index]
            }
            return timelineSubtitles.first(where: { $0.id == segmentID })
        }

        func editableSubtitle(for segmentID: UUID) -> SubtitleSegment? {
            guard let segment = subtitle(for: segmentID) else { return nil }
            return segment.isGap ? nil : segment
        }

        func hasEditableSubtitleID(_ segmentID: UUID) -> Bool {
            guard let segment = subtitle(for: segmentID) else { return false }
            return !segment.isGap
        }

        func hasAnyEditableSegmentID(in segmentIDs: Set<UUID>) -> Bool {
            for segmentID in segmentIDs where hasEditableSubtitleID(segmentID) {
                return true
            }
            return false
        }

        func prioritizeErrorSegmentsForPanelDisplay(
            _ segments: [SubtitleSegment],
            overlappingSubtitleIDs: Set<UUID>
        ) -> [SubtitleSegment] {
            segments.sorted { lhs, rhs in
                if lhs.start != rhs.start {
                    return lhs.start < rhs.start
                }
                if lhs.end != rhs.end {
                    return lhs.end < rhs.end
                }
                let lhsHasError = !lhs.isGap && overlappingSubtitleIDs.contains(lhs.id)
                let rhsHasError = !rhs.isGap && overlappingSubtitleIDs.contains(rhs.id)
                if lhsHasError != rhsHasError {
                    return lhsHasError && !rhsHasError
                }
                if lhs.index != rhs.index {
                    return lhs.index < rhs.index
                }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }

        func displayedSubtitle(for segmentID: UUID) -> SubtitleSegment? {
            let cached = timelineDerivedState()
            guard let index = cached.displayedSubtitleIndexByID[segmentID] else { return nil }
            return cached.displayedSubtitles[index]
        }


        func undoSubtitleEdit() {
            guard let previousSubtitles = subtitleEditHistory.undo(current: subtitles) else {
                canUndoSubtitleEdit = false
                canRedoSubtitleEdit = subtitleEditHistory.canRedo
                subtitleEditHistoryFocusTarget = nil
                statusMessage = AppUIStrings.subtitleUndoUnavailableMessage
                logAutomation("subtitle_edit_undo_unavailable", fields: ["status": .string("empty")])
                return
            }

            let focusTarget = SubtitleEditHistoryFocusResolver.resolve(
                before: subtitles,
                after: previousSubtitles,
                fps: videoState.normalizedFPS,
                totalFrames: editableTimelineTotalFrames,
                preferredSelectedSubtitleID: selectedSubtitleID
            )
            subtitles = previousSubtitles
            selectedSubtitleID = focusTarget?.selectedSubtitleID
            canUndoSubtitleEdit = subtitleEditHistory.canUndo
            canRedoSubtitleEdit = subtitleEditHistory.canRedo
            subtitleEditHistoryFocusTarget = focusTarget
            refreshSubtitleUnsavedChanges()
            statusMessage = AppUIStrings.subtitleUndoAppliedMessage
            logAutomation(
                "subtitle_edit_undone",
                fields: [
                    "segment_count": .int(subtitles.count),
                    "remaining_undo_count": .int(subtitleEditHistory.undoSnapshots.count),
                    "remaining_redo_count": .int(subtitleEditHistory.redoSnapshots.count),
                    "status": .string("ok")
                ]
            )
        }

        func redoSubtitleEdit() {
            guard let nextSubtitles = subtitleEditHistory.redo(current: subtitles) else {
                canUndoSubtitleEdit = subtitleEditHistory.canUndo
                canRedoSubtitleEdit = false
                subtitleEditHistoryFocusTarget = nil
                statusMessage = AppUIStrings.subtitleRedoUnavailableMessage
                logAutomation("subtitle_edit_redo_unavailable", fields: ["status": .string("empty")])
                return
            }

            let focusTarget = SubtitleEditHistoryFocusResolver.resolve(
                before: subtitles,
                after: nextSubtitles,
                fps: videoState.normalizedFPS,
                totalFrames: editableTimelineTotalFrames,
                preferredSelectedSubtitleID: selectedSubtitleID
            )
            subtitles = nextSubtitles
            selectedSubtitleID = focusTarget?.selectedSubtitleID
            canUndoSubtitleEdit = subtitleEditHistory.canUndo
            canRedoSubtitleEdit = subtitleEditHistory.canRedo
            subtitleEditHistoryFocusTarget = focusTarget
            refreshSubtitleUnsavedChanges()
            statusMessage = AppUIStrings.subtitleRedoAppliedMessage
            logAutomation(
                "subtitle_edit_redone",
                fields: [
                    "segment_count": .int(subtitles.count),
                    "remaining_undo_count": .int(subtitleEditHistory.undoSnapshots.count),
                    "remaining_redo_count": .int(subtitleEditHistory.redoSnapshots.count),
                    "status": .string("ok")
                ]
            )
        }

        func registerSubtitleEdit(before: [SubtitleSegment]) {
            subtitleEditHistory.registerChange(before: before, after: subtitles)
            canUndoSubtitleEdit = subtitleEditHistory.canUndo
            canRedoSubtitleEdit = subtitleEditHistory.canRedo
            subtitleEditHistoryFocusTarget = nil
            refreshSubtitleUnsavedChanges()
        }

        func resetSubtitleSaveBaseline() {
            savedSubtitleBaseline = SubtitleSavedChangeBaseline(subtitles)
            savedSubtitleStyleBaseline = subtitleStyleSettings.normalized
            refreshSubtitleUnsavedChanges()
        }

        func refreshSubtitleUnsavedChanges() {
            unsavedSubtitleChanges = savedSubtitleBaseline.changes(in: subtitles)
            hasUnsavedSubtitleStyleChanges = subtitleStyleSettings.normalized != savedSubtitleStyleBaseline
            scheduleAutosaveBackupIfNeeded()
        }

        func updateSubtitleText(for segmentID: UUID, to newText: String) {
            guard let index = subtitleIndex(for: segmentID),
                  let current = subtitle(for: segmentID),
                  !current.isGap else { return }
            guard current.text != newText else { return }

            let before = subtitles
            subtitles[index] = current.updatingText(newText)
            selectedSubtitleID = segmentID
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleTextEditedMessage
            logAutomation(
                "subtitle_text_edited",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(current.index),
                    "text_length": .int(newText.count),
                    "status": .string("ok")
                ]
            )
        }

        func updateSubtitleTiming(for segmentID: UUID, startText: String, endText: String) {
            guard let index = subtitleIndex(for: segmentID),
                  let current = subtitle(for: segmentID),
                  !current.isGap else { return }
            guard let newStart = SubtitleTimeEditing.parse(startText),
                  let newEnd = SubtitleTimeEditing.parse(endText) else {
                statusMessage = AppUIStrings.subtitleTimingUpdateFailedMessage
                logAutomation(
                    "subtitle_timing_update_failed",
                    fields: [
                        "segment_id": .string(segmentID.uuidString),
                        "status": .string("invalid_input")
                    ]
                )
                return
            }

            let currentSubtitle = subtitles[index]
            let updated = currentSubtitle.updatingTiming(start: newStart, end: newEnd)
            guard updated != currentSubtitle else { return }

            let before = subtitles
            subtitles[index] = updated
            selectedSubtitleID = segmentID
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleTimingEditedMessage
            logAutomation(
                "subtitle_timing_edited",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(currentSubtitle.index),
                    "start_sec": .double(updated.start),
                    "end_sec": .double(updated.end),
                    "status": .string("ok")
                ]
            )
        }

        func addSubtitleRow() {
            let before = subtitles
            let nextIndex = subtitles.count + 1
            let start = (subtitles.last?.end ?? 0) + (subtitles.isEmpty ? 0 : 0.1)
            let end = max(start + 1.0, start + 0.1)
            let newSegment = SubtitleSegment(
                index: nextIndex,
                start: start,
                end: end,
                text: AppUIStrings.newSubtitleText,
                source: SubtitleSegment.manualAddRowSource
            )
            subtitles.append(newSegment)
            selectedSubtitleID = newSegment.id
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleRowAddedMessage
            logAutomation(
                "subtitle_row_added",
                fields: [
                    "index": .int(newSegment.index),
                    "start_sec": .double(newSegment.start),
                    "end_sec": .double(newSegment.end),
                    "text_length": .int(newSegment.text.count),
                    "status": .string("ok")
                ]
            )
        }

        func deleteSubtitleRow(for segmentID: UUID) {
            guard let targetSegment = subtitle(for: segmentID) else { return }

            if targetSegment.isGap {
                deleteSilenceSegment(targetSegment)
                return
            }

            guard let index = subtitleIndex(for: segmentID) else { return }

            let before = subtitles
            let deletedIndex = subtitles[index].index
            subtitles.remove(at: index)
            subtitles = subtitles.enumerated().map { offset, segment in
                SubtitleSegment(
                    id: segment.id,
                    index: offset + 1,
                    start: segment.start,
                    end: segment.end,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    isGap: segment.isGap,
                    source: segment.source
                )
            }
            if selectedSubtitleID == segmentID {
                selectedSubtitleID = nil
            }
            if voiceScriptState.selectedSegmentID == segmentID {
                voiceScriptState.selectedSegmentID = nil
            }
            voiceScriptState.clearRecording(for: segmentID)
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleRowDeletedMessage
            logAutomation(
                "subtitle_row_deleted",
                fields: [
                    "index": .int(deletedIndex),
                    "remaining_count": .int(subtitles.count),
                    "status": .string("ok")
                ]
            )
        }

        @discardableResult
        private func deleteIsolatedSilenceSegmentByAbsorbingNeighbors(_ silence: SubtitleSegment) -> Bool {
            guard silence.isGap,
                  let timelineIndex = timelineSubtitles.firstIndex(where: { $0.id == silence.id }),
                  timelineIndex > 0,
                  timelineIndex + 1 < timelineSubtitles.count else {
                return false
            }

            let leftNeighbor = timelineSubtitles[timelineIndex - 1]
            let rightNeighbor = timelineSubtitles[timelineIndex + 1]
            guard !leftNeighbor.isGap,
                  !rightNeighbor.isGap,
                  let leftIndex = subtitleIndex(for: leftNeighbor.id),
                  let rightIndex = subtitleIndex(for: rightNeighbor.id) else {
                return false
            }

            let fps = canvasVideoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest))
            guard endFrame > startFrame else { return false }

            let midpointFrame = startFrame + max(0, (endFrame - startFrame) / 2)
            let midpointTime = FrameClockSync.time(for: midpointFrame, fps: fps)

            let before = subtitles
            var updated = subtitles
            updated[leftIndex] = leftNeighbor.updatingTiming(
                start: leftNeighbor.start,
                end: midpointTime
            )
            updated[rightIndex] = rightNeighbor.updatingTiming(
                start: midpointTime,
                end: rightNeighbor.end
            )

            if let rawGapIndex = updated.firstIndex(where: { $0.id == silence.id }) {
                updated.remove(at: rawGapIndex)
            }

            subtitles = SubtitleTimelineRows.renumber(updated)
            if selectedSubtitleID == silence.id {
                selectedSubtitleID = nil
            }
            if voiceScriptState.selectedSegmentID == silence.id {
                voiceScriptState.selectedSegmentID = nil
            }
            voiceScriptState.clearRecording(for: silence.id)
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.silenceSegmentDeletedMessage
            logAutomation(
                "silence_segment_merged",
                fields: [
                    "index": .int(silence.index),
                    "midpoint_frame": .int(midpointFrame),
                    "remaining_count": .int(subtitles.count),
                    "mode": .string("absorb_neighbors"),
                    "status": .string("ok")
                ]
            )
            return true
        }

        func selectSubtitle(_ segmentID: UUID) {
            guard subtitle(for: segmentID) != nil else { return }
            selectedSubtitleID = segmentID
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = segmentID
            }
            logAutomation(
                "subtitle_row_selected",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "status": .string("ok")
                ]
            )
        }

        func selectSubtitleAndSyncPlayback(_ segmentID: UUID, preferredFrame: Int? = nil) {
            guard let segment = subtitle(for: segmentID) else { return }
            let fps = videoState.normalizedFPS
            let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            let upperPlayableFrame = max(segmentRange.lowerBound, segmentRange.upperBound - 1)
            let targetFrame = preferredFrame.map {
                min(max($0, segmentRange.lowerBound), upperPlayableFrame)
            } ?? segmentRange.lowerBound

            selectedSubtitleID = segmentID
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = segmentID
            }
            seek(toFrame: targetFrame, exact: true, clearsSelection: false)
            selectedSubtitleID = segmentID
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = segmentID
            }
            logAutomation(
                "subtitle_selection_playhead_synced",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(segment.index),
                    "target_frame": .int(targetFrame),
                    "status": .string("ok")
                ]
            )
        }

        func assignNextSpeaker(to segmentID: UUID, lineIndex: Int? = nil, lineCount: Int? = nil) {
            guard let index = subtitleIndex(for: segmentID),
                  let current = editableSubtitle(for: segmentID) else { return }
            let updated: SubtitleSegment
            let assignedSpeaker: String?

            if let lineIndex, let lineCount {
                let currentAssignments = current.resolvedSpeakerLineAssignments(lineCount: lineCount)
                let currentLineSpeaker = currentAssignments.indices.contains(lineIndex)
                    ? currentAssignments[lineIndex]
                    : nil
                let nextSpeaker = SpeakerPresentation.nextLineSpeakerID(after: currentLineSpeaker)
                assignedSpeaker = nextSpeaker
                updated = current.updatingSpeakerLineAssignment(
                    nextSpeaker,
                    at: lineIndex,
                    visibleLineCount: lineCount
                )
            } else {
                let nextSpeaker = SpeakerPresentation.nextSpeakerID(after: current.speaker)
                assignedSpeaker = nextSpeaker
                updated = current.updatingSpeaker(nextSpeaker)
            }
            guard updated != current else { return }

            let before = subtitles
            subtitles[index] = updated
            selectedSubtitleID = segmentID
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
            logAutomation(
                "subtitle_speaker_assigned",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(current.index),
                    "speaker": .string(assignedSpeaker ?? "none"),
                    "line_index": .int(lineIndex ?? -1),
                    "status": .string("ok")
                ]
            )
        }

        @discardableResult
        func applySubtitleDurationWithRipple(for segmentID: UUID, newDuration: TimeInterval) -> Bool {
            guard let index = subtitleIndex(for: segmentID),
                  let current = subtitle(for: segmentID),
                  !current.isGap else { return false }
            let minimumDuration = max(0.1, 1.0 / max(canvasVideoState.normalizedFPS, 1))
            let resolvedDuration = max(
                minimumDuration,
                newDuration.isFinite ? newDuration : minimumDuration
            )
            let currentDuration = max(minimumDuration, current.end - current.start)
            let delta = resolvedDuration - currentDuration
            guard abs(delta) > 0.0001 else { return false }

            let before = subtitles
            let updatedCurrent = current.updatingTiming(
                start: current.start,
                end: current.start + resolvedDuration
            )
            var updated = subtitles
            updated[index] = updatedCurrent

            applyRippleShift(
                toFollowingSegments: &updated,
                startingAfterIndex: index,
                delta: delta
            )

            subtitles = SubtitleTimelineRows.renumber(updated)
            selectedSubtitleID = segmentID
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleTimingEditedMessage
            logAutomation(
                "subtitle_duration_ripple_applied",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(current.index),
                    "delta_sec": .double(delta),
                    "new_duration_sec": .double(resolvedDuration),
                    "status": .string("ok")
                ]
            )
            return true
        }

        func splitSilenceSegment(_ silence: SubtitleSegment, splitFrame requestedSplitFrame: Int? = nil) {
            guard silence.isGap else { return }
            let fps = videoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
            guard endFrame - startFrame >= 2 else { return }

            let splitFrame: Int
            if let requestedSplitFrame,
               requestedSplitFrame > startFrame,
               requestedSplitFrame < endFrame {
                splitFrame = requestedSplitFrame
            } else if videoState.currentFrame > startFrame, videoState.currentFrame < endFrame {
                splitFrame = videoState.currentFrame
            } else {
                splitFrame = startFrame + max(1, (endFrame - startFrame) / 2)
            }

            let before = subtitles
            let left = SubtitleTimelineRows.silenceSegment(
                startFrame: startFrame,
                endFrame: splitFrame,
                fps: fps,
                index: silence.index
            )
            let right = SubtitleTimelineRows.silenceSegment(
                startFrame: splitFrame,
                endFrame: endFrame,
                fps: fps,
                index: silence.index + 1
            )

            // 설계적 결정: 분할된 무음 세그먼트(isGap = true)의 경계 및 시간 정보를 저장 데이터에 보존하기 위해,
            // subtitles 배열에 명시적으로 추가합니다. 이는 UI 리프레시나 내보내기 시 무결하게 처리됩니다.
            if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
                subtitles.remove(at: existingIndex)
            }
            subtitles.append(contentsOf: [left, right])
            subtitles = SubtitleTimelineRows.renumber(subtitles)
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.silenceSegmentSplitMessage
            logAutomation(
                "silence_segment_split",
                fields: [
                    "start_frame": .int(startFrame),
                    "split_frame": .int(splitFrame),
                    "end_frame": .int(endFrame),
                    "status": .string("ok")
                ]
            )
        }

        func deleteSilenceSegment(_ silence: SubtitleSegment) {
            guard silence.isGap else { return }
            if deleteIsolatedSilenceSegmentByAbsorbingNeighbors(silence) {
                return
            }
            guard let index = subtitles.firstIndex(where: { $0.id == silence.id }) else { return }

            let precedingGap = (index > 0 && subtitles[index - 1].isGap) ? subtitles[index - 1] : nil
            let succeedingGap = (index + 1 < subtitles.count && subtitles[index + 1].isGap) ? subtitles[index + 1] : nil

            guard precedingGap != nil || succeedingGap != nil else {
                return
            }

            let before = subtitles
            var updated = subtitles

            if let prec = precedingGap, let succ = succeedingGap {
                let mergedGap = SubtitleSegment(
                    id: prec.id,
                    index: prec.index,
                    start: prec.start,
                    end: succ.end,
                    text: "",
                    speaker: nil,
                    speakerLineAssignments: nil,
                    isGap: true,
                    source: prec.source
                )
                updated.remove(at: index + 1)
                updated.remove(at: index)
                updated[index - 1] = mergedGap
            } else if let prec = precedingGap {
                let mergedGap = SubtitleSegment(
                    id: prec.id,
                    index: prec.index,
                    start: prec.start,
                    end: silence.end,
                    text: "",
                    speaker: nil,
                    speakerLineAssignments: nil,
                    isGap: true,
                    source: prec.source
                )
                updated.remove(at: index)
                updated[index - 1] = mergedGap
            } else if let succ = succeedingGap {
                let mergedGap = SubtitleSegment(
                    id: silence.id,
                    index: silence.index,
                    start: silence.start,
                    end: succ.end,
                    text: "",
                    speaker: nil,
                    speakerLineAssignments: nil,
                    isGap: true,
                    source: silence.source
                )
                updated.remove(at: index + 1)
                updated[index] = mergedGap
            }

            subtitles = updated.enumerated().map { offset, segment in
                SubtitleSegment(
                    id: segment.id,
                    index: offset + 1,
                    start: segment.start,
                    end: segment.end,
                    text: segment.text,
                    speaker: segment.speaker,
                    speakerLineAssignments: segment.speakerLineAssignments,
                    isGap: segment.isGap,
                    source: segment.source
                )
            }
            if selectedSubtitleID == silence.id {
                selectedSubtitleID = nil
            }
            if voiceScriptState.selectedSegmentID == silence.id {
                voiceScriptState.selectedSegmentID = nil
            }
            voiceScriptState.clearRecording(for: silence.id)
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.silenceSegmentDeletedMessage
            logAutomation(
                "silence_segment_merged",
                fields: [
                    "index": .int(silence.index),
                    "remaining_count": .int(subtitles.count),
                    "status": .string("ok")
                ]
            )
        }

        func splitSubtitleSegment(
            segmentID: UUID,
            splitFrame requestedSplitFrame: Int,
            leftText rawLeftText: String,
            rightText rawRightText: String
        ) {
            guard let index = subtitles.firstIndex(where: { $0.id == segmentID && !$0.isGap }) else {
                statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
                return
            }

            let fps = canvasVideoState.normalizedFPS
            let current = subtitles[index]
            let startFrame = FrameClockSync.frame(for: current.start, fps: fps, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: current.end, fps: fps, mode: .nearest))
            let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
            guard endFrame - startFrame >= minimumFrames * 2 else {
                statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
                return
            }

            let leftText = splitTextWithoutLeadingDash(rawLeftText)
            let isLeadingSplit = leftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let isTrailingSplit = rawRightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            if isLeadingSplit {
                let totalFrames = endFrame - startFrame
                if totalFrames >= minimumFrames * 2 {
                    let splitFrame = max(startFrame + minimumFrames, min(endFrame - minimumFrames, requestedSplitFrame))
                    let silence = SubtitleTimelineRows.silenceSegment(
                        startFrame: startFrame,
                        endFrame: splitFrame,
                        fps: fps,
                        index: current.index
                    )
                    let right = SubtitleSegment(
                        index: current.index + 1,
                        start: FrameClockSync.time(for: splitFrame, fps: fps),
                        end: FrameClockSync.time(for: endFrame, fps: fps),
                        text: rawRightText,
                        speaker: current.speaker,
                        speakerLineAssignments: current.speakerLineAssignments,
                        isGap: false,
                        source: current.source
                    )

                    let before = subtitles
                    subtitles[index] = silence
                    subtitles.insert(right, at: index + 1)
                    subtitles = SubtitleTimelineRows.renumber(subtitles)
                    selectedSubtitleID = right.id
                    registerSubtitleEdit(before: before)
                    statusMessage = AppUIStrings.subtitleSplitMessage
                    logAutomation(
                        "subtitle_segment_split_with_leading_silence",
                        fields: [
                            "segment_id": .string(segmentID.uuidString),
                            "start_frame": .int(startFrame),
                            "split_frame": .int(splitFrame),
                            "end_frame": .int(endFrame),
                            "status": .string("ok")
                        ]
                    )
                    return
                }
            }

            if isTrailingSplit {
                let totalFrames = endFrame - startFrame
                if totalFrames >= minimumFrames * 3 {
                    let leftFrames = max(minimumFrames, Int(Double(totalFrames) * 0.6))
                    let silenceFrames = max(minimumFrames, Int(Double(totalFrames) * 0.2))

                    let leftEndFrame = startFrame + leftFrames
                    let silenceEndFrame = leftEndFrame + silenceFrames

                    let left = SubtitleSegment(
                        id: current.id,
                        index: current.index,
                        start: FrameClockSync.time(for: startFrame, fps: fps),
                        end: FrameClockSync.time(for: leftEndFrame, fps: fps),
                        text: leftText,
                        speaker: current.speaker,
                        speakerLineAssignments: current.speakerLineAssignments,
                        isGap: false,
                        source: current.source
                    )
                    let silence = SubtitleTimelineRows.silenceSegment(
                        startFrame: leftEndFrame,
                        endFrame: silenceEndFrame,
                        fps: fps,
                        index: current.index + 1
                    )
                    let right = SubtitleSegment(
                        index: current.index + 2,
                        start: FrameClockSync.time(for: silenceEndFrame, fps: fps),
                        end: FrameClockSync.time(for: endFrame, fps: fps),
                        text: AppUIStrings.newSubtitleText,
                        speaker: current.speaker,
                        speakerLineAssignments: current.speakerLineAssignments,
                        isGap: false,
                        source: current.source
                    )

                    let before = subtitles
                    subtitles[index] = left
                    subtitles.insert(contentsOf: [silence, right], at: index + 1)
                    subtitles = SubtitleTimelineRows.renumber(subtitles)
                    selectedSubtitleID = right.id
                    registerSubtitleEdit(before: before)
                    statusMessage = AppUIStrings.subtitleSplitMessage
                    logAutomation(
                        "subtitle_segment_split_with_silence",
                        fields: [
                            "segment_id": .string(segmentID.uuidString),
                            "start_frame": .int(startFrame),
                            "left_end_frame": .int(leftEndFrame),
                            "silence_end_frame": .int(silenceEndFrame),
                            "end_frame": .int(endFrame),
                            "status": .string("ok")
                        ]
                    )
                    return
                }
            }

            let splitFrame = max(startFrame + minimumFrames, min(endFrame - minimumFrames, requestedSplitFrame))
            var rightText = splitTextWithoutLeadingDash(rawRightText)
            guard !leftText.isEmpty else {
                statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
                return
            }
            if rightText.isEmpty {
                rightText = AppUIStrings.newSubtitleText
            }

            let before = subtitles
            let left = SubtitleSegment(
                id: current.id,
                index: current.index,
                start: FrameClockSync.time(for: startFrame, fps: fps),
                end: FrameClockSync.time(for: splitFrame, fps: fps),
                text: leftText,
                speaker: current.speaker,
                speakerLineAssignments: current.speakerLineAssignments,
                isGap: false,
                source: current.source
            )
            let right = SubtitleSegment(
                index: current.index + 1,
                start: FrameClockSync.time(for: splitFrame, fps: fps),
                end: FrameClockSync.time(for: endFrame, fps: fps),
                text: rightText,
                speaker: current.speaker,
                speakerLineAssignments: current.speakerLineAssignments,
                isGap: false,
                source: current.source
            )

            subtitles[index] = left
            subtitles.insert(right, at: index + 1)
            subtitles = SubtitleTimelineRows.renumber(subtitles)
            selectedSubtitleID = right.id
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.subtitleSplitMessage
            logAutomation(
                "subtitle_segment_split",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "start_frame": .int(startFrame),
                    "split_frame": .int(splitFrame),
                    "end_frame": .int(endFrame),
                    "left_text_length": .int(leftText.count),
                    "right_text_length": .int(rightText.count),
                    "status": .string("ok")
                ]
            )
        }

        func addSubtitleFromSilenceSegment(_ silence: SubtitleSegment) {
            guard silence.isGap else { return }
            let before = subtitles
            let newSegment = SubtitleSegment(
                index: silence.index,
                start: silence.start,
                end: silence.end,
                text: AppUIStrings.newSubtitleText
            )

            // 무음 분할(splitSilenceSegment)로 인해 이미 subtitles에
            // isGap=true인 무음 세그먼트가 영구 상태로 들어가 있던 경우 덮어쓰고,
            // 동적으로 가상 합성되어 리스트에만 존재하던 갭인 경우 append합니다.
            if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
                subtitles[existingIndex] = newSegment
            } else {
                subtitles.append(newSegment)
            }
            subtitles = SubtitleTimelineRows.renumber(subtitles)
            selectedSubtitleID = newSegment.id
            registerSubtitleEdit(before: before)
            statusMessage = AppUIStrings.silenceSegmentAddedMessage
            logAutomation(
                "silence_segment_added_as_subtitle",
                fields: [
                    "start_sec": .double(silence.start),
                    "end_sec": .double(silence.end),
                    "status": .string("ok")
                ]
            )
        }
}
