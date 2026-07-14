import Foundation

// MARK: - Timing splice (D1) — retimes without a full rebuild
//
// A structural subtitle edit invalidates `timelineCache`, so the next timeline
// access pays the full `buildTimelineCache` rebuild (~12 ms at 1,000 captions /
// 2,000 rows on the connected iPad). Quantization correction is pairwise-local
// (a pair only ever trims the PREVIOUS segment's end), row/gap synthesis is
// local to the edited neighborhood, and the frame indexes support contiguous
// entry replacement — so timing-only edits can splice the cache instead.
//
// v1: single-segment retime (manual timing editor). v2: any contiguous span of
// timing-only changes (boundary drag, paired boundary, whole-segment move) plus
// fingerprint-only reinstall for unchanged commits (drag cancels). Every
// precondition failure returns nil and the caller falls back to the full
// rebuild, keeping behavior identical in all unhandled cases (the same
// fail-open contract as `TimelineCache.replacingText`).
extension ContentViewModel.TimelineCache {
    /// Single-segment convenience over `replacingTimings(changedSpan:...)`.
    func replacingTiming(
        segmentID: UUID,
        rawSubtitles: [SubtitleSegment],
        normalizedFPS: Double,
        quantizationCorrectionFPS: Double?,
        rawCanvasTotalFrames: Int,
        sourceFingerprint: Int
    ) -> ContentViewModel.TimelineCache? {
        guard let displayedIndex = displayedSubtitleIndexByID[segmentID],
              rawSubtitles.indices.contains(displayedIndex),
              rawSubtitles[displayedIndex].id == segmentID else {
            return nil
        }
        return replacingTimings(
            changedSpan: displayedIndex...displayedIndex,
            rawSubtitles: rawSubtitles,
            normalizedFPS: normalizedFPS,
            quantizationCorrectionFPS: quantizationCorrectionFPS,
            rawCanvasTotalFrames: rawCanvasTotalFrames,
            sourceFingerprint: sourceFingerprint
        )
    }

    /// Same cache under a new source revision — for commits whose content is
    /// identical to the cached document (e.g. a drag released without change),
    /// where only the revision fingerprint advanced.
    func updatingSourceFingerprint(_ sourceFingerprint: Int) -> ContentViewModel.TimelineCache {
        ContentViewModel.TimelineCache(
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: sourceFingerprint,
                fpsMilliframe: signature.fpsMilliframe,
                totalFrames: signature.totalFrames
            ),
            displayedSubtitles: displayedSubtitles,
            displayedSubtitleIndexByID: displayedSubtitleIndexByID,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: editorSubtitles,
            timelineSubtitles: timelineSubtitles,
            displayedSubtitleFrameIndex: displayedSubtitleFrameIndex,
            timelineSubtitleFrameIndex: timelineSubtitleFrameIndex,
            playbackBoundarySnapshot: playbackBoundarySnapshot,
            subtitleIndexSnapshot: subtitleIndexSnapshot,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
    }

    /// Splices a contiguous span of timing-only changes into this cache.
    /// `rawSubtitles` is the POST-edit canonical source array (same order,
    /// count and IDs as `displayedSubtitles`); correction is re-derived locally
    /// from it. Returns nil whenever a precondition fails so the caller keeps
    /// the legacy full-rebuild path.
    func replacingTimings(
        changedSpan: ClosedRange<Int>,
        rawSubtitles: [SubtitleSegment],
        normalizedFPS: Double,
        quantizationCorrectionFPS: Double?,
        rawCanvasTotalFrames: Int,
        sourceFingerprint: Int
    ) -> ContentViewModel.TimelineCache? {
        // The cache must describe the same fps/video envelope the caller sees.
        let fpsSignature = Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded())
        guard signature.fpsMilliframe == fpsSignature,
              signature.totalFrames == max(1, rawCanvasTotalFrames) else {
            return nil
        }
        let spanLower = changedSpan.lowerBound
        let spanUpper = changedSpan.upperBound
        guard rawSubtitles.count == displayedSubtitles.count,
              spanLower >= 0,
              spanUpper < rawSubtitles.count else {
            return nil
        }
        let previousIndex = spanLower - 1
        let nextIndex = spanUpper + 1
        let windowLower = max(0, previousIndex)
        let windowUpper = min(rawSubtitles.count - 1, nextIndex)
        // Alignment: the touched neighborhood must keep its IDs at the same
        // displayed positions, and the changed rows must stay real segments.
        for position in windowLower...windowUpper {
            guard displayedSubtitles[position].id == rawSubtitles[position].id else {
                return nil
            }
        }
        for position in changedSpan where rawSubtitles[position].isGap {
            return nil
        }
        // Local order: every pair the edit can reorder must stay sorted.
        for position in windowLower..<windowUpper {
            guard !Self.startTimeOrderViolated(
                earlier: rawSubtitles[position],
                later: rawSubtitles[position + 1]
            ) else {
                return nil
            }
        }

