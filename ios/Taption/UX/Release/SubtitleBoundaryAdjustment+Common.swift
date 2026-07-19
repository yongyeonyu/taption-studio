import Foundation

extension SubtitleBoundaryAdjustment {
    nonisolated static func frameRangesByID(
        from rows: [SubtitleSegment],
        fps: Double
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        var ranges: [UUID: SubtitleBoundaryFrameRange] = [:]
        for segment in rows {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            ranges[segment.id] = SubtitleBoundaryFrameRange(startFrame: range.lowerBound, endFrame: range.upperBound)
        }
        return ranges
    }

    static func maxEndFrame(_ ranges: [UUID: SubtitleBoundaryFrameRange]) -> Int {
        var maxEndFrame = 0
        for range in ranges.values {
            if range.endFrame > maxEndFrame {
                maxEndFrame = range.endFrame
            }
        }
        return maxEndFrame
    }

    static func selectionFrameSpan(
        for selectedRanges: [(UUID, SubtitleBoundaryFrameRange)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !selectedRanges.isEmpty else {
            return `default`
        }
        var minStart = Int.max
        var maxEnd = Int.min
        for (_, range) in selectedRanges {
            minStart = min(minStart, range.startFrame)
            maxEnd = max(maxEnd, range.endFrame)
        }
        return (min: minStart, max: maxEnd)
    }

    static func snapCandidates(
        from rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding segmentID: UUID,
        playheadFrame: Int? = nil,
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty
    ) -> [SubtitleBoundarySnapCandidate] {
        let durationFrame = max(0, totalFrames)
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity((rows.count * 2) + 3 + cutCandidates.count)
        candidates.append(
            SubtitleBoundarySnapCandidate(frame: 0, segmentID: nil, kind: "timeline")
        )
        candidates.append(
            SubtitleBoundarySnapCandidate(
                frame: max(0, durationFrame),
                segmentID: nil,
                kind: "timeline"
            )
        )
        if let playheadFrame {
            candidates.append(
                SubtitleBoundarySnapCandidate(
                    frame: max(0, min(durationFrame, playheadFrame)),
                    segmentID: nil,
                    kind: "playhead"
                )
            )
        }
        candidates.append(contentsOf: cutCandidates.snapCandidates())

        let excludedIndex = rows.firstIndex(where: { $0.id == segmentID })

        for (index, segment) in rows.enumerated() {
            guard segment.id != segmentID else { continue }
            guard let range = ranges[segment.id] else { continue }
            let kind = segment.isGap ? "gap" : "subtitle"

            var excludeStart = false
            if let excludedIndex, index == excludedIndex + 1 {
                if let excludedRange = ranges[segmentID] {
                    if range.startFrame == excludedRange.endFrame {
                        excludeStart = true
                    }
                }
            }

            var excludeEnd = false
            if let excludedIndex, index == excludedIndex - 1 {
                if let excludedRange = ranges[segmentID] {
                    if range.endFrame == excludedRange.startFrame {
                        excludeEnd = true
                    }
                }
            }

            if !excludeStart {
                candidates.append(SubtitleBoundarySnapCandidate(frame: range.startFrame, segmentID: segment.id, kind: kind))
            }
            if !excludeEnd {
                candidates.append(SubtitleBoundarySnapCandidate(frame: range.endFrame, segmentID: segment.id, kind: kind))
            }
        }
        return SubtitleBoundarySnapping.deduplicatedCandidates(candidates)
    }

    static func selectionSnapCandidates(
        from rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        totalFrames: Int,
        excluding selectedIDs: Set<UUID>
    ) -> [SubtitleBoundarySnapCandidate] {
        let durationFrame = max(0, totalFrames)
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity((rows.count * 2) + 2)
        candidates.append(
            SubtitleBoundarySnapCandidate(frame: 0, segmentID: nil, kind: "timeline")
        )
        candidates.append(
            SubtitleBoundarySnapCandidate(
                frame: max(0, durationFrame),
                segmentID: nil,
                kind: "timeline"
            )
        )
        for segment in rows where !selectedIDs.contains(segment.id) {
            guard let range = ranges[segment.id] else { continue }
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.startFrame, segmentID: segment.id, kind: "subtitle"))
            candidates.append(SubtitleBoundarySnapCandidate(frame: range.endFrame, segmentID: segment.id, kind: "subtitle"))
        }
        return SubtitleBoundarySnapping.deduplicatedCandidates(candidates)
    }

    static func minimumFrameCapacity(before index: Int, minimumFrames: Int) -> Int {
        max(0, index) * max(1, minimumFrames)
    }

    static func maximumFrameWithTrailingCapacity(
        after index: Int,
        totalFrames: Int,
        rowCount: Int,
        minimumFrames: Int
    ) -> Int {
        let trailingCount = max(0, rowCount - index - 1)
        return max(0, totalFrames - trailingCount * max(1, minimumFrames))
    }

    static func moveMinimumFrameCapacity(
        rows: [SubtitleSegment],
        before index: Int,
        minimumFrames: Int
    ) -> Int {
        guard index > 0 else { return 0 }
        return rows[..<index].reduce(0) { total, segment in
            total + (segment.isGap ? 0 : max(1, minimumFrames))
        }
    }

    static func moveMinimumFrameCapacity(
        rows: [SubtitleSegment],
        after index: Int,
        minimumFrames: Int
    ) -> Int {
        guard index < rows.count - 1 else { return 0 }
        return rows[(index + 1)...].reduce(0) { total, segment in
            total + (segment.isGap ? 0 : max(1, minimumFrames))
        }
    }

    static func closestFrame(
        to requestedFrame: Int,
        candidates: [Int],
        minimumFrame: Int,
        maximumFrame: Int
    ) -> Int {
        let clampedMinimum = max(minimumFrame, min(maximumFrame, requestedFrame))
        guard !candidates.isEmpty else {
            return clampedMinimum
        }

        var bestFrame = clampedMinimum
        var bestDistance = Int.max

        for candidate in candidates {
            let clampedCandidate = max(minimumFrame, min(maximumFrame, candidate))
            let distance = abs(clampedCandidate - requestedFrame)
            if distance < bestDistance || (distance == bestDistance && clampedCandidate < bestFrame) {
                bestDistance = distance
                bestFrame = clampedCandidate
            }
        }

        return bestFrame
    }

    static func effectivePushMinimumFrames(for segment: SubtitleSegment, minimumFrames: Int) -> Int {
        segment.isGap ? 0 : max(1, minimumFrames)
    }

    static func setEndAndPushLeft(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        index: Int,
        endFrame: Int,
        minimumFrames: Int
    ) {
        guard rows.indices.contains(index) else { return }
        let segment = rows[index]
        guard let range = ranges[segment.id] else { return }
        let minFrames = max(1, minimumFrames)
        let effectiveMinFrames = effectivePushMinimumFrames(for: segment, minimumFrames: minFrames)
        let startFrame = min(range.startFrame, max(0, endFrame - effectiveMinFrames))
        ranges[segment.id] = SubtitleBoundaryFrameRange(
            startFrame: startFrame,
            endFrame: endFrame,
            allowsZeroDuration: segment.isGap
        )
        pushLeft(
            ranges: &ranges,
            rows: rows,
            from: index - 1,
            boundaryFrame: startFrame,
            minimumFrames: minFrames
        )
    }

    static func pushLeft(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int
    ) {
        guard index >= 0 else { return }
        let minFrames = max(1, minimumFrames)
        var boundary = max(0, boundaryFrame)
        var rowIndex = index
        while rowIndex >= 0 {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex -= 1
                continue
            }
            guard range.endFrame > boundary else { break }
            let endFrame = boundary
            let effectiveMinFrames = effectivePushMinimumFrames(for: segment, minimumFrames: minFrames)
            let startFrame = min(range.startFrame, max(0, endFrame - effectiveMinFrames))
            ranges[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: startFrame,
                endFrame: endFrame,
                allowsZeroDuration: segment.isGap
            )
            boundary = startFrame
            rowIndex -= 1
        }
    }

    static func setStartAndPushRight(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        index: Int,
        startFrame: Int,
        minimumFrames: Int
    ) {
        guard rows.indices.contains(index) else { return }
        let segment = rows[index]
        guard let range = ranges[segment.id] else { return }
        let minFrames = max(1, minimumFrames)
        let effectiveMinFrames = effectivePushMinimumFrames(for: segment, minimumFrames: minFrames)
        let endFrame = max(range.endFrame, startFrame + effectiveMinFrames)
        ranges[segment.id] = SubtitleBoundaryFrameRange(
            startFrame: startFrame,
            endFrame: endFrame,
            allowsZeroDuration: segment.isGap
        )
        pushRight(
            ranges: &ranges,
            rows: rows,
            from: index + 1,
            boundaryFrame: endFrame,
            minimumFrames: minFrames
        )
    }

    static func pushRight(
        ranges: inout [UUID: SubtitleBoundaryFrameRange],
        rows: [SubtitleSegment],
        from index: Int,
        boundaryFrame: Int,
        minimumFrames: Int
    ) {
        guard index < rows.count else { return }
        let minFrames = max(1, minimumFrames)
        var boundary = max(0, boundaryFrame)
        var rowIndex = index
        while rowIndex < rows.count {
            let segment = rows[rowIndex]
            guard let range = ranges[segment.id] else {
                rowIndex += 1
                continue
            }
            guard range.startFrame < boundary else { break }
            let startFrame = boundary
            let effectiveMinFrames = effectivePushMinimumFrames(for: segment, minimumFrames: minFrames)
            let endFrame = max(range.endFrame, startFrame + effectiveMinFrames)
            ranges[segment.id] = SubtitleBoundaryFrameRange(
                startFrame: startFrame,
                endFrame: endFrame,
                allowsZeroDuration: segment.isGap
            )
            boundary = endFrame
            rowIndex += 1
        }
    }

    static func isBoundaryAttached(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        toleranceFrames: Int = 1
    ) -> Bool {
        if rows[index].isGap {
            return false
        }
        switch edge {
        case .start:
            guard index > 0,
                  !rows[index - 1].isGap,
                  let previousRange = ranges[rows[index - 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(previousRange.endFrame - currentRange.startFrame) <= toleranceFrames
        case .end:
            guard index + 1 < rows.count,
                  !rows[index + 1].isGap,
                  let nextRange = ranges[rows[index + 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(nextRange.startFrame - currentRange.endFrame) <= toleranceFrames
        }
    }

    static func isBoundaryAttachedToGap(
        rows: [SubtitleSegment],
        ranges: [UUID: SubtitleBoundaryFrameRange],
        index: Int,
        edge: SubtitleBoundaryEdge,
        toleranceFrames: Int = 1
    ) -> Bool {
        guard !rows[index].isGap else { return false }
        switch edge {
        case .start:
            guard index > 0,
                  rows[index - 1].isGap,
                  let previousRange = ranges[rows[index - 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(
                previousRange.endFrame - currentRange.startFrame
            ) <= toleranceFrames
        case .end:
            guard index + 1 < rows.count,
                  rows[index + 1].isGap,
                  let nextRange = ranges[rows[index + 1].id],
                  let currentRange = ranges[rows[index].id] else {
                return false
            }
            return abs(
                nextRange.startFrame - currentRange.endFrame
            ) <= toleranceFrames
        }
    }
}
