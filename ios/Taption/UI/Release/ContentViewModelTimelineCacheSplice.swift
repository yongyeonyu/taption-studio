import Foundation

// MARK: - Timing splice (D1) — single-segment retime without a full rebuild
//
// A structural subtitle edit invalidates `timelineCache`, so the next timeline
// access pays the full `buildTimelineCache` rebuild (~12 ms at 1,000 captions /
// 2,000 rows on the connected iPad). Quantization correction is pairwise-local
// (a pair only ever trims the PREVIOUS segment's end), row/gap synthesis is
// local to the edited neighborhood, and the frame indexes support contiguous
// entry replacement — so an in-place retime can splice the cache instead.
//
// v1 scope: retime of one existing real segment with row topology preserved.
// Every precondition failure returns nil and the caller falls back to the full
// rebuild, keeping behavior identical in all unhandled cases (the same
// fail-open contract as `TimelineCache.replacingText`).
extension ContentViewModel.TimelineCache {
    /// Splices a single-segment timing change into this cache. `rawSubtitles`
    /// is the POST-edit canonical source array (same order and IDs as
    /// `displayedSubtitles`); correction is re-derived locally from it.
    func replacingTiming(
        segmentID: UUID,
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
        guard let displayedIndex = displayedSubtitleIndexByID[segmentID],
              rawSubtitles.count == displayedSubtitles.count,
              rawSubtitles.indices.contains(displayedIndex),
              rawSubtitles[displayedIndex].id == segmentID,
              !rawSubtitles[displayedIndex].isGap else {
            return nil
        }
        // Alignment + local order: the edit must keep the segment at the same
        // displayed position, with its raw neighbors unchanged.
        let previousIndex = displayedIndex - 1
        let nextIndex = displayedIndex + 1
        if previousIndex >= 0 {
            guard displayedSubtitles[previousIndex].id == rawSubtitles[previousIndex].id,
                  !Self.startTimeOrderViolated(
                    earlier: rawSubtitles[previousIndex],
                    later: rawSubtitles[displayedIndex]
                  ) else {
                return nil
            }
        }
        if nextIndex < rawSubtitles.count {
            guard displayedSubtitles[nextIndex].id == rawSubtitles[nextIndex].id,
                  !Self.startTimeOrderViolated(
                    earlier: rawSubtitles[displayedIndex],
                    later: rawSubtitles[nextIndex]
                  ) else {
                return nil
            }
        }

        // Correction window: pair (i-1, i) may trim i-1's end; pair (i, i+1)
        // may trim i's end. Segments outside {i-1, i} keep their cached
        // corrected values (their governing pairs are untouched).
        let windowLower = max(0, previousIndex)
        let windowUpper = min(rawSubtitles.count - 1, nextIndex)
        let rawWindow = Array(rawSubtitles[windowLower...windowUpper])
        let correctedWindow = quantizationCorrectionFPS.map {
            SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: rawWindow,
                fps: $0,
                assumeSortedByStartTime: true
            )
        } ?? rawWindow

        var displayed = displayedSubtitles
        if previousIndex >= 0 {
            displayed[previousIndex] = correctedWindow[previousIndex - windowLower]
        }
        displayed[displayedIndex] = correctedWindow[displayedIndex - windowLower]

        // The video envelope must be unchanged: if the retime moves the maximum
        // covered frame, trailing-gap topology can change far from the edit.
        let recomputedTotalFrames = max(
            max(1, rawCanvasTotalFrames),
            FrameClockSync.maxUpperFrame(for: displayed, fps: normalizedFPS)
        )
        guard recomputedTotalFrames == timelineTotalFrames else {
            return nil
        }

        // Row neighborhood: every row from the (i-1) real row through the row
        // just before the (i+1) real row — or through the trailing gap when i
        // is the last real segment.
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
            guard let segmentRowOffset = subtitleIndexSnapshot.displayOffsetByID[segmentID] else {
                return nil
            }
            anchorRowOffset = segmentRowOffset > 0
                && timelineSubtitles[segmentRowOffset - 1].isGap
                ? segmentRowOffset - 1
                : segmentRowOffset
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
        let realWindowSegments = previousIndex >= 0
            ? [displayed[previousIndex], displayed[displayedIndex]]
            : [displayed[displayedIndex]]
        for segment in realWindowSegments {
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
        let displayedRange = windowLower...displayedIndex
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

        // Overlap membership can change globally relative to the edited pair,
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
