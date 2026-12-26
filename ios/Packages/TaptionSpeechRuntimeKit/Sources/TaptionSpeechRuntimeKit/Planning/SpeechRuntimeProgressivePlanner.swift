import Foundation

public struct SpeechRuntimeTimeRange: Equatable, Codable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval

    public init(start: TimeInterval, end: TimeInterval) {
        self.start = start
        self.end = end
    }

    public var duration: TimeInterval { max(0, end - start) }
}

public enum SpeechRuntimeWindowStrategyID: String, CaseIterable, Codable, Sendable {
    case wholeFile = "whole_file"
    case window180Seconds = "window_180s"
    case window600Seconds = "window_600s"
    case adaptiveWindow = "adaptive_window"
    case aggregatedContextWindow = "aggregated_context_window"

    public var defaultWindowDuration: TimeInterval {
        switch self {
        case .wholeFile: 0
        case .window180Seconds, .adaptiveWindow, .aggregatedContextWindow: 180
        case .window600Seconds: 600
        }
    }

    public var aggregatesDecodeContext: Bool { self == .aggregatedContextWindow }

    public var publishWindowPlanningStrategy: Self {
        self == .aggregatedContextWindow ? .adaptiveWindow : self
    }
}

public enum SpeechRuntimeVADWindowPolicyID: String, CaseIterable, Codable, Sendable {
    case disabled
    case raw
    case overlapMerge = "overlap_merge"
}

public struct SpeechRuntimeProgressiveWindow: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let timeRange: SpeechRuntimeTimeRange
    public let sequence: Int

    public init(id: UUID, timeRange: SpeechRuntimeTimeRange, sequence: Int) {
        self.id = id
        self.timeRange = timeRange
        self.sequence = sequence
    }
}

public struct SpeechRuntimeDecodeWindow: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let sequence: Int
    public let decodeRange: SpeechRuntimeTimeRange
    public let publishRange: SpeechRuntimeTimeRange
    public let publishWindows: [SpeechRuntimeProgressiveWindow]

    public init(
        id: UUID,
        sequence: Int,
        decodeRange: SpeechRuntimeTimeRange,
        publishRange: SpeechRuntimeTimeRange,
        publishWindows: [SpeechRuntimeProgressiveWindow]
    ) {
        self.id = id
        self.sequence = sequence
        self.decodeRange = decodeRange
        self.publishRange = publishRange
        self.publishWindows = publishWindows
    }

    public var leadingOverlap: TimeInterval { max(0, publishRange.start - decodeRange.start) }
    public var trailingOverlap: TimeInterval { max(0, decodeRange.end - publishRange.end) }
    public var aggregatesPublishWindows: Bool { publishWindows.count > 1 }

    public func owns(midpoint: TimeInterval, isFinal: Bool) -> Bool {
        guard midpoint >= publishRange.start else { return false }
        return isFinal ? midpoint <= publishRange.end : midpoint < publishRange.end
    }
}

public struct SpeechRuntimeProgressivePlan: Equatable, Sendable {
    public let jobID: UUID
    public let windowStrategyID: SpeechRuntimeWindowStrategyID
    public let vadWindowPolicy: SpeechRuntimeVADWindowPolicyID
    public let effectiveWindowDuration: TimeInterval
    public let firstStableWindowDuration: TimeInterval?
    public let windows: [SpeechRuntimeProgressiveWindow]
    public let publishMinimumInterval: TimeInterval
    public let allowsInteractivePlaybackDuringRecognition: Bool
    public let protectsUserEditedRows: Bool
    public let decodeWindows: [SpeechRuntimeDecodeWindow]
    public let decodeWindowDuration: TimeInterval
    public let decodeOverlapDuration: TimeInterval

    public var usesAggregatedDecodeContext: Bool {
        windowStrategyID.aggregatesDecodeContext
            && decodeWindows.contains(where: \.aggregatesPublishWindows)
    }
}

public enum SpeechRuntimeProgressivePlanner {
    public static let decodeHysteresisOverlapSeconds: TimeInterval = 3
    private static let decodeGroupMaximumInternalGap: TimeInterval = 2

