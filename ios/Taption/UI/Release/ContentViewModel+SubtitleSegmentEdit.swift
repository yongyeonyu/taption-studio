import Foundation

/// Reorders one subtitle row while keeping the row's content, speaker
/// attribution and frame duration together. Only the affected span is
/// retimed: the original frame gaps between positions are retained and the
/// resulting span keeps the same outer frame bounds.
nonisolated enum SubtitleEditorRowReorderPolicy {
    struct Resolution: Equatable, Sendable {
        let subtitles: [SubtitleSegment]
        let affectedRange: Range<Int>
    }

    static func resolve(
        subtitles source: [SubtitleSegment],
        movingID: UUID,
        targetID: UUID,
        fps: Double
    ) -> Resolution? {
        guard movingID != targetID,
              let sourceIndex = source.firstIndex(where: { $0.id == movingID && !$0.isGap }),
              let targetIndex = source.firstIndex(where: { $0.id == targetID && !$0.isGap })
        else {
            return nil
        }

        let lowerBound = min(sourceIndex, targetIndex)
        let upperBound = max(sourceIndex, targetIndex)
        let affectedRange = lowerBound..<(upperBound + 1)
        let originalSlice = Array(source[affectedRange])
        guard originalSlice.allSatisfy({ !$0.isGap }) else {
            return nil
        }

        let frameRangesByID = Dictionary(uniqueKeysWithValues: originalSlice.map { segment in
            (
                segment.id,
                FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            )
        })
        let positionalGaps = zip(originalSlice, originalSlice.dropFirst()).map { previous, next in
            let previousRange = frameRangesByID[previous.id]!
            let nextRange = frameRangesByID[next.id]!
            return nextRange.lowerBound - previousRange.upperBound
        }

        var reordered = source
        let moving = reordered.remove(at: sourceIndex)
        reordered.insert(moving, at: targetIndex)

        var cursor = frameRangesByID[originalSlice[0].id]!.lowerBound
        var previousStart = cursor
        for offset in affectedRange {
            if offset > lowerBound {
                let requestedStart = cursor + positionalGaps[offset - lowerBound - 1]
                // Pathological nested overlaps can make a positional negative
                // gap larger than the newly preceding row. Keep array order
                // deterministic without hiding ordinary overlap warnings.
                cursor = max(previousStart, requestedStart)
            }
            let segment = reordered[offset]
            guard let originalRange = frameRangesByID[segment.id] else {
                return nil
            }
            let durationFrames = max(1, originalRange.upperBound - originalRange.lowerBound)
            let startFrame = max(0, cursor)
            let endFrame = startFrame + durationFrames
            reordered[offset] = segment.updatingTiming(
                startFrame: startFrame,
                endFrame: endFrame,
                fps: fps
            )
            previousStart = startFrame
            cursor = endFrame
        }

        return Resolution(subtitles: reordered, affectedRange: affectedRange)
    }
}

