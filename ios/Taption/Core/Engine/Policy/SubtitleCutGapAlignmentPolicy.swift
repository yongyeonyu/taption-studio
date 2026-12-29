import Foundation

enum SubtitleGapAlignmentTargetKind: String, Equatable, Sendable {
    case cutExact = "cut_exact"
    case vad
    case midpoint
}

struct SubtitleCutGapAlignmentResult: Equatable, Sendable {
    let subtitles: [SubtitleSegment]
    let changedEdgeCount: Int
    let nearbyCutSnappedEdgeCount: Int
    let closedGapCount: Int
    let repairedOverlapCount: Int
    let reconciledSilenceCount: Int
    let cutAlignedGapCount: Int
    let vadAlignedGapCount: Int
    let midpointAlignedGapCount: Int

    var didChange: Bool {
        changedEdgeCount > 0 || reconciledSilenceCount > 0
    }

    static func unchanged(_ subtitles: [SubtitleSegment]) -> SubtitleCutGapAlignmentResult {
        SubtitleCutGapAlignmentResult(
            subtitles: subtitles,
            changedEdgeCount: 0,
            nearbyCutSnappedEdgeCount: 0,
            closedGapCount: 0,
            repairedOverlapCount: 0,
            reconciledSilenceCount: 0,
            cutAlignedGapCount: 0,
            vadAlignedGapCount: 0,
            midpointAlignedGapCount: 0
        )
    }
}

/// Returns the first matching index, or endIndex. The predicate must be
/// false then true across the sorted frame or disjoint speech intervals.
nonisolated enum SubtitleTimingSearch {
    static func partition<Element>(in sorted: [Element], where matches: (Element) -> Bool) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = low + (high - low) / 2
            if matches(sorted[middle]) {
                high = middle
            } else {
                low = middle + 1
            }
        }
        return low
    }
}

/// Frame-quantized timing policy shared by external subtitle import, the
/// explicit Auto Caption timing command and progressive Clip Analysis.
///
/// Priority for a short imported silence is exact cut, VAD edge, then the
/// 50:50 midpoint. Exact-cut-aligned edges are immutable: when both sides of a
/// gap are already attached to different exact cuts the policy leaves the gap
/// untouched rather than moving either authoritative edge.
enum SubtitleCutGapAlignmentPolicy {
    nonisolated static let maximumShortGapSeconds: TimeInterval = 3.0

    private enum NearbyCutEdge: Int, Hashable {
        case start
        case end
    }

    private struct NearbyCutEdgeKey: Hashable {
        let offset: Int
        let edge: NearbyCutEdge
    }

    private struct NearbyCutCandidate {
        let cutFrame: Int
        let offset: Int
        let position: Int
        let edge: NearbyCutEdge
        let edgeFrame: Int

        var distance: Int {
            abs(edgeFrame - cutFrame)
        }

        var movesLeft: Bool {
            edgeFrame > cutFrame
        }
    }