    public static func plan(
        jobID: UUID = UUID(),
        duration: TimeInterval,
        windowDuration: TimeInterval,
        performanceProfile: SpeechRuntimePerformanceProfile,
        windowStrategy: SpeechRuntimeWindowStrategyID,
        vadSpeechRanges: [SpeechRuntimeTimeRange] = [],
        vadWindowPolicy: SpeechRuntimeVADWindowPolicyID = .overlapMerge,
        cutBoundaryTimes: [TimeInterval] = [],
        maximumDecodeWindowDuration: TimeInterval? = nil
    ) -> SpeechRuntimeProgressivePlan {
        let clampedDuration = max(0, duration)
        let partitions = cutPartitions(
            duration: clampedDuration,
            cutBoundaryTimes: cutBoundaryTimes
        )
        if partitions.count > 1 {
            var allWindows: [SpeechRuntimeProgressiveWindow] = []
            var allDecodeWindows: [SpeechRuntimeDecodeWindow] = []
            var effectiveDuration: TimeInterval = 0
            var firstDuration: TimeInterval?
            var decodeDuration: TimeInterval = 0
            var overlapDuration: TimeInterval = 0
            var nextWindowSeq = 1
            var nextDecodeSeq = 1
            for partition in partitions {
                let pStart = partition.start
                let pEnd = partition.end
                let pDuration = pEnd - pStart
                guard pDuration > 0 else { continue }
                let localVAD = vadSpeechRanges.compactMap { range -> SpeechRuntimeTimeRange? in
                    let start = max(pStart, range.start) - pStart
                    let end = min(pEnd, range.end) - pStart
                    return end > start ? SpeechRuntimeTimeRange(start: start, end: end) : nil
                }
                let subPlan = plan(
                    jobID: jobID,
                    duration: pDuration,
                    windowDuration: windowDuration,
                    performanceProfile: performanceProfile,
                    windowStrategy: windowStrategy,
                    vadSpeechRanges: localVAD,
                    vadWindowPolicy: vadWindowPolicy,
                    cutBoundaryTimes: [],
                    maximumDecodeWindowDuration: maximumDecodeWindowDuration
                )
                effectiveDuration = max(effectiveDuration, subPlan.effectiveWindowDuration)
                if firstDuration == nil { firstDuration = subPlan.firstStableWindowDuration }
                decodeDuration = max(decodeDuration, subPlan.decodeWindowDuration)
                overlapDuration = max(overlapDuration, subPlan.decodeOverlapDuration)
                var shiftedByID: [UUID: SpeechRuntimeProgressiveWindow] = [:]
                for win in subPlan.windows {
                    let sStart = min(max(pStart, pStart + win.timeRange.start), pEnd)
                    let sEnd = min(max(sStart, pStart + win.timeRange.end), pEnd)
                    let shifted = SpeechRuntimeProgressiveWindow(
                        id: win.id,
                        timeRange: SpeechRuntimeTimeRange(start: sStart, end: sEnd),
                        sequence: nextWindowSeq
                    )
                    nextWindowSeq += 1
                    shiftedByID[win.id] = shifted
                    allWindows.append(shifted)
                }
                for dWin in subPlan.decodeWindows {
                    let dStart = min(max(pStart, pStart + dWin.decodeRange.start), pEnd)
                    let dEnd = min(max(dStart, pStart + dWin.decodeRange.end), pEnd)
                    let pubStart = min(max(pStart, pStart + dWin.publishRange.start), pEnd)
                    let pubEnd = min(max(pubStart, pStart + dWin.publishRange.end), pEnd)
                    let pubWins = dWin.publishWindows.compactMap { shiftedByID[$0.id] }
                    allDecodeWindows.append(
                        SpeechRuntimeDecodeWindow(
                            id: dWin.id,
                            sequence: nextDecodeSeq,
                            decodeRange: SpeechRuntimeTimeRange(start: dStart, end: dEnd),
                            publishRange: SpeechRuntimeTimeRange(start: pubStart, end: pubEnd),
                            publishWindows: pubWins
                        )
                    )
                    nextDecodeSeq += 1
                }
            }
            return SpeechRuntimeProgressivePlan(
                jobID: jobID,
                windowStrategyID: windowStrategy,
                vadWindowPolicy: vadWindowPolicy,
                effectiveWindowDuration: effectiveDuration,
                firstStableWindowDuration: firstDuration,
                windows: allWindows,
                publishMinimumInterval: performanceProfile.stagePublishMinimumInterval,
                allowsInteractivePlaybackDuringRecognition: performanceProfile.keepsPlaybackLaneIndependent,
                protectsUserEditedRows: true,
                decodeWindows: allDecodeWindows,
                decodeWindowDuration: decodeDuration,
                decodeOverlapDuration: overlapDuration
            )
        }
        let publishStrategy = windowStrategy.publishWindowPlanningStrategy
        let requestedWindowDuration = max(
            1,
            windowDuration > 0 ? windowDuration : publishStrategy.defaultWindowDuration
        )
        let effectiveDuration = effectiveWindowDuration(
            strategy: publishStrategy,
            duration: clampedDuration,
            requestedWindowDuration: requestedWindowDuration,
            performanceProfile: performanceProfile
        )
        let firstDuration = firstStableWindowDuration(
            strategy: publishStrategy,
            duration: clampedDuration,
            effectiveWindowDuration: effectiveDuration,
            performanceProfile: performanceProfile
        )
        let windows = progressiveWindows(
            duration: clampedDuration,
            effectiveWindowDuration: effectiveDuration,
            firstWindowDuration: firstDuration,
            vadSpeechRanges: vadSpeechRanges,
            vadWindowPolicy: vadWindowPolicy
        )
        let baseDecodeDuration = decodeWindowDuration(
            strategy: windowStrategy,
            duration: clampedDuration,
            effectiveWindowDuration: effectiveDuration,
            performanceProfile: performanceProfile
        )
        let decodeDuration: TimeInterval
        if let maximumDecodeWindowDuration,
           maximumDecodeWindowDuration.isFinite,
           maximumDecodeWindowDuration > 0 {
            decodeDuration = min(baseDecodeDuration, max(effectiveDuration, maximumDecodeWindowDuration))
        } else {
            decodeDuration = baseDecodeDuration
        }
        let overlap = decodeOverlapDuration(
            strategy: windowStrategy,
            decodeWindowDuration: decodeDuration
        )
        let originalDecodeWindows = decodeWindows(
            strategy: windowStrategy,
            publishWindows: windows,
            duration: clampedDuration,
            decodeWindowDuration: decodeDuration,
            overlap: overlap
        )
        // VAD is allowed to omit audio, but audio already decoded for context
        // must not fall between all publish owners. Keep the decoder inputs
        // unchanged and partition that context together with its stable ranges.
        let assignsContext = vadWindowPolicy != .raw
            && windowStrategy.aggregatesDecodeContext
            && originalDecodeWindows.contains(where: \.aggregatesPublishWindows)
        let decodeWindows = assignsContext
            ? assigningDecodedContext(originalDecodeWindows)
            : originalDecodeWindows
        let publishedWindows = assignsContext
            ? decodeWindows.flatMap(\.publishWindows)
            : windows

        return SpeechRuntimeProgressivePlan(
            jobID: jobID,
            windowStrategyID: windowStrategy,
            vadWindowPolicy: vadWindowPolicy,
            effectiveWindowDuration: effectiveDuration,
            firstStableWindowDuration: firstDuration,
            windows: publishedWindows,
            publishMinimumInterval: performanceProfile.stagePublishMinimumInterval,
            allowsInteractivePlaybackDuringRecognition: performanceProfile.keepsPlaybackLaneIndependent,
            protectsUserEditedRows: true,
            decodeWindows: decodeWindows,
            decodeWindowDuration: decodeDuration,
            decodeOverlapDuration: overlap
        )
    }

