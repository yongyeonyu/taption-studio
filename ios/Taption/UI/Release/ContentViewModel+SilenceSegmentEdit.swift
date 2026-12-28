import Foundation

// MARK: - Silence Segment Edit Extension
extension ContentViewModel {
    /// Resolve in projected order, write only the touched span in stored order.
    /// A transient recognition placeholder is owned by its running job.
    private func isPendingRecognitionGap(_ row: SubtitleSegment) -> Bool {
        row.source == Self.whisperProgressivePlaceholderSourceLabel
            && whisperProgressivePlaceholderSegmentIDs.contains(row.id)
    }

    private func currentVacancy(_ request: SubtitleSegment, allowRebuiltID: Bool = false) -> SubtitleSegment? {
        guard request.isGap, let stored = storedStripRow(request), stored.isGap else { return nil }
        let rows = timelineSubtitles
        let fps = canvasVideoState.normalizedFPS
        let range = FrameClockSync.segmentFrameRange(for: stored, fps: fps)
        func matches(_ row: SubtitleSegment) -> Bool {
            row.isGap && FrameClockSync.segmentFrameRange(for: row, fps: fps) == range
        }
        if let exact = rows.first(where: { $0.id == stored.id }) {
            return matches(exact) && !isPendingRecognitionGap(exact) ? exact : nil
        }
        guard allowRebuiltID else { return nil }
        let matching = rows.filter(matches)
        guard matching.count == 1, let row = matching.first, !isPendingRecognitionGap(row) else { return nil }
        return row
    }

    func deleteSilenceSegment(_ request: SubtitleSegment) {
        guard let target = currentVacancy(request, allowRebuiltID: true) else { return }
        let rows = timelineSubtitles
        guard let position = rows.firstIndex(where: { $0.id == target.id }) else { return }
        let fps = canvasVideoState.normalizedFPS
        func frame(_ time: TimeInterval) -> Int { SubtitleTimeEditing.signedFrame(for: time, fps: fps) }
        func touches(_ a: SubtitleSegment, _ b: SubtitleSegment) -> Bool { frame(a.end) == frame(b.start) }

        // An old empty cue embedded in a synthesized hole must not become
        // a stop point. Preserve explicit seams created by splitting/trimming.
        let before = subtitles
        func authoredBoundary(_ row: SubtitleSegment) -> Bool {
            row.storedAsGap && subtitleIndex(for: row.id) != nil
        }
        var lo = position
        var hi = position
        while lo > 0, rows[lo - 1].isGap, touches(rows[lo - 1], rows[lo]),
              !authoredBoundary(rows[lo]), !authoredBoundary(rows[lo - 1]) {
            lo -= 1
        }
        while hi + 1 < rows.count, rows[hi + 1].isGap, touches(rows[hi], rows[hi + 1]),
              !authoredBoundary(rows[hi]), !authoredBoundary(rows[hi + 1]) {
            hi += 1
        }
        let left = lo > 0 ? rows[lo - 1] : nil
        let right = hi + 1 < rows.count ? rows[hi + 1] : nil
        guard left.map({ touches($0, rows[lo]) }) ?? true,
              right.map({ touches(rows[hi], $0) }) ?? true,
              !rows[lo...hi].contains(where: isPendingRecognitionGap) else { return }

        let start = frame(rows[lo].start)
        let end = frame(rows[hi].end)
        let survivor: SubtitleSegment
        let newStart: Int
        let newEnd: Int
        let mode: String
        if let left, left.isGap {
            guard !isPendingRecognitionGap(left) else { return }
            survivor = subtitleIndex(for: left.id) == nil ? target : left
            newStart = frame(left.start)
            newEnd = end
            mode = "merge_previous_gap"
        } else if let right, right.isGap {
            guard !isPendingRecognitionGap(right) else { return }
            survivor = subtitleIndex(for: right.id) == nil ? target : right
            newStart = start
            newEnd = frame(right.end)
            mode = "merge_next_gap"
        } else if let left {
            survivor = left
            newStart = frame(left.start)
            newEnd = end
            mode = "absorb_previous_subtitle"
        } else if let right {
            survivor = right
            newStart = start
            newEnd = frame(right.end)
            mode = "absorb_next_subtitle"
        } else {
            return
        }

        guard newEnd > newStart, let keep = subtitleIndex(for: survivor.id) else { return }
        let removed = rows[lo...hi].compactMap { row -> Int? in
            row.id == survivor.id ? nil : subtitleIndex(for: row.id)
        }
        let lower = min(keep, removed.min() ?? keep)
        let upper = max(keep, removed.max() ?? keep) + 1
        guard upper - lower == removed.count + 1 else { return }
        var updated = before
        let replacement = before[keep].updatingSignedTiming(startFrame: newStart, endFrame: newEnd, fps: fps)
        updated.replaceSubrange(lower..<upper, with: [replacement])
        commitSubtitles(updated, replacingBeforeRange: lower..<upper)
        for row in rows[lo...hi] where row.id != replacement.id {
            clearSubtitleTransientState(for: row.id)
        }
        registerSubtitleEdit(before: before, beforeRange: lower..<upper, afterRange: lower..<(lower + 1))
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation("silence_segment_merged", fields: [
            "action": .string("delete"), "surface": .string("silence_segment_row"),
            "segment_id": .string(target.id.uuidString), "index": .int(target.index),
            "count_before": .int(before.count), "count_after": .int(updated.count),
            "start_frame": .int(start), "end_frame": .int(end),
            "ripple_delta_frames": .int(0), "remaining_count": .int(updated.count),
            "mode": .string(mode), "status": .string("ok")
        ])
    }

