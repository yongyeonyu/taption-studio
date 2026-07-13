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
    let cutAlignedGapCount: Int
    let vadAlignedGapCount: Int
    let midpointAlignedGapCount: Int

    var didChange: Bool {
        changedEdgeCount > 0
    }

    static func unchanged(_ subtitles: [SubtitleSegment]) -> SubtitleCutGapAlignmentResult {
        SubtitleCutGapAlignmentResult(
            subtitles: subtitles,
            changedEdgeCount: 0,
            nearbyCutSnappedEdgeCount: 0,
            closedGapCount: 0,
            cutAlignedGapCount: 0,
            vadAlignedGapCount: 0,
            midpointAlignedGapCount: 0
        )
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
    static let maximumShortGapSeconds: TimeInterval = 3.0

    static func align(
        _ subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        exactCutFrames: Set<Int>,
        speechRanges: [WaveformSpeechRange],
        nearbyCutSnapThresholdFrames: Int,
        alignsNearbyCutEdges: Bool = true
    ) -> SubtitleCutGapAlignmentResult {
        guard !subtitles.isEmpty else { return .unchanged(subtitles) }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let realOffsets = subtitles.indices
            .filter { !subtitles[$0].isGap }
            .sorted { lhs, rhs in
                let left = subtitles[lhs]
                let right = subtitles[rhs]
                if left.start != right.start { return left.start < right.start }
                if left.end != right.end { return left.end < right.end }
                if left.index != right.index { return left.index < right.index }
                return left.id.uuidString < right.id.uuidString
            }
        guard !realOffsets.isEmpty else { return .unchanged(subtitles) }

        var rangesByOffset: [Int: ClosedRange<Int>] = [:]
        rangesByOffset.reserveCapacity(realOffsets.count)
        for offset in realOffsets {
            rangesByOffset[offset] = FrameClockSync.segmentFrameRange(
                for: subtitles[offset],
                fps: normalizedFPS
            )
        }
        let originalRangesByOffset = rangesByOffset
        let inferredTotalFrames = rangesByOffset.values.map(\.upperBound).max() ?? 0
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

        if alignsNearbyCutEdges, !sortedCuts.isEmpty {
            let threshold = max(0, nearbyCutSnapThresholdFrames)
            for position in realOffsets.indices {
                let offset = realOffsets[position]
                guard var range = rangesByOffset[offset] else { continue }
                let previousEnd = position > realOffsets.startIndex
                    ? rangesByOffset[realOffsets[position - 1]]?.upperBound ?? 0
                    : 0
                let nextStart = position + 1 < realOffsets.endIndex
                    ? rangesByOffset[realOffsets[position + 1]]?.lowerBound ?? resolvedTotalFrames
                    : resolvedTotalFrames

                if !cuts.contains(range.lowerBound),
                   let snappedStart = nearestFrame(
                    to: range.lowerBound,
                    in: sortedCuts,
                    maximumDistance: threshold,
                    lowerBound: previousEnd,
                    upperBound: range.upperBound - minimumDurationFrames
                   ),
                   snappedStart != range.lowerBound {
                    range = snappedStart...range.upperBound
                    nearbyCutSnappedEdgeCount += 1
                }

                if !cuts.contains(range.upperBound),
                   let snappedEnd = nearestFrame(
                    to: range.upperBound,
                    in: sortedCuts,
                    maximumDistance: threshold,
                    lowerBound: range.lowerBound + minimumDurationFrames,
                    upperBound: nextStart
                   ),
                   snappedEnd != range.upperBound {
                    range = range.lowerBound...snappedEnd
                    nearbyCutSnappedEdgeCount += 1
                }
                rangesByOffset[offset] = range
            }
        }

        let maximumShortGapFrames = max(
            1,
            FrameClockSync.frame(
                for: maximumShortGapSeconds,
                fps: normalizedFPS,
                mode: .ceil
            )
        )
        var closedGapCount = 0
        var cutAlignedGapCount = 0
        var vadAlignedGapCount = 0
        var midpointAlignedGapCount = 0

        guard realOffsets.count > 1 else {
            return makeResult(
                subtitles: subtitles,
                fps: normalizedFPS,
                originalRangesByOffset: originalRangesByOffset,
                finalRangesByOffset: rangesByOffset,
                nearbyCutSnappedEdgeCount: nearbyCutSnappedEdgeCount,
                closedGapCount: 0,
                cutAlignedGapCount: 0,
                vadAlignedGapCount: 0,
                midpointAlignedGapCount: 0
            )
        }

        for position in 0..<(realOffsets.count - 1) {
            let leftOffset = realOffsets[position]
            let rightOffset = realOffsets[position + 1]
            guard let leftRange = rangesByOffset[leftOffset],
                  let rightRange = rangesByOffset[rightOffset] else {
                continue
            }
            let gapFrames = rightRange.lowerBound - leftRange.upperBound
            guard gapFrames > 0, gapFrames <= maximumShortGapFrames else { continue }

            let midpoint = leftRange.upperBound + (gapFrames / 2)
            let leftIsExact = cuts.contains(leftRange.upperBound)
            let rightIsExact = cuts.contains(rightRange.lowerBound)
            let target: (frame: Int, kind: SubtitleGapAlignmentTargetKind)?

            if leftIsExact, rightIsExact, leftRange.upperBound != rightRange.lowerBound {
                // Both edges are authoritative but disagree. Never move either.
                target = nil
            } else if leftIsExact {
                target = (leftRange.upperBound, .cutExact)
            } else if rightIsExact {
                target = (rightRange.lowerBound, .cutExact)
            } else if let cut = nearestFrameInside(
                midpoint: midpoint,
                frames: sortedCuts,
                lowerBound: leftRange.upperBound,
                upperBound: rightRange.lowerBound
            ) {
                target = (cut, .cutExact)
            } else if let vad = nearestFrameInside(
                midpoint: midpoint,
                frames: vadFrames,
                lowerBound: leftRange.upperBound,
                upperBound: rightRange.lowerBound
            ) {
                target = (vad, .vad)
            } else {
                target = (midpoint, .midpoint)
            }

            guard let target,
                  target.frame >= leftRange.lowerBound + minimumDurationFrames,
                  target.frame <= rightRange.upperBound - minimumDurationFrames else {
                continue
            }
            rangesByOffset[leftOffset] = leftRange.lowerBound...target.frame
            rangesByOffset[rightOffset] = target.frame...rightRange.upperBound
            closedGapCount += 1
            switch target.kind {
            case .cutExact:
                cutAlignedGapCount += 1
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
            cutAlignedGapCount: cutAlignedGapCount,
            vadAlignedGapCount: vadAlignedGapCount,
            midpointAlignedGapCount: midpointAlignedGapCount
        )
    }

    private static func nearestFrame(
        to requested: Int,
        in frames: [Int],
        maximumDistance: Int,
        lowerBound: Int,
        upperBound: Int
    ) -> Int? {
        guard lowerBound <= upperBound else { return nil }
        return frames
            .lazy
            .filter { $0 >= lowerBound && $0 <= upperBound }
            .map { frame in (frame: frame, distance: abs(frame - requested)) }
            .filter { $0.distance <= maximumDistance }
            .min { lhs, rhs in
                if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
                return lhs.frame < rhs.frame
            }?
            .frame
    }

    private static func nearestFrameInside(
        midpoint: Int,
        frames: [Int],
        lowerBound: Int,
        upperBound: Int
    ) -> Int? {
        frames
            .lazy
            .filter { $0 >= lowerBound && $0 <= upperBound }
            .map { frame in (frame: frame, distance: abs(frame - midpoint)) }
            .min { lhs, rhs in
                if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
                return lhs.frame < rhs.frame
            }?
            .frame
    }

    private static func makeResult(
        subtitles: [SubtitleSegment],
        fps: Double,
        originalRangesByOffset: [Int: ClosedRange<Int>],
        finalRangesByOffset: [Int: ClosedRange<Int>],
        nearbyCutSnappedEdgeCount: Int,
        closedGapCount: Int,
        cutAlignedGapCount: Int,
        vadAlignedGapCount: Int,
        midpointAlignedGapCount: Int
    ) -> SubtitleCutGapAlignmentResult {
        var updated = subtitles
        var changedEdgeCount = 0
        for (offset, finalRange) in finalRangesByOffset {
            guard let originalRange = originalRangesByOffset[offset] else { continue }
            if originalRange.lowerBound != finalRange.lowerBound { changedEdgeCount += 1 }
            if originalRange.upperBound != finalRange.upperBound { changedEdgeCount += 1 }
            guard originalRange != finalRange else { continue }
            updated[offset] = subtitles[offset].updatingTiming(
                start: FrameClockSync.time(for: finalRange.lowerBound, fps: fps),
                end: FrameClockSync.time(for: finalRange.upperBound, fps: fps)
            )
        }
        return SubtitleCutGapAlignmentResult(
            subtitles: updated,
            changedEdgeCount: changedEdgeCount,
            nearbyCutSnappedEdgeCount: nearbyCutSnappedEdgeCount,
            closedGapCount: closedGapCount,
            cutAlignedGapCount: cutAlignedGapCount,
            vadAlignedGapCount: vadAlignedGapCount,
            midpointAlignedGapCount: midpointAlignedGapCount
        )
    }
}