    private static func assigningDecodedContext(
        _ windows: [SpeechRuntimeDecodeWindow]
    ) -> [SpeechRuntimeDecodeWindow] {
        windows.enumerated().map { index, window in
            var start = window.decodeRange.start
            var end = window.decodeRange.end
            if index > 0 {
                let previous = windows[index - 1]
                if previous.decodeRange.end >= start {
                    start = (previous.publishRange.end + window.publishRange.start) / 2
                }
            }
            if index + 1 < windows.count {
                let next = windows[index + 1]
                if end >= next.decodeRange.start {
                    end = (window.publishRange.end + next.publishRange.start) / 2
                }
            }
            let published = window.publishWindows.enumerated().map { offset, part in
                let lower = offset == 0
                    ? start
                    : (window.publishWindows[offset - 1].timeRange.end + part.timeRange.start) / 2
                let upper = offset + 1 == window.publishWindows.count
                    ? end
                    : (part.timeRange.end + window.publishWindows[offset + 1].timeRange.start) / 2
                return SpeechRuntimeProgressiveWindow(
                    id: part.id,
                    timeRange: .init(start: lower, end: upper),
                    sequence: part.sequence
                )
            }
            return SpeechRuntimeDecodeWindow(
                id: window.id,
                sequence: window.sequence,
                decodeRange: window.decodeRange,
                publishRange: .init(start: start, end: end),
                publishWindows: published
            )
        }
    }