        // Correction window: pair (k, k+1) may trim k's end, so corrected
        // values change only for indices windowLower...spanUpper. Segments
        // outside keep their cached corrected values.
        let rawWindow = Array(rawSubtitles[windowLower...windowUpper])
        let correctedWindow = quantizationCorrectionFPS.map {
            SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: rawWindow,
                fps: $0,
                assumeSortedByStartTime: true
            )
        } ?? rawWindow

        var displayed = displayedSubtitles
        for position in windowLower...spanUpper {
            displayed[position] = correctedWindow[position - windowLower]
        }

        // The video envelope must be unchanged: if the retime moves the maximum
        // covered frame, trailing-gap topology can change far from the edit.
        let recomputedTotalFrames = max(
            max(1, rawCanvasTotalFrames),
            FrameClockSync.maxUpperFrame(for: displayed, fps: normalizedFPS)
        )
        guard recomputedTotalFrames == timelineTotalFrames else {
            return nil
        }

        // Row neighborhood: every row from the (spanLower-1) real row through
        // the row just before the (spanUpper+1) real row — or through the
        // trailing gap when the span ends at the last real segment.
        guard !timelineSubtitles.isEmpty else { return nil }
        let anchorRowOffset: Int
        if previousIndex >= 0 {
            guard let previousRowOffset = subtitleIndexSnapshot.displayOffsetByID[
                displayed[previousIndex].id
            ] else {
                return nil
            }
            anchorRowOffset = previousRowOffset
        } else {
            // First real segment: a leading gap row (if any) sits directly above
            // and moves with the retimed start, so it belongs to the neighborhood.
            guard let firstRowOffset = subtitleIndexSnapshot.displayOffsetByID[
                displayed[spanLower].id
            ] else {
                return nil
            }
            anchorRowOffset = firstRowOffset > 0
                && timelineSubtitles[firstRowOffset - 1].isGap
                ? firstRowOffset - 1
                : firstRowOffset
        }
        let neighborhoodEndExclusive: Int
        if nextIndex < displayed.count {
            guard let nextRowOffset = subtitleIndexSnapshot.displayOffsetByID[displayed[nextIndex].id],
                  nextRowOffset > anchorRowOffset else {
                return nil
            }
            neighborhoodEndExclusive = nextRowOffset
        } else {
            neighborhoodEndExclusive = timelineSubtitles.count
        }
        guard timelineSubtitles.indices.contains(anchorRowOffset),
              neighborhoodEndExclusive <= timelineSubtitles.count,
              anchorRowOffset < neighborhoodEndExclusive else {
            return nil
        }

        // Cursor entering the neighborhood = running max upper bound of every
        // earlier row (rows are not necessarily contiguous under overlaps, so
        // this must come from the prefix max, not the previous row's end).
        let cursorIn: Int
        if anchorRowOffset == 0 {
            cursorIn = 0
        } else if let prefixCursor = timelineSubtitleFrameIndex.maxUpperBound(
            throughSortedOffset: anchorRowOffset - 1
        ) {
            cursorIn = max(0, prefixCursor)
        } else {
            return nil
        }

        // Rebuild the neighborhood rows with the exact `SubtitleTimelineRows.rows`
        // rules (includeLeading: true, includeTrailing: true).
        var cursor = cursorIn
        var newNeighborhood: [SubtitleSegment] = []
        for position in windowLower...spanUpper {
            let segment = displayed[position]
            let startFrame = FrameClockSync.frame(for: segment.start, fps: normalizedFPS, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: segment.end, fps: normalizedFPS, mode: .nearest)
            )
            // Builder rule with includeLeading == true: a gap fills whenever the
            // segment starts past the cursor (including the leading gap at 0).
            if startFrame > cursor {
                newNeighborhood.append(
                    SubtitleTimelineRows.silenceSegment(
                        startFrame: cursor,
                        endFrame: startFrame,
                        fps: normalizedFPS,
                        index: anchorRowOffset + newNeighborhood.count + 1
                    )
                )
            }
            newNeighborhood.append(segment)
            cursor = max(cursor, endFrame)
        }
        if nextIndex < displayed.count {
            let nextStartFrame = FrameClockSync.frame(
                for: displayed[nextIndex].start,
                fps: normalizedFPS,
                mode: .nearest
            )
            if nextStartFrame > cursor {
                newNeighborhood.append(
                    SubtitleTimelineRows.silenceSegment(
                        startFrame: cursor,
                        endFrame: nextStartFrame,
                        fps: normalizedFPS,
                        index: anchorRowOffset + newNeighborhood.count + 1
                    )
                )
            }
        } else if cursor < timelineTotalFrames {
            newNeighborhood.append(
                SubtitleTimelineRows.silenceSegment(
                    startFrame: cursor,
                    endFrame: timelineTotalFrames,
                    fps: normalizedFPS,
                    index: anchorRowOffset + newNeighborhood.count + 1
                )
            )
        }

        // Topology must be preserved: same row count and same gap pattern, so
        // every later row keeps its offset (and gap rows their positional
        // index fields).
        let oldNeighborhood = Array(timelineSubtitles[anchorRowOffset..<neighborhoodEndExclusive])
        guard newNeighborhood.count == oldNeighborhood.count else {
            return nil
        }
        for (offset, newRow) in newNeighborhood.enumerated()
        where newRow.isGap != oldNeighborhood[offset].isGap {
            return nil
        }

        var rows = timelineSubtitles
        rows.replaceSubrange(anchorRowOffset..<neighborhoodEndExclusive, with: newNeighborhood)

        // Frame indexes: contiguous entry replacement at unchanged positions.
        let displayedRange = windowLower...spanUpper
        guard let displayedFrameIndex = displayedSubtitleFrameIndex.replacingContiguousEntries(
            atSortedOffsets: displayedRange,
            with: Array(displayed[displayedRange]),
            fps: normalizedFPS
        ) else {
            return nil
        }
        let rowRange = anchorRowOffset...(neighborhoodEndExclusive - 1)
        guard let timelineFrameIndex = timelineSubtitleFrameIndex.replacingContiguousEntries(
            atSortedOffsets: rowRange,
            with: newNeighborhood,
            fps: normalizedFPS
        ) else {
            return nil
        }

        // Snapshot: offsets are unchanged; only frame-derived silence IDs move.
        var identityReplacements: [(oldID: UUID, newID: UUID)] = []
        for (offset, newRow) in newNeighborhood.enumerated()
        where newRow.id != oldNeighborhood[offset].id {
            guard newRow.isGap else { return nil }
            identityReplacements.append((oldID: oldNeighborhood[offset].id, newID: newRow.id))
        }
        guard let snapshot = subtitleIndexSnapshot.replacingDisplayRowIDs(identityReplacements) else {
            return nil
        }

        // Overlap membership can change globally relative to the edited span,
        // so recompute it — an O(n) sweep without the expensive index builds.
        let overlappingIDs = SubtitleTimelineRows.overlappingSegmentIDs(
            for: displayed,
            fps: normalizedFPS,
            alreadyCorrectedForQuantization: true,
            assumeSortedByStartTime: true
        )

        return ContentViewModel.TimelineCache(
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: sourceFingerprint,
                fpsMilliframe: signature.fpsMilliframe,
                totalFrames: signature.totalFrames
            ),
            displayedSubtitles: displayed,
            displayedSubtitleIndexByID: displayedSubtitleIndexByID,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: rows,
            timelineSubtitles: rows,
            displayedSubtitleFrameIndex: displayedFrameIndex,
            timelineSubtitleFrameIndex: timelineFrameIndex,
            playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                frameIndex: timelineFrameIndex
            ),
            subtitleIndexSnapshot: snapshot,
            overlappingSubtitleIDs: overlappingIDs
        )
    }

    /// Mirrors `sortedSubtitleSegmentsComparator`'s order requirement between
    /// two adjacent raw segments (violated == the pair is out of order).
    private static func startTimeOrderViolated(
        earlier: SubtitleSegment,
        later: SubtitleSegment
    ) -> Bool {
        if earlier.start != later.start {
            return earlier.start > later.start
        }
        if earlier.end != later.end {
            return earlier.end > later.end
        }
        return earlier.index > later.index
    }
}