// MARK: - Subtitle Segment Edit Extension
extension ContentViewModel {
    func presentSubtitleWarningDetails(
        segmentID: UUID,
        displayIndex: Int,
        warningMessages: [String]
    ) {
        guard let message = SubtitleEditorRowWarningPresentation.statusMessage(
            displayIndex: displayIndex,
            warningMessages: warningMessages
        ) else {
            return
        }

        statusMessage = message
        logAutomation(
            "subtitle_warning_details_presented",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "display_index": .int(displayIndex),
                "warning_count": .int(warningMessages.count),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func reorderSubtitleEditorRow(movingID: UUID, targetID: UUID) -> Bool {
        let before = subtitles
        guard let resolution = SubtitleEditorRowReorderPolicy.resolve(
            subtitles: before,
            movingID: movingID,
            targetID: targetID,
            fps: canvasVideoState.normalizedFPS
        ), resolution.subtitles != before else {
            return false
        }

        subtitles = resolution.subtitles
        selectedSubtitleID = movingID
        registerSubtitleEdit(
            before: before,
            beforeRange: resolution.affectedRange,
            afterRange: resolution.affectedRange
        )
        markWhisperProgressiveInteractiveEditActive()
        statusMessage = AppUIStrings.subtitleRowReorderedMessage
        logAutomation(
            "subtitle_editor_row_reordered",
            fields: [
                "moving_segment_id": .string(movingID.uuidString),
                "target_segment_id": .string(targetID.uuidString),
                "affected_lower_index": .int(resolution.affectedRange.lowerBound),
                "affected_upper_index": .int(resolution.affectedRange.upperBound),
                "status": .string("ok")
            ]
        )
        return true
    }

    func updateSubtitleText(for segmentID: UUID, to newText: String) {
        guard let current = subtitle(for: segmentID) else { return }

        if current.isGap {
            guard !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return
            }
            let before = subtitles
            let newSegment = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                id: segmentID,
                index: nextSubtitlePersistentIndex(in: before),
                start: current.start,
                end: current.end,
                text: newText,
                source: SubtitleSegment.manualAddRowSource
            ))
            let insertionIndex = subtitles.firstIndex(where: { $0.start >= current.end }) ?? subtitles.count
            subtitles.insert(newSegment, at: insertionIndex)
            selectedSubtitleID = segmentID
            registerSubtitleEdit(
                before: before,
                beforeRange: insertionIndex..<insertionIndex,
                afterRange: insertionIndex..<(insertionIndex + 1)
            )
            markWhisperProgressiveInteractiveEditActive()
            statusMessage = AppUIStrings.subtitleTextEditedMessage
            logAutomation(
                "subtitle_text_edited",
                fields: [
                    "action": .string("edit_text"),
                    "surface": .string("subtitle_editor_text"),
                    "segment_id": .string(segmentID.uuidString),
                    "created_segment_id": .string(segmentID.uuidString),
                    "index": .int(newSegment.index),
                    "text_length": .int(newText.count),
                    "was_gap_conversion": .bool(true),
                    "status": .string("ok")
                ]
            )
            return
        }

        guard let index = subtitleIndex(for: segmentID) else { return }
        guard current.text != newText else { return }