    public static func oneDecodeWindowPerPublishWindow(
        _ windows: [SpeechRuntimeProgressiveWindow]
    ) -> [SpeechRuntimeDecodeWindow] {
        windows.enumerated().map { offset, window in
            SpeechRuntimeDecodeWindow(
                id: window.id,
                sequence: offset + 1,
                decodeRange: window.timeRange,
                publishRange: window.timeRange,
                publishWindows: [window]
            )
        }
    }

    private static func decodeWindowDuration(
        strategy: SpeechRuntimeWindowStrategyID,
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        performanceProfile: SpeechRuntimePerformanceProfile
    ) -> TimeInterval {
        guard strategy.aggregatesDecodeContext, duration > 0 else {
            return effectiveWindowDuration
        }
        return min(
            duration,
            max(effectiveWindowDuration, adaptiveLongFormWindowDuration(for: performanceProfile.deviceTier))
        )
    }

    private static func decodeOverlapDuration(
        strategy: SpeechRuntimeWindowStrategyID,
        decodeWindowDuration: TimeInterval
    ) -> TimeInterval {
        guard strategy.aggregatesDecodeContext, decodeWindowDuration > 0 else { return 0 }
        return max(0, min(decodeHysteresisOverlapSeconds, decodeWindowDuration / 4))
    }

    private static func decodeWindows(
        strategy: SpeechRuntimeWindowStrategyID,
        publishWindows: [SpeechRuntimeProgressiveWindow],
        duration: TimeInterval,
        decodeWindowDuration: TimeInterval,
        overlap: TimeInterval
    ) -> [SpeechRuntimeDecodeWindow] {
        guard strategy.aggregatesDecodeContext,
              decodeWindowDuration > 0,
              publishWindows.count > 1 else {
            return oneDecodeWindowPerPublishWindow(publishWindows)
        }

        var groups: [[SpeechRuntimeProgressiveWindow]] = []
        var current: [SpeechRuntimeProgressiveWindow] = []
        for window in publishWindows {
            if window.sequence == 1 {
                groups.append([window])
                continue
            }
            guard let first = current.first, let last = current.last else {
                current = [window]
                continue
            }
            let exceedsTarget = window.timeRange.end - first.timeRange.start > decodeWindowDuration
            let gap = window.timeRange.start - last.timeRange.end
            if exceedsTarget || gap > decodeGroupMaximumInternalGap {
                groups.append(current)
                current = [window]
            } else {
                current.append(window)
            }
        }
        if !current.isEmpty { groups.append(current) }

        return groups.enumerated().compactMap { offset, group in
            guard let first = group.first, let last = group.last else { return nil }
            let publishRange = SpeechRuntimeTimeRange(
                start: first.timeRange.start,
                end: last.timeRange.end
            )
            let leading = offset == 0 ? 0 : overlap
            return SpeechRuntimeDecodeWindow(
                id: UUID(),
                sequence: offset + 1,
                decodeRange: SpeechRuntimeTimeRange(
                    start: max(0, publishRange.start - leading),
                    end: min(max(duration, publishRange.end), publishRange.end + overlap)
                ),
                publishRange: publishRange,
                publishWindows: group
            )
        }
    }

