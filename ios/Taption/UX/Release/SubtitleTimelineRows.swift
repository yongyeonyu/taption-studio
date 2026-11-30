import Foundation

enum SubtitleBoundaryEdge: String, Sendable {
    case start
    case end
}

enum SubtitleBoundaryDragBehavior: String, Sendable {
    case pairedBoundary
    /// Selected detached diamond: move only that edge inside its available gap.
    case diamondMove
    case singleEdge
    case singleEdgeMove
}

enum SubtitleTimelineRows {
    static let silenceSource = "silence"

    struct ProjectedRows {
        let rows: [SubtitleSegment]
        let frameRanges: [ClosedRange<Int>]
        let presentationSegments: [TimelineSnapshot.Segment]
        let frameIndex: FrameClockSegmentIndex
    }

    static func rows(
        for segments: [SubtitleSegment],
        duration: TimeInterval,
        fps: Double,
        includeLeading: Bool = true,
        includeTrailing: Bool = false,
        assumeSortedByStartTime: Bool = false
    ) -> [SubtitleSegment] {
        projectedRows(
            for: segments,
            precomputedFrameRanges: nil,
            duration: duration,
            fps: fps,
            includeLeading: includeLeading,
            includeTrailing: includeTrailing,
            assumeSortedByStartTime: assumeSortedByStartTime
        ).rows
    }

    /// Builds synthetic silence rows and their frame projections together.
    ///
    /// The cold timeline cache already needs the real-caption projections for
    /// its extent and displayed index. Reusing them here, and returning the
    /// synthetic-row projections, prevents the same timestamps from being
    /// quantized again by every downstream index.
    static func projectedRows(
        for segments: [SubtitleSegment],
        precomputedFrameRanges: [ClosedRange<Int>]?,
        duration: TimeInterval,
        fps: Double,
        includeLeading: Bool = true,
        includeTrailing: Bool = false,
        assumeSortedByStartTime: Bool = false,
        precomputedFrameRate: FrameTimeRate? = nil
    ) -> ProjectedRows {
        let frameRate = precomputedFrameRate ?? FrameTimeQuantizer.rate(for: fps)
        // Cold-rebuild reduction: callers that already proved start-time order
        // (one shared check per rebuild) pass the hint so each stage skips its
        // own O(n) re-verification. `false` preserves the legacy behavior.
        let inputIsSorted = assumeSortedByStartTime || areSortedByStartTime(segments)
        let orderedOffsets: [Int]? = inputIsSorted
            ? nil
            : segments.indices.sorted { lhs, rhs in
                sortedSubtitleSegmentsComparator(segments[lhs], segments[rhs])
            }
        let sourceFrameRanges: [ClosedRange<Int>]
        if let precomputedFrameRanges,
           precomputedFrameRanges.count == segments.count {
            sourceFrameRanges = precomputedFrameRanges
        } else {
            sourceFrameRanges = segments.map {
                FrameClockSync.segmentFrameRange(for: $0, rate: frameRate)
            }
        }
        let durationFrames = FrameTimeQuantizer.frame(
            for: duration,
            rate: frameRate,
            mode: .nearest
        )

        let projectedCapacity = segments.count * 2 + (includeTrailing ? 1 : 0)
        var displayRows: [SubtitleSegment] = []
        displayRows.reserveCapacity(projectedCapacity)
        var displayFrameRanges: [ClosedRange<Int>] = []
        displayFrameRanges.reserveCapacity(projectedCapacity)
        var presentationSegments: [TimelineSnapshot.Segment] = []
        presentationSegments.reserveCapacity(projectedCapacity)
        var frameIndexBuilder = FrameClockSegmentIndex.Builder(
            capacity: projectedCapacity
        )
        var cursorFrame = 0

        for position in segments.indices {
            let sourceOffset = orderedOffsets?[position] ?? position
            let segment = segments[sourceOffset]
            let sourceFrameRange = sourceFrameRanges[sourceOffset]
            let startFrame = sourceFrameRange.lowerBound
            let endFrame = sourceFrameRange.upperBound
            if startFrame > cursorFrame, includeLeading || cursorFrame > 0 {
                let silence = silenceSegment(
                    startFrame: cursorFrame,
                    endFrame: startFrame,
                    rate: frameRate,
                    index: displayRows.count + 1
                )
                let silenceRange = cursorFrame...startFrame
                displayRows.append(silence)
                displayFrameRanges.append(silenceRange)
                presentationSegments.append(
                    TimelineSnapshot.presentationSegment(
                        from: silence,
                        rate: frameRate
                    )
                )
                frameIndexBuilder.append(
                    segment: silence,
                    frameRange: silenceRange
                )
            }
            displayRows.append(segment)
            displayFrameRanges.append(sourceFrameRange)
            presentationSegments.append(
                TimelineSnapshot.presentationSegment(
                    from: segment,
                    rate: frameRate
                )
            )
            frameIndexBuilder.append(
                segment: segment,
                frameRange: sourceFrameRange
            )
            cursorFrame = max(cursorFrame, endFrame)
        }

        let totalFrames = max(durationFrames, cursorFrame)
        if includeTrailing, cursorFrame < totalFrames {
            let silence = silenceSegment(
                startFrame: cursorFrame,
                endFrame: totalFrames,
                rate: frameRate,
                index: displayRows.count + 1
            )
            let silenceRange = cursorFrame...totalFrames
            displayRows.append(silence)
            displayFrameRanges.append(silenceRange)
            presentationSegments.append(
                TimelineSnapshot.presentationSegment(
                    from: silence,
                    rate: frameRate
                )
            )
            frameIndexBuilder.append(
                segment: silence,
                frameRange: silenceRange
            )
        }

        return ProjectedRows(
            rows: displayRows,
            frameRanges: displayFrameRanges,
            presentationSegments: presentationSegments,
            frameIndex: frameIndexBuilder.build(subtitles: displayRows)
        )
    }