    static func align(
        _ subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        exactCutFrames: Set<Int>,
        speechRanges: [WaveformSpeechRange],
        nearbyCutSnapThresholdFrames: Int,
        alignsNearbyCutEdges: Bool = true,
        alignsNonCutGaps: Bool = true,
        protectedSegmentIDs: Set<UUID> = []
    ) -> SubtitleCutGapAlignmentResult {
        guard !subtitles.isEmpty else { return .unchanged(subtitles) }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let realOffsets = subtitles.indices
            .filter { !subtitles[$0].isGap || protectedSegmentIDs.contains(subtitles[$0].id) }
            .sorted { lhs, rhs in
                let left = subtitles[lhs]
                let right = subtitles[rhs]
                if left.start != right.start { return left.start < right.start }
                if left.end != right.end { return left.end < right.end }
                if left.index != right.index { return left.index < right.index }
                return left.id.uuidString < right.id.uuidString
            }
        guard !realOffsets.isEmpty else { return .unchanged(subtitles) }

        let rate = FrameTimeQuantizer.rate(for: normalizedFPS)
        var inferredTotalFrames = 0
        var rangesByOffset: [Int: ClosedRange<Int>] = [:]
        rangesByOffset.reserveCapacity(realOffsets.count)
        for offset in realOffsets {
            let range = FrameClockSync.segmentFrameRange(for: subtitles[offset], rate: rate)
            rangesByOffset[offset] = range
            inferredTotalFrames = max(inferredTotalFrames, range.upperBound)
        }
        let originalRangesByOffset = rangesByOffset
        let resolvedTotalFrames = max(0, max(totalFrames, inferredTotalFrames))
        let cuts = Set(exactCutFrames.filter { $0 >= 0 && $0 <= resolvedTotalFrames })
        let sortedCuts = cuts.sorted()
        let vadFrames = Array(
            Set(
                speechRanges.flatMap { range in
                    [
                        FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest),
                        FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest)
                    ]
                }
                .filter { $0 >= 0 && $0 <= resolvedTotalFrames }
            )
        ).sorted()
        let minimumDurationFrames = max(
            1,
            FrameClockSync.frame(for: 0.1, fps: normalizedFPS, mode: .ceil)
        )
        var nearbyCutSnappedEdgeCount = 0
        var closedGapCount = 0
        var cutAlignedGapCount = 0
        let cutSnapLimit = max(1, FrameClockSync.frame(
            for: 3.0, fps: normalizedFPS, mode: .floor
        ))

        // A cut owns a shared seam, not just the nearer of its two captions.
        // Resolve both sides before the single-edge magnet can claim the cut.
        // Different existing exact anchors remain authoritative.
        func closeCutSeams() {
            guard !sortedCuts.isEmpty else { return }
            for position in realOffsets.indices.dropLast() {
                let leftOffset = realOffsets[position]
                let rightOffset = realOffsets[position + 1]
                guard !protectedSegmentIDs.contains(subtitles[leftOffset].id),
                      !protectedSegmentIDs.contains(subtitles[rightOffset].id) else { continue }
                guard let left = rangesByOffset[leftOffset],
                      let right = rangesByOffset[rightOffset],
                      right.lowerBound > left.upperBound else { continue }
                let leftExact = cuts.contains(left.upperBound)
                let rightExact = cuts.contains(right.lowerBound)
                guard !(leftExact && rightExact) else { continue }
                let lower = max(left.upperBound, right.lowerBound - cutSnapLimit)
                let upper = min(right.lowerBound, left.upperBound + cutSnapLimit)
                guard lower <= upper,
                      let cut = nearestFrameInside(
                        midpoint: left.upperBound + (right.lowerBound - left.upperBound) / 2,
                        frames: sortedCuts,
                        lowerBound: lower,
                        upperBound: upper
                      ),
                      !leftExact || cut == left.upperBound,
                      !rightExact || cut == right.lowerBound else { continue }
                rangesByOffset[leftOffset] = left.lowerBound...cut
                rangesByOffset[rightOffset] = cut...right.upperBound
                closedGapCount += 1
                cutAlignedGapCount += 1
            }
        }
        closeCutSeams()

        if alignsNearbyCutEdges, !sortedCuts.isEmpty {
            let threshold = min(cutSnapLimit, max(0, nearbyCutSnapThresholdFrames))
            var candidates: [NearbyCutCandidate] = []
            candidates.reserveCapacity(realOffsets.count * 2)
            var claimedCuts: Set<Int> = []
            func collect(_ frame: Int, edge: NearbyCutEdge, offset: Int, position: Int) {
                if cuts.contains(frame) {
                    claimedCuts.insert(frame)
                    return
                }
                let first = SubtitleTimingSearch.partition(in: sortedCuts) { $0 >= frame - threshold }
                for cutFrame in sortedCuts[first...] {
                    if cutFrame - frame > threshold { break }
                    candidates.append(NearbyCutCandidate(
                        cutFrame: cutFrame, offset: offset, position: position,
                        edge: edge, edgeFrame: frame
                    ))
                }
            }
            for (position, offset) in realOffsets.enumerated() {
                guard !protectedSegmentIDs.contains(subtitles[offset].id),
                      let range = rangesByOffset[offset] else { continue }
                collect(range.lowerBound, edge: .start, offset: offset, position: position)
                collect(range.upperBound, edge: .end, offset: offset, position: position)
            }
            candidates.sort { lhs, rhs in
                if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
                // Owner rule: when both sides are equally close, pull the
                // following/right edge leftward to the cut.
                if lhs.movesLeft != rhs.movesLeft { return lhs.movesLeft }
                if lhs.edge != rhs.edge { return lhs.edge == .start }
                if lhs.cutFrame != rhs.cutFrame { return lhs.cutFrame < rhs.cutFrame }
                return lhs.position < rhs.position
            }

            var claimedEdges: Set<NearbyCutEdgeKey> = []

            for candidate in candidates {
                let edgeKey = NearbyCutEdgeKey(offset: candidate.offset, edge: candidate.edge)
                guard !claimedCuts.contains(candidate.cutFrame),
                      !claimedEdges.contains(edgeKey),
                      var range = rangesByOffset[candidate.offset] else {
                    continue
                }
                let previousEnd = candidate.position > realOffsets.startIndex
                    ? rangesByOffset[realOffsets[candidate.position - 1]]?.upperBound ?? 0
                    : 0
                let nextStart = candidate.position + 1 < realOffsets.endIndex
                    ? rangesByOffset[realOffsets[candidate.position + 1]]?.lowerBound
                        ?? resolvedTotalFrames
                    : resolvedTotalFrames

                switch candidate.edge {
                case .start:
                    guard candidate.cutFrame >= previousEnd,
                          candidate.cutFrame <= range.upperBound - minimumDurationFrames else {
                        continue
                    }
                    range = candidate.cutFrame...range.upperBound
                case .end:
                    guard candidate.cutFrame >= range.lowerBound + minimumDurationFrames,
                          candidate.cutFrame <= nextStart else {
                        continue
                    }
                    range = range.lowerBound...candidate.cutFrame
                }
                rangesByOffset[candidate.offset] = range
                claimedCuts.insert(candidate.cutFrame)
                claimedEdges.insert(edgeKey)
                nearbyCutSnappedEdgeCount += 1
            }
        }

        // A single-edge snap can expose a short residual silence beside its
        // newly exact edge. Close it in this pass, not on a second invocation.
        closeCutSeams()

        let maximumShortGapFrames = max(
            1,
            FrameClockSync.frame(
                for: maximumShortGapSeconds,
                fps: normalizedFPS,
                mode: .ceil
            )
        )
        var vadAlignedGapCount = 0
        var midpointAlignedGapCount = 0
        var repairedOverlapCount = 0

        guard realOffsets.count > 1 else {
            return makeResult(
                subtitles: subtitles,
                fps: normalizedFPS,
                originalRangesByOffset: originalRangesByOffset,
                finalRangesByOffset: rangesByOffset,
                nearbyCutSnappedEdgeCount: nearbyCutSnappedEdgeCount,
                closedGapCount: 0,
                repairedOverlapCount: 0,
                cutAlignedGapCount: 0,
                vadAlignedGapCount: 0,
                midpointAlignedGapCount: 0,
                protectedSegmentIDs: protectedSegmentIDs
            )
        }

        for position in 0..<(realOffsets.count - 1) {
            guard alignsNonCutGaps else { continue }
            let leftOffset = realOffsets[position]
            let rightOffset = realOffsets[position + 1]
            guard !protectedSegmentIDs.contains(subtitles[leftOffset].id),
                  !protectedSegmentIDs.contains(subtitles[rightOffset].id) else { continue }
            guard let leftRange = rangesByOffset[leftOffset],
                  let rightRange = rangesByOffset[rightOffset] else {
                continue
            }
            let gapFrames = rightRange.lowerBound - leftRange.upperBound
            if gapFrames < 0 {
                let preferredLowerBound = max(
                    leftRange.lowerBound + minimumDurationFrames,
                    rightRange.lowerBound
                )
                let preferredUpperBound = min(
                    leftRange.upperBound,
                    rightRange.upperBound - minimumDurationFrames
                )
                let fallbackLowerBound = max(leftRange.lowerBound + 1, rightRange.lowerBound)
                let fallbackUpperBound = min(leftRange.upperBound, rightRange.upperBound - 1)
                let targetBounds: ClosedRange<Int>?
                if preferredLowerBound <= preferredUpperBound {
                    targetBounds = preferredLowerBound...preferredUpperBound
                } else if fallbackLowerBound <= fallbackUpperBound {
                    // Corrupt external rows can be shorter than the normal
                    // 0.1-second editing minimum. Preserve both rows at one
                    // frame rather than leaving an overlap unresolved.
                    targetBounds = fallbackLowerBound...fallbackUpperBound
                } else {
                    targetBounds = nil
                }

                guard let targetBounds else { continue }
                let overlapMidpoint = rightRange.lowerBound
                    + ((leftRange.upperBound - rightRange.lowerBound) / 2)
                let targetFrame = nearestFrameInside(
                    midpoint: overlapMidpoint,
                    frames: sortedCuts,
                    lowerBound: targetBounds.lowerBound,
                    upperBound: targetBounds.upperBound
                ) ?? nearestFrameInside(
                    midpoint: overlapMidpoint,
                    frames: vadFrames,
                    lowerBound: targetBounds.lowerBound,
                    upperBound: targetBounds.upperBound
                ) ?? min(max(overlapMidpoint, targetBounds.lowerBound), targetBounds.upperBound)

                rangesByOffset[leftOffset] = leftRange.lowerBound...targetFrame
                rangesByOffset[rightOffset] = targetFrame...rightRange.upperBound
                repairedOverlapCount += 1
                continue
            }

            guard gapFrames > 0, gapFrames <= maximumShortGapFrames else { continue }

            let midpoint = leftRange.upperBound + (gapFrames / 2)
            let leftIsExact = cuts.contains(leftRange.upperBound)
            let rightIsExact = cuts.contains(rightRange.lowerBound)
            if leftIsExact || rightIsExact {
                // This cut already owns its closest subtitle edge. Do not pull
                // the farther edge across the remaining silence.
                continue
            }

            if let cut = nearestFrameInside(
                midpoint: midpoint,
                frames: sortedCuts,
                lowerBound: leftRange.upperBound,
                upperBound: rightRange.lowerBound
            ) {
                let leftDistance = cut - leftRange.upperBound
                let rightDistance = rightRange.lowerBound - cut
                if rightDistance <= leftDistance {
                    rangesByOffset[rightOffset] = cut...rightRange.upperBound
                } else {
                    rangesByOffset[leftOffset] = leftRange.lowerBound...cut
                }
                cutAlignedGapCount += 1
                continue
            }

            let target: (frame: Int, kind: SubtitleGapAlignmentTargetKind)
            if let vad = nearestFrameInside(
                midpoint: midpoint,
                frames: vadFrames,
                lowerBound: leftRange.upperBound,
                upperBound: rightRange.lowerBound
            ) {
                target = (vad, .vad)
            } else {
                target = (midpoint, .midpoint)
            }

            guard target.frame >= leftRange.lowerBound + minimumDurationFrames,
                  target.frame <= rightRange.upperBound - minimumDurationFrames else {
                continue
            }
            rangesByOffset[leftOffset] = leftRange.lowerBound...target.frame
            rangesByOffset[rightOffset] = target.frame...rightRange.upperBound
            closedGapCount += 1
            switch target.kind {
            case .cutExact:
                break
            case .vad:
                vadAlignedGapCount += 1
            case .midpoint:
                midpointAlignedGapCount += 1
            }
        }

        return makeResult(
            subtitles: subtitles,
            fps: normalizedFPS,
            originalRangesByOffset: originalRangesByOffset,
            finalRangesByOffset: rangesByOffset,
            nearbyCutSnappedEdgeCount: nearbyCutSnappedEdgeCount,
            closedGapCount: closedGapCount,
            repairedOverlapCount: repairedOverlapCount,
            cutAlignedGapCount: cutAlignedGapCount,
            vadAlignedGapCount: vadAlignedGapCount,
            midpointAlignedGapCount: midpointAlignedGapCount,
            protectedSegmentIDs: protectedSegmentIDs
        )
    }

    private static func nearestFrameInside(
        midpoint: Int,
        frames: [Int],
        lowerBound: Int,
        upperBound: Int
    ) -> Int? {
        guard !frames.isEmpty, lowerBound <= upperBound else { return nil }
        // The midpoint can lie outside the legal repair range. Search at
        // the clamped point, preserving the earlier frame on equal distance.
        let target = min(upperBound, max(lowerBound, midpoint))
        let right = SubtitleTimingSearch.partition(in: frames) { $0 >= target }
        let leftFrame = right > 0 && frames[right - 1] >= lowerBound ? frames[right - 1] : nil
        guard right < frames.count, frames[right] <= upperBound else { return leftFrame }
        if let leftFrame, target - leftFrame <= frames[right] - target { return leftFrame }
        return frames[right]
    }

    private static func makeResult(
        subtitles: [SubtitleSegment],
        fps: Double,
        originalRangesByOffset: [Int: ClosedRange<Int>],
        finalRangesByOffset: [Int: ClosedRange<Int>],
        nearbyCutSnappedEdgeCount: Int,
        closedGapCount: Int,
        repairedOverlapCount: Int,
        cutAlignedGapCount: Int,
        vadAlignedGapCount: Int,
        midpointAlignedGapCount: Int,
        protectedSegmentIDs: Set<UUID>
    ) -> SubtitleCutGapAlignmentResult {
        var updated = subtitles
        var changedEdgeCount = 0
        for (offset, finalRange) in finalRangesByOffset {
            guard let originalRange = originalRangesByOffset[offset] else { continue }
            if originalRange.lowerBound != finalRange.lowerBound { changedEdgeCount += 1 }
            if originalRange.upperBound != finalRange.upperBound { changedEdgeCount += 1 }
            guard originalRange != finalRange else { continue }
            updated[offset] = subtitles[offset].updatingTiming(
                startFrame: finalRange.lowerBound,
                endFrame: finalRange.upperBound,
                fps: fps
            )
        }
        let silenceReconciliation = reconcileSilenceRows(
            in: updated,
            fps: fps,
            protectedSegmentIDs: protectedSegmentIDs
        )
        return SubtitleCutGapAlignmentResult(
            subtitles: silenceReconciliation.subtitles,
            changedEdgeCount: changedEdgeCount,
            nearbyCutSnappedEdgeCount: nearbyCutSnappedEdgeCount,
            closedGapCount: closedGapCount,
            repairedOverlapCount: repairedOverlapCount,
            reconciledSilenceCount: silenceReconciliation.changedCount,
            cutAlignedGapCount: cutAlignedGapCount,
            vadAlignedGapCount: vadAlignedGapCount,
            midpointAlignedGapCount: midpointAlignedGapCount
        )
    }

    /// Progressive Auto Caption keeps explicit silence placeholder rows in the
    /// source document. Retiming a real caption must therefore reconcile those
    /// rows in the same transaction; otherwise a stale placeholder can extend
    /// across the caption's new cut-aligned edge.
    private static func reconcileSilenceRows(
        in subtitles: [SubtitleSegment],
        fps: Double,
        protectedSegmentIDs: Set<UUID>
    ) -> (subtitles: [SubtitleSegment], changedCount: Int) {
        guard subtitles.contains(where: \.isGap) else { return (subtitles, 0) }
        let rate = FrameTimeQuantizer.rate(for: fps)
        let realRanges = subtitles.lazy
            .filter { !$0.isGap }
            .map { FrameClockSync.segmentFrameRange(for: $0, rate: rate) }
            .sorted {
                if $0.lowerBound != $1.lowerBound {
                    return $0.lowerBound < $1.lowerBound
                }
                return $0.upperBound < $1.upperBound
            }
        guard !realRanges.isEmpty else {
            return (subtitles, 0)
        }

        var firstReal = 0
        var activeGaps: [ClosedRange<Int>] = []
        var replacementsByID: [UUID: SubtitleSegment] = [:]
        var removedGapIDs: Set<UUID> = []
        var changedCount = 0

        let orderedGaps = subtitles
            .filter(\.isGap)
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                if $0.end != $1.end { return $0.end < $1.end }
                return $0.id.uuidString < $1.id.uuidString
            }

        for gap in orderedGaps {
            let originalRange = FrameClockSync.segmentFrameRange(for: gap, rate: rate)
            // Gaps arrive in start order. Expired spans cannot subtract from
            // this gap or any later one. Keep displaced fragments that start
            // in the future, including those from nested/protected gaps.
            activeGaps.removeAll { $0.upperBound <= originalRange.lowerBound }
            if protectedSegmentIDs.contains(gap.id) {
                activeGaps.append(originalRange)
                continue
            }
            while firstReal < realRanges.count,
                  realRanges[firstReal].upperBound <= originalRange.lowerBound {
                firstReal += 1
            }
            var freeRanges = [originalRange]
            for occupied in realRanges[firstReal...] {
                if occupied.lowerBound >= originalRange.upperBound || freeRanges.isEmpty { break }
                freeRanges = freeRanges.flatMap { subtract(occupied, from: $0) }
            }
            for occupied in activeGaps {
                if freeRanges.isEmpty { break }
                freeRanges = freeRanges.flatMap { subtract(occupied, from: $0) }
            }

            guard let retainedRange = freeRanges.max(by: { lhs, rhs in
                let leftCount = lhs.upperBound - lhs.lowerBound
                let rightCount = rhs.upperBound - rhs.lowerBound
                if leftCount != rightCount { return leftCount < rightCount }
                return lhs.lowerBound > rhs.lowerBound
            }) else {
                removedGapIDs.insert(gap.id)
                changedCount += 1
                continue
            }

            activeGaps.append(retainedRange)
            guard retainedRange != originalRange else { continue }

            replacementsByID[gap.id] = gap.updatingTiming(
                startFrame: retainedRange.lowerBound,
                endFrame: retainedRange.upperBound,
                fps: fps
            )
            changedCount += 1
        }

        guard changedCount > 0 else { return (subtitles, 0) }
        let reconciled = subtitles.compactMap { segment -> SubtitleSegment? in
            if removedGapIDs.contains(segment.id) { return nil }
            return replacementsByID[segment.id] ?? segment
        }
        return (reconciled, changedCount)
    }

    private static func subtract(
        _ occupied: ClosedRange<Int>,
        from source: ClosedRange<Int>
    ) -> [ClosedRange<Int>] {
        guard occupied.lowerBound < source.upperBound,
              occupied.upperBound > source.lowerBound else {
            return [source]
        }

        var remaining: [ClosedRange<Int>] = []
        if occupied.lowerBound > source.lowerBound {
            remaining.append(source.lowerBound...min(occupied.lowerBound, source.upperBound))
        }
        if occupied.upperBound < source.upperBound {
            remaining.append(max(occupied.upperBound, source.lowerBound)...source.upperBound)
        }
        return remaining.filter { $0.upperBound > $0.lowerBound }
    }
}
