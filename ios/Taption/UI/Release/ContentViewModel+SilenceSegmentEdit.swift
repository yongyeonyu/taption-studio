import Foundation

// MARK: - Silence Segment Edit Extension
extension ContentViewModel {
    private enum SilenceSegmentDeleteResolution {
        case absorbBetweenSubtitles(
            leftIndex: Int,
            rightIndex: Int,
            midpointTime: TimeInterval,
            midpointFrame: Int
        )
        case absorbIntoNextSubtitle(rightIndex: Int)
        case absorbIntoPreviousSubtitle(leftIndex: Int)
    }

    /// Resolves the two REAL subtitles that must meet once `silence` is gone.
    ///
    /// The row identity is not the only lookup key: a panel row can be rebuilt
    /// (for example by the prepared bilingual track) with a new UUID while it
    /// still describes the same timeline interval. Falling back to the frame
    /// interval keeps the delete working instead of silently doing nothing.
    ///
    /// Adjacent silence rows are skipped, so a silence that sits next to
    /// another silence still resolves the real neighbours it has to join.
    private func resolvedSilenceNeighbors(
        for silence: SubtitleSegment
    ) -> (previous: SubtitleSegment?, next: SubtitleSegment?)? {
        guard silence.isGap else { return nil }
        let rows = timelineSubtitles
        let resolvedIndex: Int?
        if let exactIndex = rows.firstIndex(where: { $0.id == silence.id }) {
            resolvedIndex = exactIndex
        } else {
            let fps = canvasVideoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
            )
            resolvedIndex = rows.firstIndex { row in
                guard row.isGap else { return false }
                let rowStart = FrameClockSync.frame(for: row.start, fps: fps, mode: .nearest)
                let rowEnd = max(
                    rowStart + 1,
                    FrameClockSync.frame(for: row.end, fps: fps, mode: .nearest)
                )
                return rowStart == startFrame && rowEnd == endFrame
            }
        }
        guard let index = resolvedIndex else { return nil }