    static func silenceSegment(startFrame: Int, endFrame: Int, fps: Double, index: Int) -> SubtitleSegment {
        silenceSegment(
            startFrame: startFrame,
            endFrame: endFrame,
            rate: FrameTimeQuantizer.rate(for: fps),
            index: index
        )
    }

    private static func silenceSegment(
        startFrame: Int,
        endFrame: Int,
        rate: FrameTimeRate,
        index: Int
    ) -> SubtitleSegment {
        let normalizedStartFrame = max(0, startFrame)
        let normalizedEndFrame = max(normalizedStartFrame + 1, endFrame)
        return SubtitleSegment(
            timelineSilenceID: stableSilenceID(
                startFrame: normalizedStartFrame,
                endFrame: normalizedEndFrame
            ),
            index: index,
            start: FrameTimeQuantizer.time(for: normalizedStartFrame, rate: rate),
            end: FrameTimeQuantizer.time(for: normalizedEndFrame, rate: rate),
            source: silenceSource
        )
    }

    nonisolated static func renumber(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        sortedSubtitleSegments(segments)
            .enumerated()
            .map { offset, segment in
                segment.updatingIndex(offset + 1)
            }
    }

    /// Preserves the input array when it is already in timeline order. Release
    /// edits can then restore persistent cue indices without first rewriting
    /// every row to a temporary contiguous index.
    nonisolated static func ordered(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        areSortedByStartTime(segments) ? segments : sortedSubtitleSegments(segments)
    }

    /// Returns the stable insertion point for one row in an already ordered
    /// subtitle document without sorting and remapping the full collection.
    nonisolated static func insertionIndex(
        for segment: SubtitleSegment,
        in sortedSegments: [SubtitleSegment]
    ) -> Int {
        var lowerBound = 0
        var upperBound = sortedSegments.count
        while lowerBound < upperBound {
            let midpoint = lowerBound + (upperBound - lowerBound) / 2
            if sortedSubtitleSegmentsComparator(sortedSegments[midpoint], segment) {
                lowerBound = midpoint + 1
            } else {
                upperBound = midpoint
            }
        }
        return lowerBound
    }

