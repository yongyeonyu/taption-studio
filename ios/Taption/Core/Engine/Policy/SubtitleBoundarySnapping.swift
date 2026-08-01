import Foundation

struct SubtitleBoundarySnapCandidate: Equatable, Sendable {
    let frame: Int
    let segmentID: UUID?
    let kind: String
}

struct SubtitleBoundarySnapCandidateCache: Equatable, Sendable {
    let resolvedTotalFrames: Int?
    let candidates: [SubtitleBoundarySnapCandidate]
    /// Count of `cut_`-kind candidates, computed once at build. The cache is a
    /// per-drag-session snapshot whose candidates never change, but the boundary
    /// drag summary reads this count on every tick; memoizing it here removes a
    /// per-tick `candidates.filter { … }.count` O(n) scan + array allocation from
    /// the live drag path.
    let cutCandidateCount: Int

    init(candidates: [SubtitleBoundarySnapCandidate], resolvedTotalFrames: Int? = nil) {
        self.resolvedTotalFrames = resolvedTotalFrames
        let deduplicated = SubtitleBoundarySnapping.deduplicatedCandidates(candidates)
        self.candidates = deduplicated
        var cutCount = 0
        for candidate in deduplicated where candidate.kind.hasPrefix("cut_") {
            cutCount += 1
        }
        self.cutCandidateCount = cutCount
    }

    init(
        subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        excluding segmentID: UUID,
        playheadFrame: Int? = nil,
        speechRanges: [WaveformSpeechRange] = [],
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty
    ) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(
            1,
            totalFrames,
            FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        )
        self.init(
            candidates: SubtitleBoundarySnapping.candidates(
                from: subtitles,
                fps: normalizedFPS,
                totalFrames: resolvedTotalFrames,
                excluding: segmentID,
                playheadFrame: playheadFrame,
                speechRanges: speechRanges,
                cutCandidates: cutCandidates
            ),
            resolvedTotalFrames: resolvedTotalFrames
        )
    }

    func candidates(matching resolvedTotalFrames: Int) -> [SubtitleBoundarySnapCandidate]? {
        guard let cacheTotalFrames = self.resolvedTotalFrames else {
            return candidates
        }
        return cacheTotalFrames == resolvedTotalFrames ? candidates : nil
    }
}

nonisolated struct TimelineCutBoundaryCandidate: Equatable, Sendable {
    enum Kind: String, Sendable {
        case exact = "cut_exact"
        case detected = "cut_detected"
    }

    let frame: Int
    let kind: Kind
}