    private static func progressiveWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        firstWindowDuration: TimeInterval?,
        vadSpeechRanges: [SpeechRuntimeTimeRange],
        vadWindowPolicy: SpeechRuntimeVADWindowPolicyID
    ) -> [SpeechRuntimeProgressiveWindow] {
        if vadWindowPolicy != .disabled {
            let speechWindows = speechRangeWindows(
                duration: duration,
                effectiveWindowDuration: effectiveWindowDuration,
                vadSpeechRanges: vadSpeechRanges,
                minimumWindowDuration: firstWindowDuration ?? min(effectiveWindowDuration, 5),
                vadWindowPolicy: vadWindowPolicy
            )
            if !speechWindows.isEmpty { return speechWindows }
        }

        var windows: [SpeechRuntimeProgressiveWindow] = []
        var start: TimeInterval = 0
        var sequence = 1
        while start < duration {
            let end: TimeInterval
            if sequence == 1, let firstWindowDuration {
                end = min(duration, start + firstWindowDuration)
            } else if let firstWindowDuration,
                      start < effectiveWindowDuration,
                      firstWindowDuration < effectiveWindowDuration {
                end = min(duration, effectiveWindowDuration)
            } else {
                end = min(duration, start + effectiveWindowDuration)
            }
            windows.append(window(start: start, end: end, sequence: sequence))
            sequence += 1
            start = end
        }
        return windows
    }

    private static func speechRangeWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        vadSpeechRanges: [SpeechRuntimeTimeRange],
        minimumWindowDuration: TimeInterval,
        vadWindowPolicy: SpeechRuntimeVADWindowPolicyID,
        padding: TimeInterval = 1.25,
        mergeGapTolerance: TimeInterval = 2
    ) -> [SpeechRuntimeProgressiveWindow] {
        guard duration > 0, effectiveWindowDuration > 0 else { return [] }
        if vadWindowPolicy == .raw {
            return rawSpeechRangeWindows(
                duration: duration,
                effectiveWindowDuration: effectiveWindowDuration,
                vadSpeechRanges: vadSpeechRanges
            )
        }
        let normalized = vadSpeechRanges.compactMap { range -> SpeechRuntimeTimeRange? in
            let start = max(0, min(duration, range.start - padding))
            let end = max(0, min(duration, range.end + padding))
            return end > start ? SpeechRuntimeTimeRange(start: start, end: end) : nil
        }
        .sorted(by: rangeOrder)
        guard !normalized.isEmpty else { return [] }

        let merged = mergeSpeechRanges(normalized, gapTolerance: mergeGapTolerance)
        let minimum = min(effectiveWindowDuration, max(1, minimumWindowDuration))
        let expanded = mergeSpeechRanges(
            merged.map { expandedSpeechRange($0, duration: duration, minimumDuration: minimum) },
            gapTolerance: 0
        )
        // Bridge short holes only AFTER minimum-context expansion. Doing so
        // earlier can merge two short ranges before each receives its padding,
        // removing audio that the old planner already decoded.
        let contextual = mergeSpeechRanges(expanded, gapTolerance: decodeHysteresisOverlapSeconds)
        var windows: [SpeechRuntimeProgressiveWindow] = []
        for range in contextual {
            var start = range.start
            while start < range.end {
                var end = min(range.end, start + effectiveWindowDuration)
                if range.end - end > 0, range.end - end < minimum { end = range.end }
                windows.append(window(start: start, end: end, sequence: windows.count + 1))
                start = end
            }
        }
        return windows
    }

    private static func rawSpeechRangeWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        vadSpeechRanges: [SpeechRuntimeTimeRange]
    ) -> [SpeechRuntimeProgressiveWindow] {
        guard duration > 0, effectiveWindowDuration > 0 else { return [] }
        let ranges = vadSpeechRanges.compactMap { range -> SpeechRuntimeTimeRange? in
            let start = max(0, min(duration, range.start))
            let end = max(0, min(duration, range.end))
            return end > start ? SpeechRuntimeTimeRange(start: start, end: end) : nil
        }
        .sorted(by: rangeOrder)

        if rawSpeechRangeWindowCount(ranges, effectiveWindowDuration: effectiveWindowDuration)
            > pathologicalRawWindowLimit(duration: duration, effectiveWindowDuration: effectiveWindowDuration) {
            return packedRawSpeechRangeWindows(ranges, effectiveWindowDuration: effectiveWindowDuration)
        }

        var windows: [SpeechRuntimeProgressiveWindow] = []
        for range in ranges {
            var start = range.start
            while start < range.end {
                let end = min(range.end, start + effectiveWindowDuration)
                windows.append(window(start: start, end: end, sequence: windows.count + 1))
                start = end
            }
        }
        return windows
    }

    private static func rawSpeechRangeWindowCount(
        _ ranges: [SpeechRuntimeTimeRange],
        effectiveWindowDuration: TimeInterval
    ) -> Int {
        ranges.reduce(0) { count, range in
            let duration = max(0, range.end - range.start)
            return duration > 0
                ? count + Int(ceil(duration / max(1, effectiveWindowDuration)))
                : count
        }
    }

    private static func pathologicalRawWindowLimit(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval
    ) -> Int {
        max(24, Int(ceil(duration / max(1, effectiveWindowDuration))) * 4)
    }

    private static func packedRawSpeechRangeWindows(
        _ ranges: [SpeechRuntimeTimeRange],
        effectiveWindowDuration: TimeInterval
    ) -> [SpeechRuntimeProgressiveWindow] {
        var packed: [SpeechRuntimeTimeRange] = []
        var currentStart: TimeInterval?
        var currentEnd: TimeInterval?

        func flush() {
            if let start = currentStart, let end = currentEnd, end > start {
                packed.append(SpeechRuntimeTimeRange(start: start, end: end))
            }
            currentStart = nil
            currentEnd = nil
        }

        for range in ranges {
            var start = range.start
            while start < range.end {
                let end = min(range.end, start + effectiveWindowDuration)
                if let currentStart, end - currentStart <= effectiveWindowDuration {
                    currentEnd = max(currentEnd ?? end, end)
                } else {
                    flush()
                    currentStart = start
                    currentEnd = end
                }
                start = end
            }
        }
        flush()
        return packed.enumerated().map { index, range in
            SpeechRuntimeProgressiveWindow(id: UUID(), timeRange: range, sequence: index + 1)
        }
    }

    private static func mergeSpeechRanges(
        _ ranges: [SpeechRuntimeTimeRange],
        gapTolerance: TimeInterval
    ) -> [SpeechRuntimeTimeRange] {
        var merged: [SpeechRuntimeTimeRange] = []
        for range in ranges.sorted(by: rangeOrder) {
            guard range.end > range.start else { continue }
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start - last.end <= gapTolerance {
                merged[merged.count - 1] = SpeechRuntimeTimeRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private static func expandedSpeechRange(
        _ range: SpeechRuntimeTimeRange,
        duration: TimeInterval,
        minimumDuration: TimeInterval
    ) -> SpeechRuntimeTimeRange {
        let targetDuration = min(duration, max(0, minimumDuration))
        guard targetDuration > 0 else { return range }
        var start = max(0, min(duration, range.start))
        var end = max(start, min(duration, range.end))
        guard end - start < targetDuration else {
            return SpeechRuntimeTimeRange(start: start, end: end)
        }
        let halfDeficit = (targetDuration - (end - start)) / 2
        start = max(0, start - halfDeficit)
        end = min(duration, end + halfDeficit)
        let remaining = targetDuration - (end - start)
        if remaining > 0 {
            if start <= 0 { end = min(duration, end + remaining) }
            else if end >= duration { start = max(0, start - remaining) }
        }
        return SpeechRuntimeTimeRange(start: start, end: end)
    }

    private static func effectiveWindowDuration(
        strategy: SpeechRuntimeWindowStrategyID,
        duration: TimeInterval,
        requestedWindowDuration: TimeInterval,
        performanceProfile: SpeechRuntimePerformanceProfile
    ) -> TimeInterval {
        guard duration > 0 else { return 0 }
        switch strategy {
        case .wholeFile: return duration
        case .window180Seconds: return min(duration, 180)
        case .window600Seconds: return min(duration, 600)
        case .adaptiveWindow, .aggregatedContextWindow:
            let requested = min(duration, max(1, requestedWindowDuration))
            if duration > requested {
                return min(requested, adaptiveLongFormWindowDuration(for: performanceProfile.deviceTier))
            }
            return min(
                duration,
                min(max(1, requestedWindowDuration), adaptiveLiveDraftWindowDuration(for: performanceProfile.deviceTier))
            )
        }
    }

    private static func adaptiveLongFormWindowDuration(
        for tier: SpeechRuntimePerformanceTier
    ) -> TimeInterval {
        switch tier {
        case .high: 180
        case .medium: 120
        case .low: 60
        }
    }

    private static func adaptiveLiveDraftWindowDuration(
        for tier: SpeechRuntimePerformanceTier
    ) -> TimeInterval {
        switch tier {
        case .high: 30
        case .medium: 45
        case .low: 60
        }
    }

    private static func firstStableWindowDuration(
        strategy: SpeechRuntimeWindowStrategyID,
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        performanceProfile: SpeechRuntimePerformanceProfile
    ) -> TimeInterval? {
        guard duration > 0, strategy != .wholeFile else { return nil }
        let first = max(1, performanceProfile.firstStableWindowDuration)
        return first < effectiveWindowDuration ? min(duration, first) : nil
    }

    private static func window(
        start: TimeInterval,
        end: TimeInterval,
        sequence: Int
    ) -> SpeechRuntimeProgressiveWindow {
        SpeechRuntimeProgressiveWindow(
            id: UUID(),
            timeRange: SpeechRuntimeTimeRange(start: start, end: end),
            sequence: sequence
        )
    }

    private static func cutPartitions(
        duration: TimeInterval,
        cutBoundaryTimes: [TimeInterval],
        minimumPartitionDuration: TimeInterval = 1.5
    ) -> [SpeechRuntimeTimeRange] {
        guard duration > 0, !cutBoundaryTimes.isEmpty else {
            return duration > 0 ? [SpeechRuntimeTimeRange(start: 0, end: duration)] : []
        }
        var sortedCuts: [TimeInterval] = []
        for raw in cutBoundaryTimes where raw.isFinite && raw > 0.15 && raw < duration - 0.15 {
            if let last = sortedCuts.last, abs(raw - last) < 0.05 { continue }
            sortedCuts.append(raw)
        }
        sortedCuts.sort()
        // Deduplicate after sorting too.
        var deduped: [TimeInterval] = []
        for cut in sortedCuts {
            if let last = deduped.last, abs(cut - last) < 0.05 { continue }
            deduped.append(cut)
        }
        guard !deduped.isEmpty else {
            return [SpeechRuntimeTimeRange(start: 0, end: duration)]
        }
        var intervals: [SpeechRuntimeTimeRange] = []
        var cursor: TimeInterval = 0
        for cut in deduped {
            intervals.append(SpeechRuntimeTimeRange(start: cursor, end: cut))
            cursor = cut
        }
        intervals.append(SpeechRuntimeTimeRange(start: cursor, end: duration))
        // Merge ultra-short (< minimumPartitionDuration) flash cuts into their shorter neighbor
        // so Whisper never receives a starved slice; word-level cut splitting handles them later.
        while intervals.count > 1,
              let shortIndex = intervals.firstIndex(where: { $0.duration < minimumPartitionDuration }) {
            let mergeWithPrevious: Bool
            if shortIndex == 0 {
                mergeWithPrevious = false
            } else if shortIndex == intervals.count - 1 {
                mergeWithPrevious = true
            } else {
                mergeWithPrevious = intervals[shortIndex - 1].duration <= intervals[shortIndex + 1].duration
            }
            if mergeWithPrevious {
                let prev = intervals[shortIndex - 1]
                intervals[shortIndex - 1] = SpeechRuntimeTimeRange(start: prev.start, end: intervals[shortIndex].end)
                intervals.remove(at: shortIndex)
            } else {
                let next = intervals[shortIndex + 1]
                intervals[shortIndex + 1] = SpeechRuntimeTimeRange(start: intervals[shortIndex].start, end: next.end)
                intervals.remove(at: shortIndex)
            }
        }
        return intervals
    }

    private static func rangeOrder(
        _ lhs: SpeechRuntimeTimeRange,
        _ rhs: SpeechRuntimeTimeRange
    ) -> Bool {
        lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
    }
}