    func splitSilenceSegment(_ silence: SubtitleSegment, splitFrame requestedSplitFrame: Int? = nil) {
        // The strip hands a drawn row and a drawn split frame; the document holds
        // stored ones, and the playhead is drawn too. Translate all three so the
        // guard and the two new rows describe one timeline.
        guard let silence = currentVacancy(silence) else { return }
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        guard endFrame - startFrame >= 2 else { return }

        let storedFrame: (Int) -> Int = { drawn in
            self.storedStripFrame(
                drawn,
                anchoredAt: self.nleTimelineDisplay.displayFrame(forTimelineFrame: startFrame),
                storedAnchor: startFrame
            )
        }
        let splitFrame: Int
        let requested = requestedSplitFrame.map(storedFrame)
        let playhead = storedFrame(videoState.currentFrame)
        if let requested,
           requested > startFrame,
           requested < endFrame {
            splitFrame = requested
        } else if playhead > startFrame, playhead < endFrame {
            splitFrame = playhead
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

        var updated = before.filter { $0.id != silence.id }
        updated.append(contentsOf: [left, right])
        subtitles = preservingSubtitlePersistentIndices(updated, basedOn: before)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentSplitMessage
        logAutomation(
            "silence_segment_split",
            fields: [
                "action": .string("split"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "count_before": .int(before.count),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "split_frame": .int(splitFrame),
                "end_frame": .int(endFrame),
                "status": .string("ok")
            ]
        )
    }

    /// Returns the created segment's ID so callers that immediately begin
    /// editing it (pencil entry on a gap — KEYBOARD_INPUT_SCENES.md) don't
    /// have to re-resolve it from stale view props after the publish.
    /// Replaces a currently-present silence row with one real subtitle. The
    /// row may be synthetic (and therefore absent from `subtitles`) or an
    /// explicitly persisted gap, but the callback must still describe the
    /// current gap before it can mutate the document.
    @discardableResult
    func convertSilenceSegmentToSubtitle(
        _ silence: SubtitleSegment,
        text: String
    ) -> UUID? {
        // The identity guard below reads `timelineSubtitles`, which is stored; the
        // strip's row is drawn. Resolving first is what keeps a projected row from
        // failing the guard it is supposed to satisfy.
        guard !SubtitleSegment.isVacant(text),
              let currentGap = currentVacancy(silence) else { return nil }

        let before = subtitles
        let newSegment = SubtitleSegment(
            index: nextSubtitlePersistentIndex(in: before),
            start: currentGap.start,
            end: currentGap.end,
            text: text,
            speaker: currentGap.speaker,
            speakerLineAssignments: currentGap.speakerLineAssignments,
            speakerAvatarLinePerformances: currentGap.speakerAvatarLinePerformances,
            source: SubtitleSegment.manualAddRowSource
        )

        // A generated gap is normally absent from the source document. Insert
        // its replacement directly into the already ordered array instead of
        // invoking the general sort + persistent-index reconciliation path.
        // This keeps the D1 timeline splice warm and publishes exactly once.
        var updated = before
        let existingIndex = updated.firstIndex(where: {
            $0.id == currentGap.id && $0.isGap
        })
        if let existingIndex {
            updated.remove(at: existingIndex)
        }
        let insertionIndex = SubtitleTimelineRows.insertionIndex(
            for: newSegment,
            in: updated
        )
        updated.insert(newSegment, at: insertionIndex)
        let beforeRange = existingIndex.map { $0..<($0 + 1) }
            ?? insertionIndex..<insertionIndex
        // The committed presentation packet reads selection synchronously from
        // the model's current state. Stage the replacement ID before the
        // document publish so the packet can never advertise the removed gap.
        selectedSubtitleID = newSegment.id
        commitSubtitles(
            updated,
            replacingBeforeRange: beforeRange
        )
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            afterRange: insertionIndex..<(insertionIndex + 1)
        )
        return newSegment.id
    }

    @discardableResult
    func addSubtitleFromSilenceSegment(_ silence: SubtitleSegment) -> UUID? {
        // Opening a draft is selection only. Materialize a caption on the
        // first actual input, never by storing the localized prompt.
        let requestedText = silence.text
        guard let silence = currentVacancy(silence) else { return nil }
        if SubtitleSegment.isVacant(requestedText) {
            selectedSubtitleID = silence.id
            return silence.id
        }
        let countBefore = subtitles.count
        guard let createdID = convertSilenceSegmentToSubtitle(silence, text: requestedText) else { return nil }

        let newSegment = subtitles.first(where: { $0.id == createdID })
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        statusMessage = AppUIStrings.silenceSegmentAddedMessage
        logAutomation(
            "silence_segment_added_as_subtitle",
            fields: [
                "action": .string("add"),
                "surface": .string("silence_segment"),
                "source_segment_id": .string(silence.id.uuidString),
                "created_segment_id": .string(createdID.uuidString),
                "index": .int(newSegment?.index ?? silence.index),
                "count_before": .int(countBefore),
                "count_after": .int(subtitles.count),
                "start_sec": .double(silence.start),
                "end_sec": .double(silence.end),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "text_length": .int(newSegment?.text.count ?? 0),
                "status": .string("ok")
            ]
        )
        return createdID
    }
}