    static func correctingQuantizationOverlaps(
        for segments: [SubtitleSegment],
        fps: Double,
        assumeSortedByStartTime: Bool = false
    ) -> [SubtitleSegment] {
        guard segments.count > 1 else { return segments }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        if assumeSortedByStartTime || areSortedByStartTime(segments) {
            return correctingQuantizationOverlaps(
                for: segments,
                normalizedFPS: normalizedFPS,
                orderedOffsets: segments.indices
            )
        }
        let sortedOffsets = segments.indices.sorted { lhs, rhs in
            sortedSubtitleSegmentsComparator(segments[lhs], segments[rhs])
        }
        return correctingQuantizationOverlaps(
            for: segments,
            normalizedFPS: normalizedFPS,
            orderedOffsets: sortedOffsets
        )
    }

    private static func correctingQuantizationOverlaps<Offsets: Sequence>(
        for segments: [SubtitleSegment],
        normalizedFPS: Double,
        orderedOffsets: Offsets
    ) -> [SubtitleSegment] where Offsets.Element == Int {
        let oneFrameDuration = FrameTimeQuantizer.frameDurationSeconds(fps: normalizedFPS)

        var corrected = segments
        var previousOffset: Int?

        for currentOffset in orderedOffsets {
            let current = corrected[currentOffset]
            guard !current.isGap,
                  current.start.isFinite,
                  current.end.isFinite,
                  current.end > current.start else {
                continue
            }

            if let previousOffset {
                let previous = corrected[previousOffset]
                let overlapDuration = previous.end - current.start
                if overlapDuration > 0,
                   overlapDuration <= oneFrameDuration + 0.000001,
                   shouldTrimQuantizationBoundaryOverlap(
                       previousEnd: previous.end,
                       currentStart: current.start,
                       fps: normalizedFPS
                   ),
                   current.start > previous.start {
                    corrected[previousOffset] = previous.replacingFrameQuantizedEnd(current.start)
                }
            }
            previousOffset = currentOffset
        }

        return corrected
    }

    /// SEGEDT1130 switch for the negative check of the stored-silence rules.
    static let fitsStoredSilenceRows = true

    /// SEGEDT1130: `updatingTiming(start:end:)` pads every row to 0.1 s. A
    /// stored silence row an edit shrank below that would be padded back over
    /// the subtitle beside it, so it is removed instead; the derived timeline
    /// shows the remaining hole as silence.
    static func storedSilenceRowSurvives(
        _ row: SubtitleSegment,
        startFrame: Int,
        endFrame: Int,
        fps: Double
    ) -> Bool {
        guard fitsStoredSilenceRows, row.isGap else { return true }
        let minimumFrames = max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
        return endFrame - startFrame >= minimumFrames
    }

    /// SEGEDT1130: keeps stored silence rows out of the subtitles around
    /// them after an edit. Each silence row is clipped to the room between
    /// the subtitles before and after it; one left under 0.1 s is removed.
    /// Subtitles are never changed. `rows` must be ordered by start time.
    /// Returns nil when no silence row had to give way.
    static func fittingStoredSilenceRows(
        in rows: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment]? {
        guard fitsStoredSilenceRows, rows.contains(where: \.isGap) else { return nil }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let ranges = rows.map { FrameClockSync.segmentFrameRange(for: $0, fps: normalizedFPS) }
        // Start of the next subtitle after each offset.
        var nextSubtitleStart = [Int](repeating: Int.max, count: rows.count)
        var upcoming = Int.max
        for offset in rows.indices.reversed() {
            nextSubtitleStart[offset] = upcoming
            if !rows[offset].isGap { upcoming = ranges[offset].lowerBound }
        }
        var result: [SubtitleSegment] = []
        result.reserveCapacity(rows.count)
        var previousSubtitleEnd = Int.min
        var didChange = false
        for (offset, row) in rows.enumerated() {
            let range = ranges[offset]
            guard row.isGap else {
                previousSubtitleEnd = max(previousSubtitleEnd, range.upperBound)
                result.append(row)
                continue
            }
            let start = max(range.lowerBound, previousSubtitleEnd)
            let end = min(range.upperBound, nextSubtitleStart[offset])
            if start == range.lowerBound, end == range.upperBound {
                result.append(row)
                continue
            }
            didChange = true
            guard storedSilenceRowSurvives(row, startFrame: start, endFrame: end, fps: normalizedFPS) else {
                continue
            }
            result.append(row.updatingTiming(
                start: FrameClockSync.time(for: start, fps: normalizedFPS),
                end: FrameClockSync.time(for: end, fps: normalizedFPS)
            ))
        }
        return didChange ? result : nil
    }

