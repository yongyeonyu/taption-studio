/// Minimal raw-frame candidate contract for the package-owned snap kernel.
/// App models flatten subtitle, VAD, cut and project data into this shape at
/// the boundary; the package never imports those models.
public protocol SubtitleSnapFrameCandidateProtocol: Sendable {
    var frame: Int { get }
    var kind: String { get }
}

/// Canonical package DTO for clients without an app-specific candidate type.
@frozen
public struct SubtitleSnapFrameCandidate:
    Equatable,
    Sendable,
    SubtitleSnapFrameCandidateProtocol
{
    public let frame: Int
    public let kind: String

    public init(frame: Int, kind: String) {
        self.frame = frame
        self.kind = kind
    }
}

/// Raw result identifies the selected element by its offset in the caller's
/// candidate array. This preserves app-only metadata without copying the full
/// candidate set on every drag sample.
@frozen
public struct SubtitleSnapFrameResult: Equatable, Sendable {
    public let requestedFrame: Int
    public let snappedFrame: Int
    public let candidateOffset: Int?

    public init(
        requestedFrame: Int,
        snappedFrame: Int,
        candidateOffset: Int?
    ) {
        self.requestedFrame = requestedFrame
        self.snappedFrame = snappedFrame
        self.candidateOffset = candidateOffset
    }

    public var didSnap: Bool { candidateOffset != nil }
}

/// Deterministic raw-frame magnetic snap calculation.
public enum SubtitleFrameSnapping {
    public static func resolve<C: SubtitleSnapFrameCandidateProtocol>(
        requestedFrame: Int,
        candidates: [C],
        minimumFrame: Int,
        maximumFrame: Int,
        thresholdFrames: Int,
        excludedOriginalFrames: Set<Int> = [],
        enableSnapping: Bool = true,
        candidatesAreSorted: Bool = false
    ) -> SubtitleSnapFrameResult {
        let lower = min(minimumFrame, maximumFrame)
        let upper = max(minimumFrame, maximumFrame)
        let requested = max(lower, min(upper, requestedFrame))
        guard enableSnapping, thresholdFrames > 0, !candidates.isEmpty else {
            return SubtitleSnapFrameResult(
                requestedFrame: requested,
                snappedFrame: requested,
                candidateOffset: nil
            )
        }

        let order = candidatesAreSorted ? nil : sortedOffsetsIfNeeded(candidates)
        let candidateCount = order?.count ?? candidates.count
        let startIndex = firstCandidateIndex(
            candidateCount: candidateCount,
            atOrAfter: requested,
            frameAt: { position in
                candidates[order?[position] ?? position].frame
            }
        )

        var bestOffset: Int?
        var bestDistance = UInt.max
        var bestPriority = Int.min
        let threshold = UInt(thresholdFrames)

        func consider(position: Int, distance: UInt) {
            let offset = order?[position] ?? position
            let candidate = candidates[offset]
            let kind = candidate.kind
            let maximumDistance = UInt(kind == "vad"
                ? max(4, thresholdFrames / 2)
                : thresholdFrames)
            guard distance <= maximumDistance,
                  candidate.frame >= lower,
                  candidate.frame <= upper,
                  !excludedOriginalFrames.contains(candidate.frame) else {
                return
            }
            let priority = candidatePriority(kind)
            if distance < bestDistance
                || (distance == bestDistance && priority > bestPriority) {
                bestOffset = offset
                bestDistance = distance
                bestPriority = priority
            }
        }

        // Each side is in nondecreasing distance order. Only equal-distance
        // candidates can still win on priority after a match.
        var left = startIndex - 1
        while left >= 0 {
            let offset = order?[left] ?? left
            let distance = frameDistance(requested, candidates[offset].frame)
            if distance > threshold || distance > bestDistance { break }
            consider(position: left, distance: distance)
            left -= 1
        }

        var right = startIndex
        while right < candidateCount {
            let offset = order?[right] ?? right
            let distance = frameDistance(candidates[offset].frame, requested)
            if distance > threshold || distance > bestDistance { break }
            consider(position: right, distance: distance)
            right += 1
        }

        let snappedFrame = bestOffset.map {
            max(lower, min(upper, candidates[$0].frame))
        } ?? requested
        return SubtitleSnapFrameResult(
            requestedFrame: requested,
            snappedFrame: snappedFrame,
            candidateOffset: bestOffset
        )
    }

    /// Returns offsets into the caller's original array, sorted by frame and
    /// deduplicated using the same candidate priority as `resolve`.
    public static func deduplicatedCandidateOffsets<C: SubtitleSnapFrameCandidateProtocol>(
        _ candidates: [C]
    ) -> [Int] {
        guard !candidates.isEmpty else { return [] }
        let offsets = sortedOffsetsIfNeeded(candidates)
        var result: [Int] = []
        result.reserveCapacity(candidates.count)
        for position in candidates.indices {
            let offset = offsets?[position] ?? position
            if let previousOffset = result.last,
               candidates[previousOffset].frame == candidates[offset].frame {
                if candidatePriority(candidates[offset].kind)
                    > candidatePriority(candidates[previousOffset].kind) {
                    result[result.count - 1] = offset
                }
            } else {
                result.append(offset)
            }
        }
        return result
    }

    private static func sortedOffsetsIfNeeded<C: SubtitleSnapFrameCandidateProtocol>(
        _ candidates: [C]
    ) -> [Int]? {
        guard candidates.count > 1 else { return nil }
        var previousFrame = candidates[0].frame
        for index in 1..<candidates.count {
            if candidates[index].frame < previousFrame {
                return candidates.indices.sorted { lhs, rhs in
                    let left = candidates[lhs]
                    let right = candidates[rhs]
                    if left.frame == right.frame {
                        return candidatePriority(left.kind)
                            > candidatePriority(right.kind)
                    }
                    return left.frame < right.frame
                }
            }
            previousFrame = candidates[index].frame
        }
        return nil
    }

    private static func firstCandidateIndex(
        candidateCount: Int,
        atOrAfter requestedFrame: Int,
        frameAt: (Int) -> Int
    ) -> Int {
        var low = 0
        var high = candidateCount
        while low < high {
            let middle = (low + high) >> 1
            if frameAt(middle) < requestedFrame {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    private static func frameDistance(_ lhs: Int, _ rhs: Int) -> UInt {
        let high = max(lhs, rhs)
        let low = min(lhs, rhs)
        let (distance, overflow) = high.subtractingReportingOverflow(low)
        return overflow ? UInt.max : UInt(distance)
    }

    private static func candidatePriority(_ kind: String) -> Int {
        switch kind {
        case "cut_exact": 13
        case "playhead": 12
        case "subtitle": 11
        case "gap": 8
        case "cut_detected": 7
        case "vad": 6
        case "timeline": 5
        default: 0
        }
    }
}
