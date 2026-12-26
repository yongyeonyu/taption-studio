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
    private static func outOfCanvasSubtitleIDs(
        in segments: ArraySlice<SubtitleSegment>,
        rawCanvasTotalFrames: Int,
        normalizedFPS: Double
    ) -> Set<UUID> {
        let videoEndTime = FrameTimeQuantizer.time(
            for: max(0, rawCanvasTotalFrames),
            rate: FrameTimeQuantizer.rate(for: normalizedFPS)
        )
        return Set(segments.compactMap { segment in
            segment.start < 0
                || (rawCanvasTotalFrames > 0
                    && segment.end > videoEndTime + 0.000_000_1)
                ? segment.id
                : nil
        })
    }

    /// Refreshes only the overlap/overflow component touched by one splice.
    /// Remote warning IDs remain resident, so a local edit never pays another
    /// whole-document overlap pass merely because the document already has a
    /// conflict elsewhere.
    private static func refreshedOverlapWarningIDs(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        beforeChangedRange: Range<Int>,
        afterChangedRange: Range<Int>,
        beforeFrameIndex: FrameClockSegmentIndex,
        afterFrameIndex: FrameClockSegmentIndex,
        previousWarningIDs: Set<UUID>,
        rawCanvasTotalFrames: Int,
        normalizedFPS: Double
    ) -> Set<UUID>? {
        guard let beforeWindow = overlapWarningImpactRange(
            in: before,
            changedRange: beforeChangedRange,
            frameIndex: beforeFrameIndex
        ),
        let afterWindow = overlapWarningImpactRange(
            in: after,
            changedRange: afterChangedRange,
            frameIndex: afterFrameIndex
        ) else {
            return nil
        }

        var refreshedIDs = Set(before[beforeWindow].map(\.id))
        refreshedIDs.formUnion(after[afterWindow].map(\.id))

        var nextLocalWarningIDs = SubtitleTimelineRows.overlappingSegmentIDs(
            for: Array(after[afterWindow]),
            fps: normalizedFPS,
            alreadyCorrectedForQuantization: true,
            assumeSortedByStartTime: true
        )
        nextLocalWarningIDs.formUnion(
            outOfCanvasSubtitleIDs(
                in: after[afterWindow],
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                normalizedFPS: normalizedFPS
            )
        )
        let previousLocalWarningIDs = Set(
            refreshedIDs.lazy.filter(previousWarningIDs.contains)
        )
        guard previousLocalWarningIDs != nextLocalWarningIDs else {
            return previousWarningIDs
        }

        var result = previousWarningIDs
        result.subtract(refreshedIDs)
        result.formUnion(nextLocalWarningIDs)
        return result
    }

    /// Returns the ordered component that can gain or lose a warning around a
    /// changed range. The strict bidirectional sweep follows only real interval
    /// overlap chains; overflow-only warning runs remain outside local work.
    /// Invalid timing fails open to the cold rebuild instead of guessing.
    /// Internal so focused tests can pin the bounded candidate component for
    /// thousands of raw-disjoint cues that quantize onto one frame.
    static func overlapWarningImpactRange(
        in segments: [SubtitleSegment],
        changedRange: Range<Int>,
        frameIndex: FrameClockSegmentIndex
    ) -> Range<Int>? {
        guard !segments.isEmpty,
              frameIndex.segmentCount == segments.count,
              changedRange.lowerBound >= 0,
              changedRange.upperBound <= segments.count else {
            return nil
        }

        let seedLower: Int
        let seedUpper: Int
        if changedRange.isEmpty {
            seedLower = min(changedRange.lowerBound, segments.count - 1)
            seedUpper = seedLower + 1
        } else {
            seedLower = changedRange.lowerBound
            seedUpper = changedRange.upperBound
        }
        var lower = max(0, seedLower - 1)
        var upper = min(segments.count, seedUpper + 1)
        guard lower < upper else { return nil }

        while true {
            let previousLower = lower
            let previousUpper = upper

            while lower > 0 {
                let first = segments[lower]
                guard first.start.isFinite,
                      first.end.isFinite,
                      first.end > first.start else {
                    return nil
                }
                guard let prefixMaximum = frameIndex.maxRawEnd(
                    throughSortedOffset: lower - 1
                ) else {
                    return nil
                }
                guard prefixMaximum > first.start else { break }

                var bridgeOffset: Int?
                var candidateOffset = lower - 1
                while candidateOffset >= 0 {
                    let candidate = segments[candidateOffset]
                    guard candidate.start.isFinite,
                          candidate.end.isFinite,
                          candidate.end > candidate.start else {
                        return nil
                    }
                    if candidate.end > first.start {
                        bridgeOffset = candidateOffset
                        break
                    }
                    guard candidateOffset > 0,
                          let earlierMaximum = frameIndex.maxRawEnd(
                              throughSortedOffset: candidateOffset - 1
                          ),
                          earlierMaximum > first.start else {
                        break
                    }
                    candidateOffset -= 1
                }
                guard let bridgeOffset else { break }
                lower = bridgeOffset
            }

            var activeEnd = -TimeInterval.infinity
            for segment in segments[lower..<upper] {
                guard segment.start.isFinite,
                      segment.end.isFinite,
                      segment.end > segment.start else {
                    return nil
                }
                activeEnd = max(activeEnd, segment.end)
            }
            while upper < segments.count {
                let candidate = segments[upper]
                guard candidate.start.isFinite,
                      candidate.end.isFinite,
                      candidate.end > candidate.start else {
                    return nil
                }
                guard candidate.start < activeEnd else { break }
                activeEnd = max(activeEnd, candidate.end)
                upper += 1
            }

            if lower == previousLower && upper == previousUpper {
                return lower..<upper
            }
        }
    }

    /// Keeps the cached timeline extent when the edit cannot affect its
    /// maximum. If the previous maximum is inside the changed window, a local
    /// splice cannot know whether an untouched row owns the same maximum, so
    /// fail open to the cold rebuild instead of scanning the whole document.
    private static func retainedTimelineTotalFrames(
        before: [SubtitleSegment],
        beforeRange: Range<Int>,
        after: [SubtitleSegment],
        afterRange: Range<Int>,
        normalizedFPS: Double,
        rawCanvasTotalFrames: Int,
        cachedTotalFrames: Int
    ) -> Int? {
        let videoEnvelopeFrames = max(1, rawCanvasTotalFrames)
        guard cachedTotalFrames >= videoEnvelopeFrames,
              beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count,
              afterRange.lowerBound >= 0,
              afterRange.upperBound <= after.count else {
            return nil
        }

        let nextMaximum = after[afterRange].reduce(0) { maximum, segment in
            max(
                maximum,
                FrameClockSync.segmentFrameRange(
                    for: segment,
                    fps: normalizedFPS
                ).upperBound
            )
        }
        guard nextMaximum <= cachedTotalFrames else { return nil }

        guard videoEnvelopeFrames < cachedTotalFrames else {
            return cachedTotalFrames == videoEnvelopeFrames
                ? cachedTotalFrames
                : nil
        }

        let previousMaximum = before[beforeRange].reduce(0) { maximum, segment in
            max(
                maximum,
                FrameClockSync.segmentFrameRange(
                    for: segment,
                    fps: normalizedFPS
                ).upperBound
            )
        }
        if previousMaximum < cachedTotalFrames {
            return cachedTotalFrames
        }
        return nextMaximum == cachedTotalFrames ? cachedTotalFrames : nil
    }

    private func presentationSegments(
        replacing range: Range<Int>,
        with rows: [SubtitleSegment],
        normalizedFPS: Double
    ) -> [TimelineSnapshot.Segment]? {
        guard range.lowerBound >= 0,
              range.upperBound <= timelinePresentationSegments.count else {
            return nil
        }
        let replacement = TimelineSnapshot.presentationSegments(
            from: rows,
            normalizedFPS: normalizedFPS
        )
        let resultCount = timelinePresentationSegments.count
            - range.count
            + replacement.count
        // Count-changing subtitle commits used to make the retained array
        // unique at its old capacity and then grow it for the replacement.
        // Build once at the final size so split/delete never copy this 2,000-
        // row presentation column twice inside the input callback.
        var result: [TimelineSnapshot.Segment] = []
        result.reserveCapacity(resultCount)
        result.append(contentsOf: timelinePresentationSegments[..<range.lowerBound])
        result.append(contentsOf: replacement)
        result.append(contentsOf: timelinePresentationSegments[range.upperBound...])
        return result
    }

    /// Single-segment convenience over `replacingTimings(changedSpan:...)`.
    func replacingTiming(
        segmentID: UUID,
        rawSubtitles: [SubtitleSegment],
        normalizedFPS: Double,
        quantizationCorrectionFPS: Double?,
        rawCanvasTotalFrames: Int,
        sourceFingerprint: Int
    ) -> ContentViewModel.TimelineCache? {
        guard let displayedIndex = displayedSubtitleFrameIndex.sortedOffset(id: segmentID),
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
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: editorSubtitles,
            timelineSubtitles: timelineSubtitles,
            timelinePresentationSegments: timelinePresentationSegments,
            displayedSubtitleFrameIndex: displayedSubtitleFrameIndex,
            timelineSubtitleFrameIndex: timelineSubtitleFrameIndex,
            playbackBoundarySnapshot: playbackBoundarySnapshot,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
    }

    /// Source-backed projection normalizes presentation indexes after an edit.
    /// Those indexes do not change timing, gaps, overlap membership or the
    /// video envelope, so refresh only segment metadata and the two immutable
    /// lookup indexes instead of paying the O(document) row-build pipeline.
    func replacingPersistentIndices(
        rawSubtitles: [SubtitleSegment],
        normalizedFPS: Double,
        rawCanvasTotalFrames: Int,
        sourceFingerprint: Int
    ) -> ContentViewModel.TimelineCache? {
        let fpsSignature = Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded())
        guard signature.fpsMilliframe == fpsSignature,
              signature.totalFrames == max(1, rawCanvasTotalFrames),
              rawSubtitles.count == displayedSubtitles.count else {
            return nil
        }
        var displayed = displayedSubtitles
        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(rawSubtitles.count)
        for position in rawSubtitles.indices {
            let previous = displayedSubtitles[position]
            let current = rawSubtitles[position]
            guard ContentViewModel.timelineSpliceContentEqualIgnoringIndex(
                previous,
                current
            ) else {
                return nil
            }
            indexByID[current.id] = current.index
            if displayed[position].index != current.index {
                displayed[position] = displayed[position].updatingIndex(current.index)
            }
        }

        var rows = timelineSubtitles
        for position in rows.indices {
            guard let index = indexByID[rows[position].id],
                  rows[position].index != index else {
                continue
            }
            rows[position] = rows[position].updatingIndex(index)
        }
        let displayedFrameIndex = FrameClockSegmentIndex(
            subtitles: displayed,
            fps: normalizedFPS
        )
        let timelineFrameIndex = FrameClockSegmentIndex(
            subtitles: rows,
            fps: normalizedFPS
        )
        return ContentViewModel.TimelineCache(
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: sourceFingerprint,
                fpsMilliframe: signature.fpsMilliframe,
                totalFrames: signature.totalFrames
            ),
            displayedSubtitles: displayed,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: rows,
            timelineSubtitles: rows,
            timelinePresentationSegments: timelinePresentationSegments,
            displayedSubtitleFrameIndex: displayedFrameIndex,
            timelineSubtitleFrameIndex: timelineFrameIndex,
            playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                frameIndex: timelineFrameIndex
            ),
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
        storedVideoTotalFrames: Int? = nil,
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
        guard let recomputedTotalFrames = Self.retainedTimelineTotalFrames(
            before: displayedSubtitles,
            beforeRange: windowLower..<(spanUpper + 1),
            after: displayed,
            afterRange: windowLower..<(spanUpper + 1),
            normalizedFPS: normalizedFPS,
            rawCanvasTotalFrames: rawCanvasTotalFrames,
            cachedTotalFrames: timelineTotalFrames
        ),
        recomputedTotalFrames == timelineTotalFrames else {
            return nil
        }

        // Row neighborhood: every row from the (spanLower-1) real row through
        // the row just before the (spanUpper+1) real row — or through the
        // trailing gap when the span ends at the last real segment.
        guard !timelineSubtitles.isEmpty else { return nil }
        let anchorRowOffset: Int
        if previousIndex >= 0 {
            guard let previousRowOffset = timelineSubtitleFrameIndex.sortedOffset(
                id: displayed[previousIndex].id
            ) else {
                return nil
            }
            anchorRowOffset = previousRowOffset
        } else {
            // First real segment: a leading gap row (if any) sits directly above
            // and moves with the retimed start, so it belongs to the neighborhood.
            guard let firstRowOffset = timelineSubtitleFrameIndex.sortedOffset(
                id: displayed[spanLower].id
            ) else {
                return nil
            }
            anchorRowOffset = firstRowOffset > 0
                && timelineSubtitles[firstRowOffset - 1].isGap
                ? firstRowOffset - 1
                : firstRowOffset
        }
        let neighborhoodEndExclusive: Int
        if nextIndex < displayed.count {
            guard let nextRowOffset = timelineSubtitleFrameIndex.sortedOffset(
                id: displayed[nextIndex].id
            ),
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
            let frameRange = FrameClockSync.segmentFrameRange(
                for: segment,
                fps: normalizedFPS
            )
            let startFrame = frameRange.lowerBound
            let endFrame = frameRange.upperBound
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
        var neighborhoodExitCursor = cursor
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
                neighborhoodExitCursor = nextStartFrame
            }
            // Fail-closed cursor-propagation guard. The rows after this
            // neighborhood are reused verbatim, which is only sound while the
            // builder's running cursor ENTERING the next row is unchanged.
            // Overlapping captions break that locality: extending an end past
            // the following caption's start carries the cursor beyond the
            // neighborhood and moves a later synthesized gap's start frame,
            // which the topology check cannot see (row count and gap pattern
            // both stay identical). Decline instead of keeping a stale gap.
            let previousExitCursor = timelineSubtitleFrameIndex.maxUpperBound(
                throughSortedOffset: neighborhoodEndExclusive - 1
            )
            guard previousExitCursor == neighborhoodExitCursor else {
                return nil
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

        guard let overlappingIDs = Self.refreshedOverlapWarningIDs(
            before: displayedSubtitles,
            after: displayed,
            beforeChangedRange: windowLower..<(spanUpper + 1),
            afterChangedRange: windowLower..<(spanUpper + 1),
            beforeFrameIndex: displayedSubtitleFrameIndex,
            afterFrameIndex: displayedFrameIndex,
            previousWarningIDs: overlappingSubtitleIDs,
            rawCanvasTotalFrames: storedVideoTotalFrames ?? rawCanvasTotalFrames,
            normalizedFPS: normalizedFPS
        ) else {
            return nil
        }

        guard let presentationSegments = presentationSegments(
            replacing: anchorRowOffset..<neighborhoodEndExclusive,
            with: newNeighborhood,
            normalizedFPS: normalizedFPS
        ) else {
            return nil
        }
        return ContentViewModel.TimelineCache(
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: sourceFingerprint,
                fpsMilliframe: signature.fpsMilliframe,
                totalFrames: signature.totalFrames
            ),
            displayedSubtitles: displayed,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: rows,
            timelineSubtitles: rows,
            timelinePresentationSegments: presentationSegments,
            displayedSubtitleFrameIndex: displayedFrameIndex,
            timelineSubtitleFrameIndex: timelineFrameIndex,
            playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                frameIndex: timelineFrameIndex
            ),
            overlappingSubtitleIDs: overlappingIDs
        )
    }

    /// D1 v3: splices a count-changing replacement (`add`/`delete`/`split`/
    /// `merge`, or a reorder that prefix/suffix stripping localizes) into this
    /// cache. `beforeRange` is the replaced region in the cached displayed
    /// domain; `rawSubtitles` is the full POST-edit canonical array whose
    /// prefix (< beforeRange.lowerBound) and suffix (last n-beforeRange.upperBound
    /// elements) are byte-identical to the pre-edit canonical. Fail-open.
    func replacingSegments(
        beforeRange: Range<Int>,
        rawSubtitles: [SubtitleSegment],
        normalizedFPS: Double,
        quantizationCorrectionFPS: Double?,
        rawCanvasTotalFrames: Int,
        storedVideoTotalFrames: Int? = nil,
        sourceFingerprint: Int,
        normalizesPersistentIndices: Bool = false
    ) -> ContentViewModel.TimelineCache? {
        let fpsSignature = Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded())
        guard signature.fpsMilliframe == fpsSignature,
              signature.totalFrames == max(1, rawCanvasTotalFrames) else {
            return nil
        }
        let beforeCount = displayedSubtitles.count
        let afterCount = rawSubtitles.count
        guard beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= beforeCount,
              afterCount > 0 else {
            return nil
        }
        let suffixLength = beforeCount - beforeRange.upperBound
        let afterEnd = afterCount - suffixLength
        guard afterEnd >= beforeRange.lowerBound else { return nil }

        // Nearest REAL neighbors outside the replaced region (canonical silence
        // rows may sit between them and the edit).
        var leftRealIndex: Int? = nil
        var scan = beforeRange.lowerBound - 1
        while scan >= 0 {
            if !rawSubtitles[scan].isGap {
                leftRealIndex = scan
                break
            }
            scan -= 1
        }
        var rightRealAfterIndex: Int? = nil
        scan = afterEnd
        while scan < afterCount {
            if !rawSubtitles[scan].isGap {
                rightRealAfterIndex = scan
                break
            }
            scan += 1
        }

        let windowLower = leftRealIndex ?? 0
        let windowUpper = rightRealAfterIndex ?? (afterCount - 1)
        guard windowUpper >= windowLower else { return nil }
        // Prefix alignment for the touched region (prefix/suffix equality is
        // the caller's contract; re-verify the IDs the splice depends on).
        for position in windowLower..<beforeRange.lowerBound {
            guard displayedSubtitles[position].id == rawSubtitles[position].id else {
                return nil
            }
        }
        // Local order across the rebuilt region and its boundaries.
        for position in windowLower..<windowUpper {
            guard !Self.startTimeOrderViolated(
                earlier: rawSubtitles[position],
                later: rawSubtitles[position + 1]
            ) else {
                return nil
            }
        }
        if windowLower > 0 {
            guard !Self.startTimeOrderViolated(
                earlier: rawSubtitles[windowLower - 1],
                later: rawSubtitles[windowLower]
            ) else {
                return nil
            }
        }
        if windowUpper < afterCount - 1 {
            guard !Self.startTimeOrderViolated(
                earlier: rawSubtitles[windowUpper],
                later: rawSubtitles[windowUpper + 1]
            ) else {
                return nil
            }
        }

        // Correction window: values may change only for [windowLower, afterEnd-1]
        // (a pair trims its PREVIOUS member; the right real's own end is governed
        // by ITS next pair, which is untouched — keep its cached corrected value).
        let rawWindow = Array(rawSubtitles[windowLower...windowUpper])
        let correctedWindow = quantizationCorrectionFPS.map {
            SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: rawWindow,
                fps: $0,
                assumeSortedByStartTime: true
            )
        } ?? rawWindow

        let correctedApplyEnd = max(afterEnd, windowLower)
        let correctedReplacement = correctedWindow[
            0..<(correctedApplyEnd - windowLower)
        ]
        // Allocate the immutable post-edit document at its final count. A
        // mutable copy of the exact-capacity old array followed by a growing
        // replaceSubrange could copy the 1,000-caption buffer twice.
        var displayedAfter: [SubtitleSegment] = []
        displayedAfter.reserveCapacity(afterCount)
        displayedAfter.append(contentsOf: displayedSubtitles[..<windowLower])
        displayedAfter.append(contentsOf: correctedReplacement)
        displayedAfter.append(
            contentsOf: displayedSubtitles[beforeRange.upperBound...]
        )
        guard displayedAfter.count == afterCount else { return nil }
        var indexByID: [UUID: Int] = [:]
        var requiresGlobalIndexRefresh = false
        if normalizesPersistentIndices {
            indexByID.reserveCapacity(afterCount)
            for position in displayedAfter.indices {
                guard displayedAfter[position].id == rawSubtitles[position].id else {
                    return nil
                }
                let currentIndex = rawSubtitles[position].index
                indexByID[rawSubtitles[position].id] = currentIndex
                if displayedAfter[position].index != currentIndex {
                    displayedAfter[position] = displayedAfter[position].updatingIndex(currentIndex)
                    if position < windowLower || position >= correctedApplyEnd {
                        requiresGlobalIndexRefresh = true
                    }
                }
            }
        }

        guard let recomputedTotalFrames = Self.retainedTimelineTotalFrames(
            before: displayedSubtitles,
            beforeRange: windowLower..<beforeRange.upperBound,
            after: displayedAfter,
            afterRange: windowLower..<correctedApplyEnd,
            normalizedFPS: normalizedFPS,
            rawCanvasTotalFrames: rawCanvasTotalFrames,
            cachedTotalFrames: timelineTotalFrames
        ),
        recomputedTotalFrames == timelineTotalFrames else {
            return nil
        }

        // Row neighborhood in the BEFORE row domain.
        guard !timelineSubtitles.isEmpty else { return nil }
        let anchorRowOffset: Int
        if let leftRealIndex {
            guard let offset = timelineSubtitleFrameIndex.sortedOffset(
                id: displayedSubtitles[leftRealIndex].id
            ) else {
                return nil
            }
            anchorRowOffset = offset
        } else {
            anchorRowOffset = 0
        }
        let endRowExclusive: Int
        if let rightRealAfterIndex {
            let rightID = rawSubtitles[rightRealAfterIndex].id
            guard let offset = timelineSubtitleFrameIndex.sortedOffset(id: rightID),
                  offset >= anchorRowOffset else {
                return nil
            }
            endRowExclusive = offset
        } else {
            endRowExclusive = timelineSubtitles.count
        }
        guard anchorRowOffset <= endRowExclusive,
              endRowExclusive <= timelineSubtitles.count else {
            return nil
        }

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

        // Rebuild the neighborhood rows over the AFTER canonical range
        // [windowLower(with left real) ... right real), exact builder rules.
        var cursor = cursorIn
        var newNeighborhood: [SubtitleSegment] = []
        let neighborhoodCanonicalEnd = rightRealAfterIndex ?? afterCount
        for position in windowLower..<neighborhoodCanonicalEnd {
            let segment = displayedAfter[position]
            let frameRange = FrameClockSync.segmentFrameRange(
                for: segment,
                fps: normalizedFPS
            )
            let startFrame = frameRange.lowerBound
            let endFrame = frameRange.upperBound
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
        var neighborhoodExitCursor = cursor
        if let rightRealAfterIndex {
            let nextStartFrame = FrameClockSync.frame(
                for: displayedAfter[rightRealAfterIndex].start,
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
                neighborhoodExitCursor = nextStartFrame
            }
            // Same fail-closed cursor-propagation guard as the timing splice:
            // the reused suffix rows are only exact while the builder's running
            // cursor entering the first of them is unchanged. Overlapping
            // captions can carry it past the neighborhood and move a later
            // synthesized gap.
            let previousExitCursor: Int? = endRowExclusive == 0
                ? 0
                : timelineSubtitleFrameIndex.maxUpperBound(
                    throughSortedOffset: endRowExclusive - 1
                )
            guard previousExitCursor == neighborhoodExitCursor else {
                return nil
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

        let rowResultCount = timelineSubtitles.count
            - (endRowExclusive - anchorRowOffset)
            + newNeighborhood.count
        // Gap rows make this column roughly twice the caption count. Construct
        // its count-changing splice directly at final capacity as well; suffix
        // gap-index repair can then mutate the already-unique buffer in place.
        var rows: [SubtitleSegment] = []
        rows.reserveCapacity(rowResultCount)
        rows.append(contentsOf: timelineSubtitles[..<anchorRowOffset])
        rows.append(contentsOf: newNeighborhood)
        rows.append(contentsOf: timelineSubtitles[endRowExclusive...])
        let suffixRowStart = anchorRowOffset + newNeighborhood.count

        // Positional index fixup for SYNTHESIZED suffix gap rows (fresh builds
        // assign them displayRows.count + 1). Canonical silence segments keep
        // their persistent index — membership in the canonical set decides.
        let canonicalSuffixGapIDs = afterEnd < displayedAfter.count
            ? Set(
                displayedAfter[afterEnd...]
                    .lazy
                    .filter(\.isGap)
                    .map(\.id)
            )
            : Set<UUID>()
        if suffixRowStart < rows.count {
            for position in suffixRowStart..<rows.count {
                let row = rows[position]
                guard row.isGap,
                      !canonicalSuffixGapIDs.contains(row.id) else {
                    continue
                }
                if row.index != position + 1 {
                    rows[position] = row.updatingIndex(position + 1)
                }
            }
        }
        // Source projection can normalize persistent indexes outside the
        // timing/order neighborhood. Synchronize those canonical rows without
        // rebuilding any gap topology.
        if normalizesPersistentIndices {
            for position in rows.indices {
                guard let currentIndex = indexByID[rows[position].id],
                      rows[position].index != currentIndex else {
                    continue
                }
                rows[position] = rows[position].updatingIndex(currentIndex)
            }
        }

        // Frame indexes: prefix preserved, replaced region + shifted tail rebuilt.
        let displayedFrameIndex: FrameClockSegmentIndex
        let timelineFrameIndex: FrameClockSegmentIndex
        if requiresGlobalIndexRefresh {
            // Index is part of the immutable lookup entry's tie-break and
            // payload. Recreate just the two indexes when projection changed
            // metadata outside the local replacement; row/gap/overlap work is
            // still retained.
            displayedFrameIndex = FrameClockSegmentIndex(
                subtitles: displayedAfter,
                fps: normalizedFPS
            )
            timelineFrameIndex = FrameClockSegmentIndex(
                subtitles: rows,
                fps: normalizedFPS
            )
        } else if beforeCount == afterCount,
                  beforeRange.count == afterEnd - beforeRange.lowerBound,
                  windowLower < afterEnd,
                  endRowExclusive - anchorRowOffset == newNeighborhood.count,
                  !newNeighborhood.isEmpty,
                  let localDisplayedFrameIndex = displayedSubtitleFrameIndex
                    .replacingContiguousEntries(
                        atSortedOffsets: windowLower...(afterEnd - 1),
                        with: Array(displayedAfter[windowLower..<afterEnd]),
                        fps: normalizedFPS
                    ),
                  let localTimelineFrameIndex = timelineSubtitleFrameIndex
                    .replacingContiguousEntries(
                        atSortedOffsets: anchorRowOffset...(endRowExclusive - 1),
                        with: newNeighborhood,
                        fps: normalizedFPS
                    ) {
            // Same-count reorder: both canonical and gap-row offsets outside
            // the neighborhood stay fixed. Patch only the local immutable
            // entries instead of rebuilding a 1,290-caption tail.
            displayedFrameIndex = localDisplayedFrameIndex
            timelineFrameIndex = localTimelineFrameIndex
        } else {
            guard let rebuiltDisplayedFrameIndex = displayedSubtitleFrameIndex.rebuildingTail(
                replacingOffsets: windowLower..<beforeRange.upperBound,
                with: Array(displayedAfter[windowLower..<afterEnd]),
                suffixSegments: displayedAfter[afterEnd...],
                fps: normalizedFPS
            ) else {
                return nil
            }
            guard let rebuiltTimelineFrameIndex = timelineSubtitleFrameIndex.rebuildingTail(
                replacingOffsets: anchorRowOffset..<endRowExclusive,
                with: newNeighborhood,
                suffixSegments: rows[suffixRowStart...],
                fps: normalizedFPS
            ) else {
                return nil
            }
            displayedFrameIndex = rebuiltDisplayedFrameIndex
            timelineFrameIndex = rebuiltTimelineFrameIndex
        }

        let beforeOverlapEnd = max(windowLower + 1, beforeRange.upperBound)
        let afterOverlapEnd = max(windowLower + 1, afterEnd)
        guard beforeOverlapEnd <= beforeCount,
              afterOverlapEnd <= afterCount,
              let overlappingIDs = Self.refreshedOverlapWarningIDs(
                before: displayedSubtitles,
                after: displayedAfter,
                beforeChangedRange: windowLower..<beforeOverlapEnd,
                afterChangedRange: windowLower..<afterOverlapEnd,
                beforeFrameIndex: displayedSubtitleFrameIndex,
                afterFrameIndex: displayedFrameIndex,
                previousWarningIDs: overlappingSubtitleIDs,
                rawCanvasTotalFrames: storedVideoTotalFrames ?? rawCanvasTotalFrames,
                normalizedFPS: normalizedFPS
              ) else {
            return nil
        }

        guard let presentationSegments = presentationSegments(
            replacing: anchorRowOffset..<endRowExclusive,
            with: newNeighborhood,
            normalizedFPS: normalizedFPS
        ) else {
            return nil
        }
        return ContentViewModel.TimelineCache(
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: sourceFingerprint,
                fpsMilliframe: signature.fpsMilliframe,
                totalFrames: signature.totalFrames
            ),
            displayedSubtitles: displayedAfter,
            timelineTotalFrames: timelineTotalFrames,
            timelineDurationFrameTime: timelineDurationFrameTime,
            editorSubtitles: rows,
            timelineSubtitles: rows,
            timelinePresentationSegments: presentationSegments,
            displayedSubtitleFrameIndex: displayedFrameIndex,
            timelineSubtitleFrameIndex: timelineFrameIndex,
            playbackBoundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot(
                frameIndex: timelineFrameIndex
            ),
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

/// Classified difference between two canonical subtitle arrays, computed by
/// stripping the fully-equal prefix and suffix. Pure and unit-testable.
enum TimelineSpliceEditScript: Equatable {
    /// Arrays are element-wise identical (only the revision advanced).
    case unchanged
    /// Timing/content/order are identical; source projection only normalized
    /// the persistent presentation indexes.
    case indexOnly
    /// One segment changed its text and nothing else. Frame projections, rows,
    /// gaps, overlaps and the video envelope are all timing-derived, so the
    /// whole cache survives an in-place text swap on that one entry.
    case textOnly(offset: Int)
    /// Same count and IDs; the differing middle changes segment timing only.
    case timingOnly(span: ClosedRange<Int>)
    /// A bounded middle region was replaced (count change, reorder, field
    /// rewrite — add/delete/split/merge and neighbor-crossing moves).
    case replacement(beforeRange: Range<Int>)
    /// Same bounded content replacement, accompanied by legacy source-
    /// projection normalization of persistent indexes outside that region.
    case replacementWithIndexNormalization(beforeRange: Range<Int>)
    /// The edit is too wide (ripple/renumber/bulk) or otherwise out of scope.
    case unsupported
}

extension ContentViewModel {
    struct TimelineCacheSpliceInstallResult {
        let installed: Bool
        let presentationReplacementRange: Range<Int>?
    }

    /// Default bound on how wide a replaced middle may be before the splice
    /// declines in favor of the full rebuild (ripple-deletes and renumber
    /// sweeps rewrite most of the document — splicing them would just be a
    /// worse rebuild).
    nonisolated static let timelineSpliceMaximumReplacementWidth = 64

    /// Resolves the exact presentation-row splice from the canonical range
    /// already supplied by a timing or structural edit. This mirrors
    /// `TimelineCache.replacingSegments`' row neighborhood and avoids comparing
    /// the unchanged prefix/suffix of a 2,000-row presentation document.
    nonisolated static func timelinePresentationReplacementRange(
        previousCache: TimelineCache,
        after rawSubtitles: [SubtitleSegment],
        canonicalBeforeRange beforeRange: Range<Int>
    ) -> Range<Int>? {
        let previousSubtitles = previousCache.displayedSubtitles
        guard beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= previousSubtitles.count else {
            return nil
        }
        let suffixLength = previousSubtitles.count - beforeRange.upperBound
        let afterEnd = rawSubtitles.count - suffixLength
        guard afterEnd >= beforeRange.lowerBound else { return nil }

        var leftRealIndex: Int?
        var scan = beforeRange.lowerBound - 1
        while scan >= 0 {
            if !rawSubtitles[scan].isGap {
                leftRealIndex = scan
                break
            }
            scan -= 1
        }
        var rightRealAfterIndex: Int?
        scan = afterEnd
        while scan < rawSubtitles.count {
            if !rawSubtitles[scan].isGap {
                rightRealAfterIndex = scan
                break
            }
            scan += 1
        }

        let lowerBound: Int
        if let leftRealIndex {
            guard previousSubtitles.indices.contains(leftRealIndex),
                  let rowOffset = previousCache.timelineSubtitleFrameIndex
                    .sortedOffset(id: previousSubtitles[leftRealIndex].id) else {
                return nil
            }
            lowerBound = rowOffset
        } else {
            lowerBound = 0
        }
        let upperBound: Int
        if let rightRealAfterIndex {
            guard rawSubtitles.indices.contains(rightRealAfterIndex),
                  let rowOffset = previousCache.timelineSubtitleFrameIndex
                    .sortedOffset(id: rawSubtitles[rightRealAfterIndex].id) else {
                return nil
            }
            upperBound = rowOffset
        } else {
            upperBound = previousCache.timelinePresentationSegments.count
        }
        guard lowerBound <= upperBound else { return nil }
        return lowerBound..<upperBound
    }

    nonisolated static func timelineSpliceContentEqualIgnoringIndex(
        _ lhs: SubtitleSegment,
        _ rhs: SubtitleSegment
    ) -> Bool {
        lhs.id == rhs.id
            && lhs.start == rhs.start
            && lhs.end == rhs.end
            && lhs.text == rhs.text
            && lhs.speaker == rhs.speaker
            && lhs.speakerLineAssignments == rhs.speakerLineAssignments
            && lhs.speakerAvatarLinePerformances
                == rhs.speakerAvatarLinePerformances
            && lhs.isGap == rhs.isGap
            && lhs.source == rhs.source
    }

    /// Commits a structural edit whose exact bounded replacement is already
    /// known by the owner. The Published property still performs every cache,
    /// learning and presentation side effect.
    func commitSubtitles(
        _ updated: [SubtitleSegment],
        replacingBeforeRange beforeRange: Range<Int>
    ) {
        pendingSubtitleTimelineEditScript = .replacement(beforeRange: beforeRange)
        subtitles = updated
        pendingSubtitleTimelineEditScript = nil
    }

    /// Strips the common prefix/suffix and classifies the remaining middle.
    nonisolated static func timelineSpliceEditScript(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        maximumReplacementWidth: Int = timelineSpliceMaximumReplacementWidth
    ) -> TimelineSpliceEditScript {
        let beforeCount = before.count
        let afterCount = after.count
        let sharedLimit = min(beforeCount, afterCount)
        var prefixCount = 0
        while prefixCount < sharedLimit,
              timelineSpliceContentEqualIgnoringIndex(
                before[prefixCount],
                after[prefixCount]
              ) {
            prefixCount += 1
        }
        var suffixCount = 0
        while suffixCount < sharedLimit - prefixCount,
              timelineSpliceContentEqualIgnoringIndex(
                before[beforeCount - 1 - suffixCount],
                after[afterCount - 1 - suffixCount]
              ) {
            suffixCount += 1
        }
        let beforeMiddle = prefixCount..<(beforeCount - suffixCount)
        let afterMiddle = prefixCount..<(afterCount - suffixCount)
        if beforeMiddle.isEmpty && afterMiddle.isEmpty {
            return before == after ? .unchanged : .indexOnly
        }
        let hasIndexNormalization = beforeCount == afterCount
            && before.indices.contains { position in
                before[position].id == after[position].id
                    && before[position].index != after[position].index
            }
        if beforeMiddle.count == afterMiddle.count {
            var timingOnly = true
            for offset in 0..<beforeMiddle.count {
                let previous = before[beforeMiddle.lowerBound + offset]
                let current = after[afterMiddle.lowerBound + offset]
                guard current.id == previous.id,
                      current.text == previous.text,
                      current.speaker == previous.speaker,
                      current.speakerLineAssignments == previous.speakerLineAssignments,
                      current.speakerAvatarLinePerformances
                        == previous.speakerAvatarLinePerformances,
                      current.isGap == previous.isGap,
                      current.source == previous.source else {
                    timingOnly = false
                    break
                }
            }
            if timingOnly, !hasIndexNormalization {
                return .timingOnly(span: beforeMiddle.lowerBound...(beforeMiddle.upperBound - 1))
            }
        }
        // Single-row text rewrite (the editor row commit, voice/word correction,
        // recognition text patch). Everything the cache derives besides the row
        // string itself is timing-derived, so this is an O(1) entry swap instead
        // of the bounded-replacement tail rebuild it used to classify as. Wider
        // text-only rewrites stay on the replacement path — one `replacingText`
        // per row would copy the row arrays once per row.
        if beforeMiddle.count == 1, afterMiddle.count == 1 {
            let previous = before[beforeMiddle.lowerBound]
            let current = after[afterMiddle.lowerBound]
            if current.id == previous.id,
               current.start == previous.start,
               current.end == previous.end,
               current.speaker == previous.speaker,
               current.speakerLineAssignments == previous.speakerLineAssignments,
               current.speakerAvatarLinePerformances
                == previous.speakerAvatarLinePerformances,
               current.isGap == previous.isGap,
               current.source == previous.source,
               current.text != previous.text,
               !hasIndexNormalization {
                return .textOnly(offset: afterMiddle.lowerBound)
            }
        }
        guard max(beforeMiddle.count, afterMiddle.count) <= maximumReplacementWidth else {
            return .unsupported
        }
        return hasIndexNormalization
            ? .replacementWithIndexNormalization(beforeRange: beforeMiddle)
            : .replacement(beforeRange: beforeMiddle)
    }

    /// Pure routing from a classified edit script to the matching bounded
    /// splice. The commit-side installer and the equivalence/property tests both
    /// go through this one function, so the proven path is the shipped path.
    /// Returns nil for every shape or precondition the splices decline, and the
    /// caller falls back to the full rebuild.
    nonisolated static func splicedTimelineCache(
        from previousTimelineCache: TimelineCache,
        editScript: TimelineSpliceEditScript,
        after: [SubtitleSegment],
        normalizedFPS: Double,
        quantizationCorrectionFPS: Double?,
        rawCanvasTotalFrames: Int,
        storedVideoTotalFrames: Int? = nil,
        sourceFingerprint: Int
    ) -> TimelineCache? {
        switch editScript {
        case .unchanged:
            // Identical content — only the source revision advanced (e.g. a
            // drag released without change). Reinstall under the new revision.
            return previousTimelineCache.updatingSourceFingerprint(sourceFingerprint)
        case .indexOnly:
            return previousTimelineCache.replacingPersistentIndices(
                rawSubtitles: after,
                normalizedFPS: normalizedFPS,
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                sourceFingerprint: sourceFingerprint
            )
        case .textOnly(let offset):
            guard after.indices.contains(offset) else { return nil }
            return previousTimelineCache.replacingText(
                segmentID: after[offset].id,
                text: after[offset].text,
                sourceFingerprint: sourceFingerprint
            )
        case .timingOnly(let span):
            if let timingSplice = previousTimelineCache.replacingTimings(
                changedSpan: span,
                rawSubtitles: after,
                normalizedFPS: normalizedFPS,
                quantizationCorrectionFPS: quantizationCorrectionFPS,
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                storedVideoTotalFrames: storedVideoTotalFrames,
                sourceFingerprint: sourceFingerprint
            ) {
                return timingSplice
            }
            // A boundary retime can create/remove only its adjacent synthetic
            // gap rows.  The strict timing splice correctly declines when that
            // local topology changes, but the bounded replacement splice can
            // rebuild that exact neighborhood without throwing away the warm
            // document cache.  Keep the same width limit as structural edits;
            // ripple/bulk changes still fail open to the full rebuild.
            let replacementRange = span.lowerBound..<(span.upperBound + 1)
            guard replacementRange.count <= timelineSpliceMaximumReplacementWidth else {
                return nil
            }
            return previousTimelineCache.replacingSegments(
                beforeRange: replacementRange,
                rawSubtitles: after,
                normalizedFPS: normalizedFPS,
                quantizationCorrectionFPS: quantizationCorrectionFPS,
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                storedVideoTotalFrames: storedVideoTotalFrames,
                sourceFingerprint: sourceFingerprint
            )
        case .replacement(let beforeRange):
            return previousTimelineCache.replacingSegments(
                beforeRange: beforeRange,
                rawSubtitles: after,
                normalizedFPS: normalizedFPS,
                quantizationCorrectionFPS: quantizationCorrectionFPS,
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                storedVideoTotalFrames: storedVideoTotalFrames,
                sourceFingerprint: sourceFingerprint
            )
        case .replacementWithIndexNormalization(let beforeRange):
            return previousTimelineCache.replacingSegments(
                beforeRange: beforeRange,
                rawSubtitles: after,
                normalizedFPS: normalizedFPS,
                quantizationCorrectionFPS: quantizationCorrectionFPS,
                rawCanvasTotalFrames: rawCanvasTotalFrames,
                storedVideoTotalFrames: storedVideoTotalFrames,
                sourceFingerprint: sourceFingerprint,
                normalizesPersistentIndices: true
            )
        case .unsupported:
            return nil
        }
    }

    /// The full rebuild this commit will pay for when the splice declines.
    /// Recorded on the model so a device session can read WHY an O(document)
    /// rebuild happened instead of only that one happened.
    nonisolated static func timelineCacheRebuildReason(
        forDeclined editScript: TimelineSpliceEditScript
    ) -> TimelineCacheFullRebuildReason {
        switch editScript {
        case .unchanged:
            return .subtitleUnchangedReinstallDeclined
        case .indexOnly:
            return .subtitleReplacementSpliceDeclined
        case .textOnly:
            return .subtitleTextSpliceDeclined
        case .timingOnly:
            return .subtitleTimingSpliceDeclined
        case .replacement, .replacementWithIndexNormalization:
            return .subtitleReplacementSpliceDeclined
        case .unsupported:
            return .subtitleEditUnsupportedShape
        }
    }

    /// Attempts to keep `timelineCache` warm across a subtitles commit. Runs
    /// from the `subtitles` didSet for every mutation site; self-detecting and
    /// fail-open — unsupported edit shapes or any splice precondition failure
    /// simply leave the cache invalidated for the legacy full rebuild.
    @discardableResult
    func installTimelineTimingSpliceAfterCommit(
        previousTimelineCache: TimelineCache?,
        editScript: TimelineSpliceEditScript
    ) -> TimelineCacheSpliceInstallResult {
        guard let previousTimelineCache else {
            noteTimelineCacheRebuildReason(
                .subtitleEditWithoutWarmCache,
                overridesPending: true
            )
            return TimelineCacheSpliceInstallResult(
                installed: false,
                presentationReplacementRange: nil
            )
        }
        // The C129 playback deferral owns `playbackTimelineCacheSnapshot`, not
        // this commit's visible cache. Skipping the splice while it is armed
        // stopped saving anything once `publishCommittedSubtitlePresentation`
        // became synchronous: that publish reads `timelineDerivedState()` from
        // this same `subtitles` didSet, so an unspliced cache fails its
        // signature check and pays a FULL O(document) rebuild under
        // `signatureMismatch` — while `c129_deferred_cache_rebuild_count` still
        // reports the rebuild as avoided. Splice here so the warm cache carries
        // the new revision; the deferral keeps owning the playback snapshot.
        let after = subtitles
        guard !after.isEmpty else {
            noteTimelineCacheRebuildReason(
                .subtitleDocumentEmptied,
                overridesPending: true
            )
            return TimelineCacheSpliceInstallResult(
                installed: false,
                presentationReplacementRange: nil
            )
        }

        guard let spliced = Self.splicedTimelineCache(
            from: previousTimelineCache,
            editScript: editScript,
            after: after,
            normalizedFPS: canvasVideoState.normalizedFPS,
            quantizationCorrectionFPS: quantizationCorrectionFPS,
            rawCanvasTotalFrames: canvasVideoState.totalFrames,
            storedVideoTotalFrames: storedVideoEnvelopeTotalFrames,
            sourceFingerprint: subtitleSourceRevision
        ) else {
            noteTimelineCacheRebuildReason(
                Self.timelineCacheRebuildReason(forDeclined: editScript),
                overridesPending: true
            )
            return TimelineCacheSpliceInstallResult(
                installed: false,
                presentationReplacementRange: nil
            )
        }
        timelineCache = spliced
        clearPendingTimelineCacheRebuildReason()
        let presentationReplacementRange: Range<Int>?
        switch editScript {
        case .unchanged:
            presentationReplacementRange = 0..<0
        case .textOnly(let offset):
            let segmentID = after[offset].id
            presentationReplacementRange = previousTimelineCache
                .timelineSubtitleFrameIndex.sortedOffset(id: segmentID)
                .map { $0..<$0 + 1 }
        case .timingOnly(let span):
            presentationReplacementRange = Self
                .timelinePresentationReplacementRange(
                    previousCache: previousTimelineCache,
                    after: after,
                    canonicalBeforeRange: span.lowerBound..<(span.upperBound + 1)
                )
        case .replacement(let beforeRange),
             .replacementWithIndexNormalization(let beforeRange):
            presentationReplacementRange = Self
                .timelinePresentationReplacementRange(
                    previousCache: previousTimelineCache,
                    after: after,
                    canonicalBeforeRange: beforeRange
                )
        case .indexOnly:
            presentationReplacementRange = 0..<0
        case .unsupported:
            presentationReplacementRange = nil
        }
        return TimelineCacheSpliceInstallResult(
            installed: true,
            presentationReplacementRange: presentationReplacementRange
        )
    }
}