// MARK: - Commit-side installer

extension ContentViewModel {
    /// Attempts to keep `timelineCache` warm across a subtitles commit whose
    /// only differences from `before` are segment timings (or nothing at all).
    /// Self-detecting and fail-open: ID/order/count changes, non-timing field
    /// changes, or any splice precondition failure simply leave the cache
    /// invalidated for the legacy full rebuild. Call immediately after the
    /// `subtitles` assignment with the cache captured BEFORE it.
    func installTimelineTimingSpliceAfterCommit(
        before: [SubtitleSegment],
        previousTimelineCache: TimelineCache?
    ) {
        guard let previousTimelineCache else { return }
        let after = subtitles
        guard !after.isEmpty, after.count == before.count else { return }

        var spanLower = -1
        var spanUpper = -1
        for index in after.indices {
            let current = after[index]
            let previous = before[index]
            if current.id != previous.id { return }
            if current.start != previous.start || current.end != previous.end {
                // Timing-only: every other field must be unchanged.
                guard current.index == previous.index,
                      current.text == previous.text,
                      current.speaker == previous.speaker,
                      current.speakerLineAssignments == previous.speakerLineAssignments,
                      current.isGap == previous.isGap,
                      current.source == previous.source else {
                    return
                }
                if spanLower < 0 { spanLower = index }
                spanUpper = index
            } else if current != previous {
                return
            }
        }

        if spanLower < 0 {
            // Identical content — only the source revision advanced (e.g. a
            // drag released without change). Reinstall under the new revision.
            timelineCache = previousTimelineCache.updatingSourceFingerprint(subtitleSourceRevision)
            return
        }

        if let spliced = previousTimelineCache.replacingTimings(
            changedSpan: spanLower...spanUpper,
            rawSubtitles: after,
            normalizedFPS: canvasVideoState.normalizedFPS,
            quantizationCorrectionFPS: quantizationCorrectionFPS,
            rawCanvasTotalFrames: canvasVideoState.totalFrames,
            sourceFingerprint: subtitleSourceRevision
        ) {
            timelineCache = spliced
        }
    }
}