        var previousIndex = index - 1
        while previousIndex >= 0, rows[previousIndex].isGap {
            previousIndex -= 1
        }
        var nextIndex = index + 1
        while nextIndex < rows.count, rows[nextIndex].isGap {
            nextIndex += 1
        }
        return (
            previous: previousIndex >= 0 ? rows[previousIndex] : nil,
            next: nextIndex < rows.count ? rows[nextIndex] : nil
        )
    }

    private func resolveSilenceSegmentDeleteResolution(
        for silence: SubtitleSegment
    ) -> SilenceSegmentDeleteResolution? {
        guard silence.isGap,
              let neighbors = resolvedSilenceNeighbors(for: silence) else {
            return nil
        }

        // Both neighbours are already known to be real subtitles here, so no
        // branch can fall through to a silent no-op because a silence row sat
        // next to the deleted one.
        switch (neighbors.previous, neighbors.next) {
        case let (left?, right?):
            guard let leftIndex = subtitleIndex(for: left.id),
                  let rightIndex = subtitleIndex(for: right.id) else {
                return nil
            }
            let fps = canvasVideoState.normalizedFPS
            let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
            let endFrame = max(startFrame + 1, FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest))
            guard endFrame > startFrame else { return nil }
            let midpointFrame = startFrame + max(0, (endFrame - startFrame) / 2)
            let midpointTime = FrameClockSync.time(for: midpointFrame, fps: fps)
            return .absorbBetweenSubtitles(
                leftIndex: leftIndex,
                rightIndex: rightIndex,
                midpointTime: midpointTime,
                midpointFrame: midpointFrame
            )

        case let (nil, right?) where !right.isGap:
            guard let rightIndex = subtitleIndex(for: right.id) else { return nil }
            return .absorbIntoNextSubtitle(rightIndex: rightIndex)

        case let (left?, nil) where !left.isGap:
            guard let leftIndex = subtitleIndex(for: left.id) else { return nil }
            return .absorbIntoPreviousSubtitle(leftIndex: leftIndex)

        default:
            return nil
        }
    }

    @discardableResult
    private func deleteSilenceSegmentByResolvingNeighborGap(_ silence: SubtitleSegment) -> Bool {
        guard let resolution = resolveSilenceSegmentDeleteResolution(for: silence) else {
            return false
        }

        let before = subtitles
        var updated = subtitles

        var mode = "absorb_neighbors"
        var midpointFrameForLog: Int?
        var changedLower = Int.max
        var changedUpper = -1
        switch resolution {
        case let .absorbBetweenSubtitles(leftIndex, rightIndex, midpointTime, midpointFrame):
            // Owner-directed: a single silence deletion fills the gap by
            // extending the neighboring subtitles 50/50, preserving later timing.
            let leftNeighbor = updated[leftIndex]
            let rightNeighbor = updated[rightIndex]
            updated[leftIndex] = leftNeighbor.updatingTiming(
                start: leftNeighbor.start,
                end: midpointTime
            )
            updated[rightIndex] = rightNeighbor.updatingTiming(
                start: midpointTime,
                end: rightNeighbor.end
            )
            midpointFrameForLog = midpointFrame
            mode = "absorb_neighbors_50_50"
            changedLower = min(leftIndex, rightIndex)
            changedUpper = max(leftIndex, rightIndex)

        case let .absorbIntoNextSubtitle(rightIndex):
            let rightNeighbor = updated[rightIndex]
            updated[rightIndex] = rightNeighbor.updatingTiming(
                start: silence.start,
                end: rightNeighbor.end
            )
            mode = "absorb_next_subtitle"
            changedLower = rightIndex
            changedUpper = rightIndex

        case let .absorbIntoPreviousSubtitle(leftIndex):
            let leftNeighbor = updated[leftIndex]
            updated[leftIndex] = leftNeighbor.updatingTiming(
                start: leftNeighbor.start,
                end: silence.end
            )
            mode = "absorb_previous_subtitle"
            changedLower = leftIndex
            changedUpper = leftIndex
        }

        var removedRawGap = false
        if let rawGapIndex = updated.firstIndex(where: { $0.id == silence.id }) {
            updated.remove(at: rawGapIndex)
            removedRawGap = true
            changedLower = min(changedLower, rawGapIndex)
            changedUpper = max(changedUpper, rawGapIndex)
        }

        let countBefore = before.count
        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        // SIL928V247: only the absorbing neighbours' timing (and an optional
        // raw gap row) change; row order and persistent indices are untouched,
        // so commit the known bounded range instead of the general
        // sort/re-index + whole-document history diff.
        let beforeRange = changedLower..<(changedUpper + 1)
        let afterRange = changedLower..<(changedUpper + 1 - (removedRawGap ? 1 : 0))
        commitSubtitles(updated, replacingBeforeRange: beforeRange)
        clearSubtitleTransientState(for: silence.id)
        registerSubtitleEdit(before: before, beforeRange: beforeRange, afterRange: afterRange)
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation(
            "silence_segment_merged",
            fields: [
                "action": .string("delete"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "index": .int(silence.index),
                "count_before": .int(countBefore),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "midpoint_frame": .int(midpointFrameForLog ?? -1),
                "ripple_delta_frames": .int(-1),
                "remaining_count": .int(subtitles.count),
                "mode": .string(mode),
                "status": .string("ok")
            ]
        )
        return true
    }

    func splitSilenceSegment(_ silence: SubtitleSegment, splitFrame requestedSplitFrame: Int? = nil) {
        // The strip hands a drawn row and a drawn split frame; the document holds
        // stored ones, and the playhead is drawn too. Translate all three so the
        // guard and the two new rows describe one timeline.
        guard let silence = storedStripRow(silence), silence.isGap else { return }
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

        if let existingIndex = subtitles.firstIndex(where: { $0.id == silence.id }) {
            subtitles.remove(at: existingIndex)
        }
        subtitles.append(contentsOf: [left, right])
        subtitles = preservingSubtitlePersistentIndices(subtitles, basedOn: before)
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

    func deleteSilenceSegment(_ silence: SubtitleSegment) {
        guard silence.isGap else { return }
        // The strip hands a drawn row; the merge below writes stored ones.
        guard let silence = storedStripRow(silence) else { return }
        // Generated timeline-only gaps have no persisted row to remove, so deleting
        // them must collapse the silence into neighboring real subtitles.
        guard let index = subtitles.firstIndex(where: { $0.id == silence.id }) else {
            _ = deleteSilenceSegmentByResolvingNeighborGap(silence)
            return
        }

        let precedingGap = (index > 0 && subtitles[index - 1].isGap) ? subtitles[index - 1] : nil
        let succeedingGap = (index + 1 < subtitles.count && subtitles[index + 1].isGap) ? subtitles[index + 1] : nil

        guard precedingGap != nil || succeedingGap != nil else {
            _ = deleteSilenceSegmentByResolvingNeighborGap(silence)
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

        let fps = videoState.normalizedFPS
        let startFrame = FrameClockSync.frame(for: silence.start, fps: fps, mode: .nearest)
        let endFrame = FrameClockSync.frame(for: silence.end, fps: fps, mode: .nearest)
        subtitles = preservingSubtitlePersistentIndices(updated, basedOn: before)
        clearSubtitleTransientState(for: silence.id)
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.silenceSegmentDeletedMessage
        logAutomation(
            "silence_segment_merged",
            fields: [
                "action": .string("delete"),
                "surface": .string("silence_segment_row"),
                "segment_id": .string(silence.id.uuidString),
                "index": .int(silence.index),
                "count_before": .int(before.count),
                "count_after": .int(subtitles.count),
                "start_frame": .int(startFrame),
                "end_frame": .int(endFrame),
                "remaining_count": .int(subtitles.count),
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
        guard let silence = storedStripRow(silence) else { return nil }
        guard silence.isGap,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let currentGap = timelineSubtitles.first(where: {
                  $0.id == silence.id
                      && $0.isGap
                      && $0.start == silence.start
                      && $0.end == silence.end
              }) else {
            return nil
        }

        let before = subtitles
        let newSegment = SubtitleSegment(
            index: nextSubtitlePersistentIndex(in: before),
            start: currentGap.start,
            end: currentGap.end,
            text: text,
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
        // Resolved once, here, so the log below reports stored times like the row
        // that is actually created.
        guard let silence = storedStripRow(silence) else { return nil }
        let countBefore = subtitles.count
        let requestedText = silence.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AppUIStrings.newSubtitleText
            : silence.text
        guard let createdID = convertSilenceSegmentToSubtitle(
            silence,
            text: requestedText
        ) else {
            return nil
        }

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
