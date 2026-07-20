import Foundation

enum SubtitleBoundaryEdge: String, Sendable {
    case start
    case end
}

enum SubtitleBoundaryDragBehavior: String, Sendable {
    case pairedBoundary
    case singleEdge
    case singleEdgeMove
}

enum SubtitleTimelineRows {
    static let silenceSource = "silence"

    static func rows(
        for segments: [SubtitleSegment],
        duration: TimeInterval,
        fps: Double,
        includeLeading: Bool = true,
        includeTrailing: Bool = false,
        assumeSortedByStartTime: Bool = false
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        // Cold-rebuild reduction: callers that already proved start-time order
        // (one shared check per rebuild) pass the hint so each stage skips its
        // own O(n) re-verification. `false` preserves the legacy behavior.
        let sortedSegments = (assumeSortedByStartTime || areSortedByStartTime(segments))
            ? segments
            : sortedSubtitleSegments(segments)
        let durationFrames = FrameClockSync.frameCount(duration: duration, fps: normalizedFPS)

        var displayRows: [SubtitleSegment] = []
        displayRows.reserveCapacity(segments.count * 2 + (includeTrailing ? 1 : 0))
        var cursorFrame = 0

        for segment in sortedSegments {
            let startFrame = FrameClockSync.frame(for: segment.start, fps: normalizedFPS, mode: .nearest)
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: segment.end, fps: normalizedFPS, mode: .nearest)
            )
            if startFrame > cursorFrame, includeLeading || cursorFrame > 0 {
                displayRows.append(
                    silenceSegment(
                        startFrame: cursorFrame,
                        endFrame: startFrame,
                        fps: normalizedFPS,
                        index: displayRows.count + 1
                    )
                )
            }
            displayRows.append(segment)
            cursorFrame = max(cursorFrame, endFrame)
        }

        let totalFrames = max(durationFrames, cursorFrame)
        if includeTrailing, cursorFrame < totalFrames {
            displayRows.append(
                silenceSegment(
                    startFrame: cursorFrame,
                    endFrame: totalFrames,
                    fps: normalizedFPS,
                    index: displayRows.count + 1
                )
            )
        }

        return displayRows
    }

    static func silenceSegment(startFrame: Int, endFrame: Int, fps: Double, index: Int) -> SubtitleSegment {
        let normalizedStartFrame = max(0, startFrame)
        let normalizedEndFrame = max(normalizedStartFrame + 1, endFrame)
        return SubtitleSegment(
            id: stableSilenceID(startFrame: normalizedStartFrame, endFrame: normalizedEndFrame),
            index: index,
            start: FrameClockSync.time(for: normalizedStartFrame, fps: fps),
            end: FrameClockSync.time(for: normalizedEndFrame, fps: fps),
            text: "",
            speaker: nil,
            isGap: true,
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
        let realSegments = sourceSegments.filter {
            !$0.isGap && $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        guard realSegments.count > 1 else { return [] }
        // A filtered subsequence of start-time-ordered input stays ordered, so
        // the caller's sorted hint carries through to the sweep input.
        let sortedSegments = (assumeSortedByStartTime || areSortedByStartTime(realSegments))
            ? realSegments
            : realSegments.sorted(by: sortedSubtitleSegmentsComparator)

        let sameStartConflicts = sameStartConflicts(in: sortedSegments, fps: normalizedFPS)
        var overlappingIDs = Set<UUID>()
        var active: [ActiveOverlapSegment] = []

        for segment in sortedSegments {
            let segmentStart = startKey(for: segment.start, fps: normalizedFPS)
            var activeWriteIndex = 0
            for activeIndex in 0..<active.count {
                if active[activeIndex].end > segment.start {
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

        return overlappingIDs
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
    static func areSortedByStartTime(_ segments: [SubtitleSegment]) -> Bool {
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
        var remaining = UInt64(max(0, startFrame))
        for _ in 0..<8 {
            hash ^= remaining & 0xff
            hash &*= 0x100000001b3
            remaining >>= 8
        }
        remaining = UInt64(max(0, endFrame))
        for _ in 0..<8 {
            hash ^= remaining & 0xff
            hash &*= 0x100000001b3
            remaining >>= 8
        }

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
    func replacingFrameQuantizedEnd(_ newEnd: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: newEnd,
            text: text,
            speaker: speaker,
            isGap: isGap,
            source: source
        )
    }
}