nonisolated struct TimelineCutBoundaryCandidateStore: Equatable, Sendable {
    static let empty = TimelineCutBoundaryCandidateStore(candidates: [], totalFrames: 0)

    let candidates: [TimelineCutBoundaryCandidate]
    let totalFrames: Int

    init(candidates: [TimelineCutBoundaryCandidate], totalFrames: Int) {
        let resolvedTotalFrames = max(0, totalFrames)
        self.totalFrames = resolvedTotalFrames
        self.candidates = Self.deduplicated(
            candidates.map { candidate in
                TimelineCutBoundaryCandidate(
                    frame: min(max(0, candidate.frame), resolvedTotalFrames),
                    kind: candidate.kind
                )
            }
        )
    }

    var isEmpty: Bool {
        candidates.isEmpty
    }

    var count: Int {
        candidates.count
    }

    var exactCount: Int {
        candidates.filter { $0.kind == .exact }.count
    }

    var exactFrames: Set<Int> {
        Set(candidates.compactMap { candidate in
            candidate.kind == .exact ? candidate.frame : nil
        })
    }

    var detectedCount: Int {
        candidates.filter { $0.kind == .detected }.count
    }

    func merging(_ additionalCandidates: [TimelineCutBoundaryCandidate]) -> TimelineCutBoundaryCandidateStore {
        TimelineCutBoundaryCandidateStore(
            candidates: candidates + additionalCandidates,
            totalFrames: totalFrames
        )
    }

    func merging(
        _ additionalCandidates: [TimelineCutBoundaryCandidate],
        totalFrames: Int
    ) -> TimelineCutBoundaryCandidateStore {
        TimelineCutBoundaryCandidateStore(
            candidates: candidates + additionalCandidates,
            totalFrames: max(self.totalFrames, totalFrames)
        )
    }

    func mergingDetected(frames: [Int]) -> TimelineCutBoundaryCandidateStore {
        mergingDetected(frames: frames, totalFrames: totalFrames)
    }

    func mergingDetected(frames: [Int], totalFrames: Int) -> TimelineCutBoundaryCandidateStore {
        let resolvedTotalFrames = max(self.totalFrames, totalFrames)
        return TimelineCutBoundaryCandidateStore(
            candidates: candidates + frames.map { TimelineCutBoundaryCandidate(frame: $0, kind: .detected) },
            totalFrames: resolvedTotalFrames
        )
    }

    static func exact(frames: [Int], totalFrames: Int) -> TimelineCutBoundaryCandidateStore {
        TimelineCutBoundaryCandidateStore(
            candidates: frames.map { TimelineCutBoundaryCandidate(frame: $0, kind: .exact) },
            totalFrames: totalFrames
        )
    }

    static func detected(frames: [Int], totalFrames: Int) -> TimelineCutBoundaryCandidateStore {
        TimelineCutBoundaryCandidateStore(
            candidates: frames.map { TimelineCutBoundaryCandidate(frame: $0, kind: .detected) },
            totalFrames: totalFrames
        )
    }

    static func projectMetadata(
        clips: [AISSProjectMappedClip],
        cutBoundaries: [AISSProjectCutBoundary],
        totalFrames: Int
    ) -> TimelineCutBoundaryCandidateStore {
        let resolvedTotalFrames = max(0, totalFrames)
        let clipCandidates = clips.flatMap { clip in
            [clip.timelineStartFrame, clip.timelineEndFrame]
        }.filter { frame in
            frame > 0 && frame < resolvedTotalFrames
        }.map { frame in
            TimelineCutBoundaryCandidate(frame: frame, kind: .exact)
        }
        let explicitCandidates = cutBoundaries.map { boundary in
            TimelineCutBoundaryCandidate(
                frame: boundary.frame,
                kind: boundary.kind == .exact ? .exact : .detected
            )
        }
        return TimelineCutBoundaryCandidateStore(
            candidates: clipCandidates + explicitCandidates,
            totalFrames: resolvedTotalFrames
        )
    }

    func snapCandidates() -> [SubtitleBoundarySnapCandidate] {
        candidates.map { candidate in
            SubtitleBoundarySnapCandidate(
                frame: candidate.frame,
                segmentID: nil,
                kind: candidate.kind.rawValue
            )
        }
    }

    func nearestCandidate(to frame: Int, maximumDistance: Int? = nil) -> TimelineCutBoundaryCandidate? {
        guard !candidates.isEmpty else { return nil }
        let requested = FrameClockSync.clampedFrame(frame, totalFrames: max(1, totalFrames))
        let startIndex = firstCandidateIndex(atOrAfter: requested)
        var best: TimelineCutBoundaryCandidate?
        var bestDistance = Int.max
        var bestPriority = Int.min

        func consider(_ candidate: TimelineCutBoundaryCandidate) {
            let distance = abs(candidate.frame - requested)
            if let maximumDistance, distance > maximumDistance {
                return
            }
            let priority = Self.priority(candidate.kind)
            if distance < bestDistance || (distance == bestDistance && priority > bestPriority) {
                best = candidate
                bestDistance = distance
                bestPriority = priority
            }
        }

        if startIndex < candidates.count {
            consider(candidates[startIndex])
        }
        if startIndex > 0 {
            consider(candidates[startIndex - 1])
        }
        return best
    }

    private func firstCandidateIndex(atOrAfter frame: Int) -> Int {
        var low = 0
        var high = candidates.count
        while low < high {
            let mid = (low + high) >> 1
            if candidates[mid].frame < frame {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private static func deduplicated(
        _ candidates: [TimelineCutBoundaryCandidate]
    ) -> [TimelineCutBoundaryCandidate] {
        guard !candidates.isEmpty else { return [] }
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.frame == rhs.frame {
                return priority(lhs.kind) > priority(rhs.kind)
            }
            return lhs.frame < rhs.frame
        }
        var result: [TimelineCutBoundaryCandidate] = []
        result.reserveCapacity(sorted.count)
        for candidate in sorted {
            if let previous = result.last, previous.frame == candidate.frame {
                if priority(candidate.kind) > priority(previous.kind) {
                    result[result.count - 1] = candidate
                }
            } else {
                result.append(candidate)
            }
        }
        return result
    }

    private static func priority(_ kind: TimelineCutBoundaryCandidate.Kind) -> Int {
        switch kind {
        case .exact:
            return 2
        case .detected:
            return 1
        }
    }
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        candidatesAreSorted: Bool = false
    ) -> Int {
        snapResult(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: fps,
            minimumFrame: minimumFrame,
            maximumFrame: maximumFrame,
            excludedOriginalFrames: excludedOriginalFrames,
            enableMagnetSnapping: enableMagnetSnapping,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep,
            candidatesAreSorted: candidatesAreSorted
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
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep,
        thresholdFramesOverride: Int? = nil,
        candidatesAreSorted: Bool = false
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
        // `thresholdFramesOverride` lets zoom-aware callers (clip-trim boundary
        // drags) widen the radius past the fps-based default without forking the
        // lookup; the VAD half-radius rule below stays relative to whichever
        // threshold is in effect.
        let threshold = thresholdFramesOverride ?? snapThresholdFrames(
            fps: normalizedFPS,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        let preparedCandidates = candidatesAreSorted
            ? candidates
            : sortedCandidatesIfNeeded(candidates)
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
        speechRanges: [WaveformSpeechRange] = [],
        cutCandidates: TimelineCutBoundaryCandidateStore = .empty
    ) -> [SubtitleBoundarySnapCandidate] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let durationFrame = max(totalFrames, inferredTotalFrames(from: subtitles, fps: normalizedFPS))
        var candidates: [SubtitleBoundarySnapCandidate] = []
        candidates.reserveCapacity(max(0, subtitles.count - 1) * 2 + 3 + speechRanges.count * 2 + cutCandidates.count)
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
        case "cut_exact":
            return 13
        case "playhead":
            return 12
        case "subtitle":
            return 11
        case "gap":
            return 8
        case "cut_detected":
            return 7
        case "vad":
            return 6
        case "timeline":
            return 5
        default:
            return 0
        }
    }
}
