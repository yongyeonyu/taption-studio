import Foundation

struct SubtitleBoundarySnapCandidate: Equatable, Sendable {
    let frame: Int
    let segmentID: UUID?
    let kind: String
}

struct SubtitleBoundarySnapResult: Equatable, Sendable {
    let requestedFrame: Int
    let snappedFrame: Int
    let candidate: SubtitleBoundarySnapCandidate?

    var didSnap: Bool {
        candidate != nil
    }
}

enum SubtitleBoundarySnapping {
    static func snapFrame(
        requestedFrame: Int,
        candidates: [SubtitleBoundarySnapCandidate],
        fps: Double,
        minimumFrame: Int,
        maximumFrame: Int,
        excludedOriginalFrames: Set<Int> = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> Int {
        snapResult(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: fps,
            minimumFrame: minimumFrame,
            maximumFrame: maximumFrame,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        ).snappedFrame
    }

    static func snapResult(
        requestedFrame: Int,
        candidates: [SubtitleBoundarySnapCandidate],
        fps: Double,
        minimumFrame: Int,
        maximumFrame: Int,
        excludedOriginalFrames: Set<Int> = [],
        enableMagnetSnapping: Bool = true,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> SubtitleBoundarySnapResult {
        let lower = min(minimumFrame, maximumFrame)
        let upper = max(minimumFrame, maximumFrame)
        let requested = max(lower, min(upper, requestedFrame))
        guard enableMagnetSnapping else {
            return SubtitleBoundarySnapResult(
                requestedFrame: requested,
                snappedFrame: requested,
                candidate: nil
            )
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let threshold = snapThresholdFrames(
            fps: normalizedFPS,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let preparedCandidates = sortedCandidatesIfNeeded(candidates)
        guard !preparedCandidates.isEmpty, threshold > 0 else {
            return SubtitleBoundarySnapResult(
                requestedFrame: requested,
                snappedFrame: requested,
                candidate: nil
            )
        }

        var best: SubtitleBoundarySnapCandidate?
        var bestDistance = Int.max
        var bestPriority = Int.min

        let startIndex = firstCandidateIndex(
            for: preparedCandidates,
            atOrAfter: requested
        )

        var left = startIndex - 1
        while left >= 0 {
            let candidate = preparedCandidates[left]
            let candidateFrame = candidate.frame
            let distance = requested - candidateFrame
            if distance > threshold {
                break
            }
            let maxDistance = candidate.kind == "vad" ? max(4, threshold / 2) : threshold
            if distance <= maxDistance,
               candidateFrame >= lower && candidateFrame <= upper,
               !isExcluded(candidateFrame, by: excludedOriginalFrames) {
                let priority = candidatePriority(candidate.kind)
                if distance < bestDistance || (distance == bestDistance && priority > bestPriority) {
                    best = candidate
                    bestDistance = distance
                    bestPriority = priority
                }
            }
            left -= 1
        }

        var right = startIndex
        while right < preparedCandidates.count {
            let candidate = preparedCandidates[right]
            let candidateFrame = candidate.frame
            let distance = candidateFrame - requested
            if distance > threshold {
                break
            }
            let maxDistance = candidate.kind == "vad" ? max(4, threshold / 2) : threshold
            if distance <= maxDistance,
               candidateFrame >= lower && candidateFrame <= upper,
               !isExcluded(candidateFrame, by: excludedOriginalFrames) {
                let priority = candidatePriority(candidate.kind)
                if distance < bestDistance || (distance == bestDistance && priority > bestPriority) {
                    best = candidate
                    bestDistance = distance
                    bestPriority = priority
                }
            }
            right += 1
        }

        let snappedFrame = best.map { max(lower, min(upper, $0.frame)) } ?? requested
        return SubtitleBoundarySnapResult(
            requestedFrame: requested,
            snappedFrame: snappedFrame,
            candidate: best
        )
    }

    static func candidates(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        excluding segmentID: UUID,
        playheadFrame: Int? = nil,
        speechRanges: [WaveformSpeechRange] = []
    ) -> [SubtitleBoundarySnapCandidate] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let durationFrame = max(totalFrames, inferredTotalFrames(from: subtitles, fps: normalizedFPS))
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity(max(0, subtitles.count - 1) * 2 + 3 + speechRanges.count * 2)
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

        for range in speechRanges {
            let startFrame = FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest)
            candidates.append(SubtitleBoundarySnapCandidate(frame: startFrame, segmentID: nil, kind: "vad"))
            candidates.append(SubtitleBoundarySnapCandidate(frame: endFrame, segmentID: nil, kind: "vad"))
        }

        let excludedIndex = subtitles.firstIndex(where: { $0.id == segmentID })

        for (index, segment) in subtitles.enumerated() {
            guard segment.id != segmentID else { continue }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let kind = segment.isGap ? "gap" : "subtitle"

            var excludeStart = false
            if let excludedIndex, index == excludedIndex + 1 {
                let excludedSegment = subtitles[excludedIndex]
                let excludedRange = FrameClockSync.segmentFrameRange(for: excludedSegment, fps: normalizedFPS)
                if range.lowerBound == excludedRange.upperBound {
                    excludeStart = true
                }
            }

            var excludeEnd = false
            if let excludedIndex, index == excludedIndex - 1 {
                let excludedSegment = subtitles[excludedIndex]
                let excludedRange = FrameClockSync.segmentFrameRange(for: excludedSegment, fps: normalizedFPS)
                if range.upperBound == excludedRange.lowerBound {
                    excludeEnd = true
                }
            }

            if !excludeStart {
                candidates.append(SubtitleBoundarySnapCandidate(frame: range.lowerBound, segmentID: segment.id, kind: kind))
            }
            if !excludeEnd {
                candidates.append(SubtitleBoundarySnapCandidate(frame: range.upperBound, segmentID: segment.id, kind: kind))
            }
        }

        return deduplicatedCandidates(candidates)
    }

    static func scaledThresholdFrames(
        baseFrames: Int,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        minimumFrames: Int = 1,
        maximumFrames: Int? = nil
    ) -> Int {
        let scaled = Int(
            (
                Double(baseFrames)
                    * EditorInterfaceSettings.magnetSnappingStrengthMultiplier(
                        for: magnetSnappingStrengthStep
                    )
            ).rounded()
        )
        let clamped = max(minimumFrames, scaled)
        if let maximumFrames {
            return min(maximumFrames, clamped)
        }
        return clamped
    }

    static func snapThresholdFrames(
        fps: Double,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> Int {
        let baseThreshold = max(6, Int((FrameClockSync.normalizeFPS(fps) * 0.098).rounded()))
        return scaledThresholdFrames(
            baseFrames: baseThreshold,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    static func playheadSnapThresholdFrames(
        fps: Double,
        timelineIsExpanded: Bool,
        totalFrames: Int,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> Int {
        let baseThreshold: Int
        if timelineIsExpanded {
            baseThreshold = max(6, Int((FrameClockSync.normalizeFPS(fps) * 0.098).rounded()))
        } else {
            let totalFrameCount = Double(max(totalFrames, 1))
            baseThreshold = max(6, min(30, Int((totalFrameCount / 100.0).rounded())))
        }
        let playheadThreshold = max(1, Int((Double(baseThreshold) * 1.1 / 3.0).rounded()))
        return scaledThresholdFrames(
            baseFrames: playheadThreshold,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    private static func isExcluded(_ candidateFrame: Int, by excludedOriginalFrames: Set<Int>) -> Bool {
        // CORE UX FEATURE: 1-frame silence gaps must still be valid magnetic snap targets.
        // 삭제 금지: excluding +/-1 frames suppresses snap + pause on a real one-frame gap.
        // Only block the exact original frame so short silence attachments still magnet-stop.
        excludedOriginalFrames.contains(candidateFrame)
    }

    private static func sortedCandidatesIfNeeded(_ candidates: [SubtitleBoundarySnapCandidate]) -> [SubtitleBoundarySnapCandidate] {
        guard candidates.count > 1 else { return candidates }
        var isSorted = true
        var previous = candidates[0].frame
        for index in 1..<candidates.count {
            if candidates[index].frame < previous {
                isSorted = false
                break
            }
            previous = candidates[index].frame
        }
        if isSorted {
            return candidates
        }
        return candidates.sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                return candidatePriority(lhs.kind) > candidatePriority(rhs.kind)
            }
            return lhs.frame < rhs.frame
        }
    }

    private static func firstCandidateIndex(
        for candidates: [SubtitleBoundarySnapCandidate],
        atOrAfter requestedFrame: Int
    ) -> Int {
        var low = 0
        var high = candidates.count
        while low < high {
            let mid = (low + high) >> 1
            if candidates[mid].frame < requestedFrame {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private static func inferredTotalFrames(from subtitles: [SubtitleSegment], fps: Double) -> Int {
        var maxFrame = 0
        for subtitle in subtitles where !subtitle.isGap {
            let endFrame = FrameClockSync.frame(for: subtitle.end, fps: fps, mode: .ceil)
            if endFrame > maxFrame {
                maxFrame = endFrame
            }
        }
        return maxFrame
    }

    static func deduplicatedCandidates(
        _ candidates: [SubtitleBoundarySnapCandidate]
    ) -> [SubtitleBoundarySnapCandidate] {
        guard !candidates.isEmpty else {
            return []
        }
        guard candidates.count > 1 else {
            return candidates
        }
        let prepared = sortedCandidatesIfNeeded(candidates)
        var deduplicated: [SubtitleBoundarySnapCandidate] = []
        deduplicated.reserveCapacity(prepared.count)
        for candidate in prepared {
            if let previous = deduplicated.last, previous.frame == candidate.frame {
                if candidatePriority(candidate.kind) > candidatePriority(previous.kind) {
                    deduplicated[deduplicated.count - 1] = candidate
                }
                continue
            }
            deduplicated.append(candidate)
        }
        return deduplicated
    }

    private static func candidatePriority(_ kind: String) -> Int {
        switch kind {
        case "playhead":
            return 11
        case "subtitle":
            return 10
        case "gap":
            return 8
        case "vad":
            return 6
        case "timeline":
            return 5
        default:
            return 0
        }
    }
}