        let before = subtitles
        let previousTimelineCache = timelineCache
        let previousPlaybackTimelineCache = playbackTimelineCacheSnapshot
        let previousScriptCache = scriptEditableSegmentsCache
        let previousSubtitleIndexCache = subtitleIndexByIDCache
        let previousSnapCandidateCache = playheadSnapCandidateCache
        subtitles[index] = preanalyzingSpeakerAvatarPerformance(
            in: current.updatingText(newText)
        )
        // R5 — a user edit supersedes the recognizer's confidence, so clear the
        // low-confidence review highlight for this row.
        whisperLowConfidenceSegmentIDs.remove(segmentID)
        installTextOnlyCaches(
            segmentID: segmentID,
            text: newText,
            previousTimelineCache: previousTimelineCache,
            previousPlaybackTimelineCache: previousPlaybackTimelineCache,
            previousScriptCache: previousScriptCache,
            previousSubtitleIndexCache: previousSubtitleIndexCache,
            previousSnapCandidateCache: previousSnapCandidateCache
        )
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
        markWhisperProgressiveInteractiveEditActive()
        statusMessage = AppUIStrings.subtitleTextEditedMessage
        logAutomation(
            "subtitle_text_edited",
            fields: [
                "action": .string("edit_text"),
                "surface": .string("subtitle_editor_text"),
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "text_length": .int(newText.count),
                "was_gap_conversion": .bool(false),
                "status": .string("ok")
            ]
        )
    }

    private func installTextOnlyCaches(
        segmentID: UUID,
        text: String,
        previousTimelineCache: TimelineCache?,
        previousPlaybackTimelineCache: TimelineCache?,
        previousScriptCache: ScriptEditableSegmentsCache?,
        previousSubtitleIndexCache: SubtitleIndexByIDCache?,
        previousSnapCandidateCache: PlayheadSnapCandidateCache?
    ) {
        // The commit-side `.textOnly` splice already installed the identical
        // patch from the same pre-edit cache under this revision. Re-patching
        // would copy the displayed/editor/timeline row arrays a second time for
        // a bit-identical result.
        let timelineCacheAlreadyPatchedByCommitSplice =
            timelineCache?.signature.sourceFingerprint == subtitleSourceRevision
        if !timelineCacheAlreadyPatchedByCommitSplice,
           let previousTimelineCache,
           let patched = previousTimelineCache.replacingText(
                segmentID: segmentID,
                text: text,
                sourceFingerprint: subtitleSourceRevision
           ) {
            timelineCache = patched
        }
        if let previousPlaybackTimelineCache,
           let patched = previousPlaybackTimelineCache.replacingText(
                segmentID: segmentID,
                text: text,
                sourceFingerprint: subtitleSourceRevision
           ) {
            playbackTimelineCacheSnapshot = patched
            playbackHasDeferredTimelineCacheInvalidation = false
            lastPlaybackActiveSubtitleProjection = nil
        }
        if let previousScriptCache,
           let index = previousScriptCache.indexByID[segmentID],
           previousScriptCache.segments.indices.contains(index) {
            var segments = previousScriptCache.segments
            segments[index] = segments[index].updatingText(text)
            scriptEditableSegmentsCache = ScriptEditableSegmentsCache(
                signature: subtitleSourceRevision,
                segments: segments,
                indexByID: previousScriptCache.indexByID
            )
        }
        // A text-only edit cannot reorder rows, so the previous id -> offset map is
        // still valid — but the revision has advanced, so re-stamp it (same pattern
        // as the script cache above). Without this the map would look stale and be
        // rebuilt on the next lookup.
        subtitleIndexByIDCache = previousSubtitleIndexCache.map {
            SubtitleIndexByIDCache(signature: subtitleSourceRevision, indexByID: $0.indexByID)
        }
        if let previousSnapCandidateCache {
            let previousSignature = previousSnapCandidateCache.signature
            playheadSnapCandidateCache = PlayheadSnapCandidateCache(
                signature: PlayheadSnapCandidateIndex.Signature(
                    subtitleFingerprint: subtitleSourceRevision,
                    speechRangeFingerprint: previousSignature.speechRangeFingerprint,
                    clipBoundaryFingerprint: previousSignature.clipBoundaryFingerprint,
                    cutCandidateFingerprint: previousSignature.cutCandidateFingerprint,
                    fpsMilliframe: previousSignature.fpsMilliframe
                ),
                index: previousSnapCandidateCache.index
            )
            playbackHasDeferredPlayheadSnapCandidateRefresh = false
        }
    }

    func updateSubtitleTiming(
        for segmentID: UUID,
        startText: String,
        endText: String,
        movesFollowingSegments: Bool = false
    ) {
        guard let current = subtitle(for: segmentID) else { return }
        let fps = videoState.normalizedFPS
        guard let newStart = SubtitleTimeEditing.parse(startText, fps: fps),
              let newEnd = SubtitleTimeEditing.parse(endText, fps: fps) else {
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

        if current.isGap {
            let before = subtitles
            let newSegment = SubtitleSegment(
                id: segmentID,
                index: nextSubtitlePersistentIndex(in: before),
                start: newStart,
                end: newEnd,
                text: "",
                source: SubtitleSegment.manualAddRowSource
            )
            let insertionIndex = subtitles.firstIndex(where: { $0.start >= current.end }) ?? subtitles.count
            subtitles.insert(newSegment, at: insertionIndex)
            selectedSubtitleID = segmentID
            registerSubtitleEdit(
                before: before,
                beforeRange: insertionIndex..<insertionIndex,
                afterRange: insertionIndex..<(insertionIndex + 1)
            )
            statusMessage = AppUIStrings.subtitleTimingEditedMessage
            logAutomation(
                "subtitle_timing_edited",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "index": .int(newSegment.index),
                    "start_sec": .double(newSegment.start),
                    "end_sec": .double(newSegment.end),
                    "status": .string("ok")
                ]
            )
            return
        }

        guard let index = subtitleIndex(for: segmentID) else { return }
        let currentSubtitle = subtitles[index]
        // Snap the parsed (centisecond-grid) edges onto the clip frame grid and
        // commit via the frame-native seam, which also enforces the >= 1 frame
        // minimum duration.
        let startFrame = FrameClockSync.frame(for: newStart, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: newEnd, fps: fps, mode: .nearest)

        if movesFollowingSegments {
            applySubtitleTimingRipple(index: index, requestedStartFrame: startFrame, fps: fps)
            return
        }

        let updated = currentSubtitle.updatingTiming(startFrame: startFrame, endFrame: endFrame, fps: fps)
        guard updated != currentSubtitle else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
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

    /// Owner M: moves the selected segment as a whole by the start-time delta
    /// (length preserved) and shifts every following segment by the same
    /// frame-quantised delta. Timing-only, so the existing splice path handles
    /// it; overlaps are allowed (surfaced by the existing overlap display) and
    /// the whole ripple registers as a single undo entry.
    private func applySubtitleTimingRipple(index: Int, requestedStartFrame: Int, fps: Double) {
        let currentSubtitle = subtitles[index]
        let currentStartFrame = FrameClockSync.frame(for: currentSubtitle.start, fps: fps, mode: .nearest)
        let currentEndFrame = FrameClockSync.frame(for: currentSubtitle.end, fps: fps, mode: .nearest)
        guard let move = SubtitleRippleTimingPolicy.move(
            currentStartFrame: currentStartFrame,
            currentEndFrame: currentEndFrame,
            requestedStartFrame: requestedStartFrame
        ) else { return }

        let before = subtitles
        subtitles[index] = currentSubtitle.updatingTiming(
            startFrame: move.movedStartFrame,
            endFrame: move.movedEndFrame,
            fps: fps
        )
        let deltaSeconds = FrameClockSync.time(for: move.deltaFrames, fps: fps)
        applyRippleShift(
            toFollowingSegments: &subtitles,
            startingAfterIndex: index,
            delta: deltaSeconds
        )
        selectedSubtitleID = currentSubtitle.id
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<before.count,
            afterRange: index..<subtitles.count
        )
        statusMessage = AppUIStrings.subtitleTimingEditedMessage
        logAutomation(
            "subtitle_timing_edited",
            fields: [
                "segment_id": .string(currentSubtitle.id.uuidString),
                "index": .int(currentSubtitle.index),
                "delta_frames": .int(move.deltaFrames),
                "ripple_shift_applied": .bool(true),
                "status": .string("ok")
            ]
        )
    }

    func addSubtitleRow() {
        let before = subtitles
        let nextIndex = nextSubtitlePersistentIndex(in: before)
        // Build the new row on the clip frame grid (preserving the prior 0.1 s
        // gap and 1.0 s default length as whole-frame counts) so the fabricated
        // timing does not persist off-grid seconds.
        let fps = canvasVideoState.normalizedFPS
        let prevEndFrame = subtitles.last.map {
            FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest)
        } ?? 0
        let gapFrames = subtitles.isEmpty
            ? 0
            : max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest))
        let defaultLengthFrames = max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest))
        let startFrame = prevEndFrame + gapFrames
        let endFrame = startFrame + defaultLengthFrames
        let start = FrameClockSync.time(for: startFrame, fps: fps)
        let end = FrameClockSync.time(for: endFrame, fps: fps)
        let newSegment = SubtitleSegment(
            index: nextIndex,
            start: start,
            end: end,
            text: AppUIStrings.newSubtitleText,
            source: SubtitleSegment.manualAddRowSource
        )
        subtitles.append(newSegment)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(
            before: before,
            beforeRange: before.count..<before.count,
            afterRange: before.count..<(before.count + 1)
        )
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
        let deletedIndex = before[index].index
        var updated = before
        // Owner-approved commercial-NLE UX candidate: ripple-delete (opt-in,
        // delete-only). Shift following segments earlier by the deleted span
        // *before* removing it so the hole closes; default-off contract keeps
        // the legacy simple remove.
        var rippleApplied = false
        if TimelineRippleEditPolicy.usesRippleOnDelete,
           let delta = TimelineRippleEditPolicy.deleteRippleDelta(
               deletedStart: targetSegment.start,
               deletedEnd: targetSegment.end
           ) {
            applyRippleShift(
                toFollowingSegments: &updated,
                startingAfterIndex: index,
                delta: delta
            )
            rippleApplied = true
        }
        updated.remove(at: index)
        let beforeRange = rippleApplied
            ? index..<before.count
            : index..<(index + 1)
        if rippleApplied {
            subtitles = updated
        } else {
            commitSubtitles(
                updated,
                replacingBeforeRange: beforeRange
            )
        }
        clearSubtitleTransientState(for: segmentID)
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            afterRange: rippleApplied
                ? index..<subtitles.count
                : index..<index
        )
        statusMessage = AppUIStrings.subtitleRowDeletedMessage
        logAutomation(
            "subtitle_row_deleted",
            fields: [
                "index": .int(deletedIndex),
                "remaining_count": .int(subtitles.count),
                "ripple_applied": .bool(rippleApplied),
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
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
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

    /// Owner (07-26): direct speaker assignment from the subtitle editor row's
    /// speaker badge picker. Sets exactly the picked speaker (or none) on the
    /// one targeted row — subtitle timing, text and row count never change —
    /// and records the change through the same undo history as the cycling
    /// `assignNextSpeaker` path.
    func assignSpeaker(
        _ speakerID: String?,
        to segmentID: UUID,
        lineIndex: Int? = nil,
        lineCount: Int? = nil
    ) {
        guard let index = subtitleIndex(for: segmentID),
              let current = editableSubtitle(for: segmentID) else { return }
        let normalizedSpeaker = SpeakerPresentation.normalizedStoredSpeaker(speakerID)
        let updated: SubtitleSegment
        if let lineIndex, let lineCount {
            // Semantic no-op guard: re-picking the line's current speaker must
            // not materialize the line-assignment array into a fake undo entry.
            let currentAssignments = current.resolvedSpeakerLineAssignments(lineCount: lineCount)
            let currentLineSpeaker = currentAssignments.indices.contains(lineIndex)
                ? currentAssignments[lineIndex]
                : nil
            guard SpeakerPresentation.normalizedStoredSpeaker(currentLineSpeaker) != normalizedSpeaker else {
                return
            }
            updated = current.updatingSpeakerLineAssignment(
                normalizedSpeaker,
                at: lineIndex,
                visibleLineCount: lineCount
            )
        } else {
            updated = current.updatingSpeaker(normalizedSpeaker)
        }
        guard updated != current else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
        statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
        logAutomation(
            "subtitle_speaker_assigned",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "speaker": .string(normalizedSpeaker ?? "none"),
                "line_index": .int(lineIndex ?? -1),
                "source": .string("speaker_picker"),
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

        subtitles = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<before.count,
            afterRange: index..<subtitles.count
        )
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

    func splitSubtitleSegment(
        segmentID: UUID,
        splitFrame requestedSplitFrame: Int,
        leftText rawLeftText: String,
        rightText rawRightText: String
    ) {
        guard let index = subtitleIndex(for: segmentID),
              subtitles.indices.contains(index),
              !subtitles[index].isGap else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }

        let fps = canvasVideoState.normalizedFPS
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        let current = subtitles[index]
        let startFrame = FrameTimeQuantizer.frame(for: current.start, rate: frameRate, mode: .nearest)
        let endFrame = max(
            startFrame + 1,
            FrameTimeQuantizer.frame(for: current.end, rate: frameRate, mode: .nearest)
        )
        let minimumFrames = max(
            1,
            FrameTimeQuantizer.frame(for: 0.1, rate: frameRate, mode: .ceil)
        )
        guard endFrame - startFrame >= minimumFrames * 2 else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }

        let isAlreadyNormalizedSingleLine = !rawLeftText.isEmpty
            && !rawLeftText.contains("\r")
            && !rawLeftText.contains("\n")
            && rawLeftText.first?.isWhitespace == false
            && rawLeftText.last?.isWhitespace == false
            && !rawLeftText.hasPrefix("-")
        let leftText = isAlreadyNormalizedSingleLine
            ? rawLeftText
            : splitTextWithoutLeadingDash(rawLeftText)
        let sharesRawText = rawRightText == rawLeftText
        let isLeadingSplit = leftText.isEmpty
        let isTrailingSplit = sharesRawText
            ? isLeadingSplit
            : rawRightText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if isLeadingSplit {
            let totalFrames = endFrame - startFrame
            if totalFrames >= minimumFrames * 2 {
                let splitFrame = max(startFrame + minimumFrames, min(endFrame - minimumFrames, requestedSplitFrame))
                let nextPersistentIndex = nextSubtitlePersistentIndex()
                let silence = SubtitleTimelineRows.silenceSegment(
                    startFrame: startFrame,
                    endFrame: splitFrame,
                    fps: fps,
                    index: current.index
                )
                let right = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                    index: nextPersistentIndex,
                    start: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
                    end: FrameTimeQuantizer.time(for: endFrame, rate: frameRate),
                    text: rawRightText,
                    speaker: current.speaker,
                    speakerLineAssignments: current.speakerLineAssignments,
                    speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
                    isGap: false,
                    source: current.source
                ))

                let before = subtitles
                var updated = before
                updated[index] = silence
                updated.insert(right, at: index + 1)
                commitSubtitles(
                    updated,
                    replacingBeforeRange: index..<(index + 1)
                )
                selectedSubtitleID = right.id
                registerSubtitleEdit(
                    before: before,
                    beforeRange: index..<(index + 1),
                    afterRange: index..<(index + 2)
                )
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
                let nextPersistentIndex = nextSubtitlePersistentIndex()

                let left = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                    id: current.id,
                    index: current.index,
                    start: FrameTimeQuantizer.time(for: startFrame, rate: frameRate),
                    end: FrameTimeQuantizer.time(for: leftEndFrame, rate: frameRate),
                    text: leftText,
                    speaker: current.speaker,
                    speakerLineAssignments: current.speakerLineAssignments,
                    speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
                    isGap: false,
                    source: current.source
                ))
                let silence = SubtitleTimelineRows.silenceSegment(
                    startFrame: leftEndFrame,
                    endFrame: silenceEndFrame,
                    fps: fps,
                    index: nextPersistentIndex
                )
                let right = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                    index: nextPersistentIndex + 1,
                    start: FrameTimeQuantizer.time(for: silenceEndFrame, rate: frameRate),
                    end: FrameTimeQuantizer.time(for: endFrame, rate: frameRate),
                    text: AppUIStrings.newSubtitleText,
                    speaker: current.speaker,
                    speakerLineAssignments: current.speakerLineAssignments,
                    speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
                    isGap: false,
                    source: current.source
                ))

                let before = subtitles
                var updated = before
                updated[index] = left
                updated.insert(contentsOf: [silence, right], at: index + 1)
                commitSubtitles(
                    updated,
                    replacingBeforeRange: index..<(index + 1)
                )
                selectedSubtitleID = right.id
                registerSubtitleEdit(
                    before: before,
                    beforeRange: index..<(index + 1),
                    afterRange: index..<(index + 3)
                )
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
        var rightText = sharesRawText
            ? leftText
            : splitTextWithoutLeadingDash(rawRightText)
        guard !leftText.isEmpty else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }
        if rightText.isEmpty {
            rightText = AppUIStrings.newSubtitleText
        }

        let before = subtitles
        let nextPersistentIndex = nextSubtitlePersistentIndex()
        let rawLeft = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: FrameTimeQuantizer.time(for: startFrame, rate: frameRate),
            end: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
            text: leftText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: false,
            source: current.source
        )
        let rawRight = SubtitleSegment(
            index: nextPersistentIndex,
            start: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
            end: FrameTimeQuantizer.time(for: endFrame, rate: frameRate),
            text: rightText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: false,
            source: current.source
        )
        // Reusing identical text keeps the already-computed avatar line
        // performance exact and removes analysis work from the input frame.
        // Text-changing splits retain the previous semantic behavior.
        let left = leftText == current.text
            ? rawLeft
            : preanalyzingSpeakerAvatarPerformance(in: rawLeft)
        let right = rightText == current.text
            ? rawRight
            : preanalyzingSpeakerAvatarPerformance(in: rawRight)
        // Build the count-changing document once at its final capacity. Copying
        // `before`, mutating one element and then inserting into an exact-size
        // COW buffer moved the 1,000-caption tail twice on the split callback.
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(before.count + 1)
        updated.append(contentsOf: before[..<index])
        updated.append(left)
        updated.append(right)
        updated.append(contentsOf: before[(index + 1)..<before.endIndex])
        let beforeRange = index..<(index + 1)
        commitSubtitles(updated, replacingBeforeRange: beforeRange)
        // The model now owns the committed array. Release this function's
        // second full reference before history/dirty-state publication; only
        // the exact replacement rows are needed from here.
        updated.removeAll(keepingCapacity: false)
        selectedSubtitleID = right.id
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            inserted: [left, right]
        )
        if statusMessage != AppUIStrings.subtitleSplitMessage {
            statusMessage = AppUIStrings.subtitleSplitMessage
        }
        // `subtitles` already published the ordered, revision-stamped
        // `subtitle_committed_presentation_published` record. Do not enqueue a
        // second split-only diagnostic from this input callback: Dispatch work
        // allocation occasionally made an otherwise bounded split miss the
        // 240 Hz tail budget. The committed packet retains the exact resulting
        // frame ranges and is the canonical cross-surface evidence.
    }
}