    /// SEGEDT1130: two rows that meet on the same frame can differ by a few
    /// ulps (`start + 0.1` against a frame-grid time). That is contact, not
    /// overlap; one microsecond is far below a frame at any supported rate.
    static let overlapTolerance: TimeInterval = 0.000_001

    static func overlappingSegmentIDs(
        for segments: [SubtitleSegment],
        fps: Double? = nil,
        alreadyCorrectedForQuantization: Bool = false,
        assumeSortedByStartTime: Bool = false
    ) -> Set<UUID> {
        guard segments.count > 1 else { return [] }

        let normalizedFPS = fps.map { FrameClockSync.normalizeFPS($0) }
        let sourceSegments = alreadyCorrectedForQuantization
            ? segments
            : (normalizedFPS.map {
                correctingQuantizationOverlaps(
                    for: segments,
                    fps: $0,
                    assumeSortedByStartTime: assumeSortedByStartTime
                )
            } ?? segments)
        // The normal imported-SRT shape is a valid, start-ordered list of
        // non-overlapping real captions. The cold timeline-cache builder has
        // already proved that ordering and corrected sub-frame boundaries, so
        // one allocation-free sweep can prove the empty result without
        // constructing filtered arrays, same-start dictionaries, active
        // buffers, or a Set. Any exceptional row falls through to the exact
        // legacy conflict algorithm below.
        if assumeSortedByStartTime,
           hasOnlyValidNonOverlappingRealSegments(sourceSegments) {
            return []
        }
        let validSegments = sourceSegments.filter {
            $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        guard validSegments.count > 1 else { return [] }
        let realSegments = sourceSegments.filter {
            !$0.isGap && $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        // A filtered subsequence of start-time-ordered input stays ordered, so
        // the caller's sorted hint carries through to the sweep input.
        let sortedSegments = (assumeSortedByStartTime || areSortedByStartTime(realSegments))
            ? realSegments
            : realSegments.sorted(by: sortedSubtitleSegmentsComparator)

        var overlappingIDs = Set<UUID>()
        if realSegments.count > 1 {
            let sameStartConflicts = sameStartConflicts(in: sortedSegments, fps: normalizedFPS)
            var active: [ActiveOverlapSegment] = []

            for segment in sortedSegments {
                let segmentStart = startKey(for: segment.start, fps: normalizedFPS)
                var activeWriteIndex = 0
                for activeIndex in 0..<active.count {
                    if active[activeIndex].end > segment.start + overlapTolerance {
                        active[activeWriteIndex] = active[activeIndex]
                        activeWriteIndex += 1
                    }
                }
                if activeWriteIndex < active.count {
                    active.removeLast(active.count - activeWriteIndex)
                }

                if activeWriteIndex > 0 {
                    let segmentIsSameStartConflict = sameStartConflicts[segment.id] != nil
                    var hasConflict = false
                    var hasActiveSameStartConflict = false

                    for index in 0..<activeWriteIndex {
                        let activeSegment = active[index]
                        if activeSegment.sameStartConflict {
                            hasActiveSameStartConflict = true
                        }

                        let isConflict = segmentIsSameStartConflict
                            || !activeSegment.sameStartConflict
                            || segmentStart == activeSegment.startKey
                            || activeSegment.sameStartConflictClearsAt.map { segment.start < $0 } == true
                        if !isConflict {
                            continue
                        }

                        hasConflict = true
                        overlappingIDs.insert(segment.id)
                        overlappingIDs.insert(activeSegment.id)
                    }

                    if !hasConflict && hasActiveSameStartConflict {
                        for index in 0..<activeWriteIndex where active[index].sameStartConflict {
                            overlappingIDs.insert(active[index].id)
                        }
                    }
                }

                active.append(
                    ActiveOverlapSegment(
                        id: segment.id,
                        end: segment.end,
                        startKey: segmentStart,
                        sameStartConflictClearsAt: sameStartConflicts[segment.id]?.clearsAt
                    )
                )
            }
        }

        // Silence rows are real editor entries during progressive recognition.
        // Treat any strict overlap involving a silence row as a conflict while
        // retaining the specialized same-start behavior above for real captions.
        if validSegments.contains(where: \.isGap) {
            let orderedValidSegments = (assumeSortedByStartTime || areSortedByStartTime(validSegments))
                ? validSegments
                : validSegments.sorted(by: sortedSubtitleSegmentsComparator)
            var activeWithGaps: [(id: UUID, end: TimeInterval, isGap: Bool)] = []
            for segment in orderedValidSegments {
                activeWithGaps.removeAll { $0.end <= segment.start + overlapTolerance }
                for activeSegment in activeWithGaps
                where segment.isGap || activeSegment.isGap {
                    overlappingIDs.insert(segment.id)
                    overlappingIDs.insert(activeSegment.id)
                }
                activeWithGaps.append((segment.id, segment.end, segment.isGap))
            }
        }

        return overlappingIDs
    }

    private static func hasOnlyValidNonOverlappingRealSegments(
        _ segments: [SubtitleSegment]
    ) -> Bool {
        guard let first = segments.first,
              !first.isGap,
              first.start.isFinite,
              first.end.isFinite,
              first.end > first.start else {
            return false
        }

        var previousEnd = first.end
        for segment in segments.dropFirst() {
            guard !segment.isGap,
                  segment.start.isFinite,
                  segment.end.isFinite,
                  segment.end > segment.start,
                  previousEnd <= segment.start + overlapTolerance else {
                return false
            }
            previousEnd = segment.end
        }
        return true
    }

    private nonisolated static func sortedSubtitleSegments(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        segments.sorted(by: sortedSubtitleSegmentsComparator)
    }

    private nonisolated static let sortedSubtitleSegmentsComparator: (SubtitleSegment, SubtitleSegment) -> Bool = {
        lhs, rhs in
        if lhs.start == rhs.start {
            if lhs.end == rhs.end {
                return lhs.index < rhs.index
            }
            return lhs.end < rhs.end
        }
        return lhs.start < rhs.start
    }

    private struct ActiveOverlapSegment {
        let id: UUID
        let end: TimeInterval
        let startKey: Int64
        let sameStartConflictClearsAt: TimeInterval?

        var sameStartConflict: Bool {
            sameStartConflictClearsAt != nil
        }
    }

    private struct SameStartConflict {
        let clearsAt: TimeInterval
    }

    private static func sameStartConflicts(in segments: [SubtitleSegment], fps: Double?) -> [UUID: SameStartConflict] {
        guard segments.count > 1 else { return [:] }

        var conflicts: [UUID: SameStartConflict] = [:]
        var index = 0
        while index < segments.count {
            let start = startKey(for: segments[index].start, fps: fps)
            var nextIndex = index + 1
            var clearAt = segments[index].end
            while nextIndex < segments.count && startKey(for: segments[nextIndex].start, fps: fps) == start {
                if segments[nextIndex].end < clearAt {
                    clearAt = segments[nextIndex].end
                }
                nextIndex += 1
            }

            if nextIndex - index > 1 {
                for segmentIndex in index..<nextIndex {
                    conflicts[segments[segmentIndex].id] = SameStartConflict(clearsAt: clearAt)
                }
            }

            index = nextIndex
        }

        return conflicts
    }

    /// Internal so cold-rebuild callers (`timelineDerivedState`) can verify
    /// start-time order once and thread the result through every stage via
    /// `assumeSortedByStartTime` instead of re-checking per stage.
    nonisolated static func areSortedByStartTime(_ segments: [SubtitleSegment]) -> Bool {
        guard segments.count > 1 else { return true }
        for index in 1..<segments.count {
            let previous = segments[index - 1]
            let current = segments[index]
            if previous.start > current.start {
                return false
            }
            if previous.start == current.start {
                if previous.end > current.end {
                    return false
                }
                if previous.end == current.end && previous.index > current.index {
                    return false
                }
            }
        }
        return true
    }

    private static func startKey(for time: TimeInterval, fps: Double?) -> Int64 {
        if let fps {
            return Int64(FrameClockSync.frame(for: time, fps: fps, mode: .nearest))
        }
        return Int64((max(0, time) * 1_000_000).rounded())
    }

    private static func shouldTrimQuantizationBoundaryOverlap(
        previousEnd: TimeInterval,
        currentStart: TimeInterval,
        fps: Double
    ) -> Bool {
        !(isFrameAligned(previousEnd, fps: fps) && isFrameAligned(currentStart, fps: fps))
    }

    private static func isFrameAligned(_ time: TimeInterval, fps: Double) -> Bool {
        let normalizedFPS = FrameTimeQuantizer.normalizeFPS(fps)
        let snapped = FrameTimeQuantizer.snappedTime(
            time,
            fps: normalizedFPS,
            mode: .nearest
        )
        let tolerance = max(
            0.000_000_001,
            FrameTimeQuantizer.frameDurationSeconds(fps: normalizedFPS) * 0.000_001
        )
        return abs(max(0, time) - snapped) <= tolerance
    }

    private static func stableSilenceID(startFrame: Int, endFrame: Int) -> UUID {
        var hash: UInt64 = 0xcbf29ce484222325
        let start = UInt64(max(0, startFrame))
        hash ^= start & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 8) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 16) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 24) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 32) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 40) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 48) & 0xff; hash &*= 0x100000001b3
        hash ^= (start >> 56) & 0xff; hash &*= 0x100000001b3
        let end = UInt64(max(0, endFrame))
        hash ^= end & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 8) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 16) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 24) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 32) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 40) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 48) & 0xff; hash &*= 0x100000001b3
        hash ^= (end >> 56) & 0xff; hash &*= 0x100000001b3

        // Preserve the historical `00000000-0000-4000-8000-XXXXXXXXXXXX`
        // identity byte-for-byte without allocating a formatted String and
        // reparsing it for every synthetic silence row.
        let suffix = hash & 0x0000ffffffffffff
        return UUID(uuid: (
            0, 0, 0, 0,
            0, 0,
            0x40, 0,
            0x80, 0,
            UInt8(truncatingIfNeeded: suffix >> 40),
            UInt8(truncatingIfNeeded: suffix >> 32),
            UInt8(truncatingIfNeeded: suffix >> 24),
            UInt8(truncatingIfNeeded: suffix >> 16),
            UInt8(truncatingIfNeeded: suffix >> 8),
            UInt8(truncatingIfNeeded: suffix)
        ))
    }
}

private extension SubtitleSegment {
    /// Synthetic timeline gaps have no speaker payload by construction. Assign
    /// that canonical representation directly instead of routing every cold
    /// cache gap through the general imported-caption speaker normalizer.
    nonisolated init(
        timelineSilenceID: UUID,
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        source: String
    ) {
        id = timelineSilenceID
        self.index = index
        self.start = start
        self.end = end
        text = ""
        speaker = nil
        speakerLineAssignments = nil
        speakerAvatarLinePerformances = nil
        isGap = true
        self.source = source
    }
}

private extension SubtitleSegment {
    func replacingFrameQuantizedEnd(_ newEnd: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: newEnd,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            speakerAvatarLinePerformances: speakerAvatarLinePerformances,
            isGap: isGap,
            source: source
        )
    }
}
