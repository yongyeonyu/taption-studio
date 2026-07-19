import CoreMedia
import Foundation

nonisolated struct FrameClockSegmentProjection: Equatable, Sendable {
    let id: UUID
    let sourceOrder: Int
    let segmentIndex: Int
    let lowerBound: Int
    let upperBound: Int
    let segment: SubtitleSegment

    @inline(__always)
    func contains(frame: Int) -> Bool {
        frame >= lowerBound && frame < upperBound
    }
}

enum FrameRoundingMode: Sendable {
    case floor
    case nearest
    case ceil
}

nonisolated struct FrameClockSegmentIndex: Equatable, Sendable {
    nonisolated struct Entry: Equatable, Sendable {
        let id: UUID
        let sourceOrder: Int
        let segmentIndex: Int
        let lowerBound: Int
        let upperBound: Int
        let segment: SubtitleSegment

        @inline(__always)
        func contains(frame: Int) -> Bool {
            frame >= lowerBound && frame < upperBound
        }

        var projection: FrameClockSegmentProjection {
            FrameClockSegmentProjection(
                id: id,
                sourceOrder: sourceOrder,
                segmentIndex: segmentIndex,
                lowerBound: lowerBound,
                upperBound: upperBound,
                segment: segment
            )
        }
    }

    private let entriesByLowerBound: [Entry]
    private let prefixMaxUpperBound: [Int]
    private let firstEntry: Entry?
    private let lastEntry: Entry?
    private let entriesByID: [UUID: Entry]

    init(subtitles: [SubtitleSegment], fps: Double) {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var entries: [Entry] = []
        entries.reserveCapacity(subtitles.count)
        var idMap: [UUID: Entry] = [:]
        idMap.reserveCapacity(subtitles.count)

        for (sourceOrder, segment) in subtitles.enumerated() {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let entry = Entry(
                id: segment.id,
                sourceOrder: sourceOrder,
                segmentIndex: segment.index,
                lowerBound: range.lowerBound,
                upperBound: range.upperBound,
                segment: segment
            )
            entries.append(entry)
            idMap[segment.id] = entry
        }

        var alreadyOrdered = true
        if entries.count > 1 {
            for index in 1..<entries.count where Self.entryOrder(entries[index], entries[index - 1]) {
                alreadyOrdered = false
                break
            }
        }
        entriesByLowerBound = alreadyOrdered ? entries : entries.sorted(by: Self.entryOrder)

        var prefix: [Int] = []
        prefix.reserveCapacity(entriesByLowerBound.count)
        var maxUpper = Int.min
        for entry in entriesByLowerBound {
            maxUpper = max(maxUpper, entry.upperBound)
            prefix.append(maxUpper)
        }
        prefixMaxUpperBound = prefix

        firstEntry = entriesByLowerBound.first

        lastEntry = entries.max(by: Self.latestEndOrder)

        entriesByID = idMap
    }

    /// Sorted-array order: (lowerBound, segmentIndex, sourceOrder). Extracted so
    /// the timing-splice path applies the exact ordering the initializer uses.
    private nonisolated static let entryOrder: (Entry, Entry) -> Bool = { lhs, rhs in
        if lhs.lowerBound != rhs.lowerBound {
            return lhs.lowerBound < rhs.lowerBound
        }
        if lhs.segmentIndex != rhs.segmentIndex {
            return lhs.segmentIndex < rhs.segmentIndex
        }
        return lhs.sourceOrder < rhs.sourceOrder
    }

    /// `lastEntry` order: (upperBound, segmentIndex, sourceOrder). Total over
    /// distinct sourceOrders, so any-order scans pick the same unique maximum.
    private nonisolated static let latestEndOrder: (Entry, Entry) -> Bool = { lhs, rhs in
        if lhs.upperBound != rhs.upperBound {
            return lhs.upperBound < rhs.upperBound
        }
        if lhs.segmentIndex != rhs.segmentIndex {
            return lhs.segmentIndex < rhs.segmentIndex
        }
        return lhs.sourceOrder < rhs.sourceOrder
    }

    /// Running max of entry upper bounds through the given sorted offset — the
    /// timeline-row "cursor" the row builder would hold entering the next row.
    /// Used by the timing splice to rebuild a row neighborhood without walking
    /// the whole document.
    func maxUpperBound(throughSortedOffset offset: Int) -> Int? {
        guard prefixMaxUpperBound.indices.contains(offset) else { return nil }
        return prefixMaxUpperBound[offset]
    }

    /// Splices `newSegments` over the contiguous sorted offsets `range` with
    /// positions and count preserved (the topology-preserving retime splice).
    /// Rebuilds only the touched entries, the prefix-max suffix and the touched
    /// ID-map keys; returns nil when the replacements would violate the
    /// surrounding order invariants so callers fall back to a full rebuild.
    func replacingContiguousEntries(
        atSortedOffsets range: ClosedRange<Int>,
        with newSegments: [SubtitleSegment],
        fps: Double
    ) -> FrameClockSegmentIndex? {
        guard !entriesByLowerBound.isEmpty,
              range.lowerBound >= 0,
              range.upperBound < entriesByLowerBound.count,
              newSegments.count == range.count,
              // Positional sourceOrder is the fresh-build invariant for ordered
              // input; bail to a full rebuild if this cache predates it.
              entriesByLowerBound[range.lowerBound].sourceOrder == range.lowerBound,
              entriesByLowerBound[range.upperBound].sourceOrder == range.upperBound else {
            return nil
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var replacements: [Entry] = []
        replacements.reserveCapacity(newSegments.count)
        for (offsetIndex, segment) in newSegments.enumerated() {
            let position = range.lowerBound + offsetIndex
            let frameRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            replacements.append(
                Entry(
                    id: segment.id,
                    sourceOrder: position,
                    segmentIndex: segment.index,
                    lowerBound: frameRange.lowerBound,
                    upperBound: frameRange.upperBound,
                    segment: segment
                )
            )
        }
        if replacements.count > 1 {
            for index in 1..<replacements.count
            where Self.entryOrder(replacements[index], replacements[index - 1]) {
                return nil
            }
        }
        if range.lowerBound > 0,
           let first = replacements.first,
           Self.entryOrder(first, entriesByLowerBound[range.lowerBound - 1]) {
            return nil
        }
        if range.upperBound < entriesByLowerBound.count - 1,
           let last = replacements.last,
           Self.entryOrder(entriesByLowerBound[range.upperBound + 1], last) {
            return nil
        }

        var sortedEntries = entriesByLowerBound
        var idEntries = entriesByID
        for position in range {
            idEntries.removeValue(forKey: sortedEntries[position].id)
        }
        for (offsetIndex, replacement) in replacements.enumerated() {
            sortedEntries[range.lowerBound + offsetIndex] = replacement
            idEntries[replacement.id] = replacement
        }

        var prefix = prefixMaxUpperBound
        var maxUpper = range.lowerBound > 0 ? prefix[range.lowerBound - 1] : Int.min
        for position in range.lowerBound..<sortedEntries.count {
            maxUpper = max(maxUpper, sortedEntries[position].upperBound)
            prefix[position] = maxUpper
        }

        return FrameClockSegmentIndex(
            entriesByLowerBound: sortedEntries,
            prefixMaxUpperBound: prefix,
            firstEntry: sortedEntries.first,
            lastEntry: sortedEntries.max(by: Self.latestEndOrder),
            entriesByID: idEntries
        )
    }

    /// Count-changing splice (D1 v3): keeps the prefix before `replacingOffsets`
    /// untouched and rebuilds everything from the splice point — the replaced
    /// region from `newSegments` and the tail from `suffixSegments` (whose
    /// positional source orders and gap index fields shift with the count
    /// delta). Returns nil when the boundary order invariant would break.
    func rebuildingTail(
        replacingOffsets: Range<Int>,
        with newSegments: [SubtitleSegment],
        suffixSegments: ArraySlice<SubtitleSegment>,
        fps: Double
    ) -> FrameClockSegmentIndex? {
        guard replacingOffsets.lowerBound >= 0,
              replacingOffsets.upperBound <= entriesByLowerBound.count,
              suffixSegments.count == entriesByLowerBound.count - replacingOffsets.upperBound,
              replacingOffsets.lowerBound == 0
                || entriesByLowerBound[replacingOffsets.lowerBound - 1].sourceOrder
                    == replacingOffsets.lowerBound - 1 else {
            return nil
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let prefixCount = replacingOffsets.lowerBound
        var entries = Array(entriesByLowerBound[0..<prefixCount])
        entries.reserveCapacity(prefixCount + newSegments.count + suffixSegments.count)
        var idEntries = entriesByID
        for position in replacingOffsets {
            idEntries.removeValue(forKey: entriesByLowerBound[position].id)
        }
        for position in (replacingOffsets.upperBound)..<entriesByLowerBound.count {
            idEntries.removeValue(forKey: entriesByLowerBound[position].id)
        }
        for segment in newSegments {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let entry = Entry(
                id: segment.id,
                sourceOrder: entries.count,
                segmentIndex: segment.index,
                lowerBound: range.lowerBound,
                upperBound: range.upperBound,
                segment: segment
            )
            entries.append(entry)
            idEntries[segment.id] = entry
        }
        for segment in suffixSegments {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            let entry = Entry(
                id: segment.id,
                sourceOrder: entries.count,
                segmentIndex: segment.index,
                lowerBound: range.lowerBound,
                upperBound: range.upperBound,
                segment: segment
            )
            entries.append(entry)
            idEntries[segment.id] = entry
        }
        // The rebuilt region must join the preserved prefix in order and be
        // internally ordered, or the sorted-array invariant breaks.
        if entries.count > 1 {
            let checkStart = max(1, prefixCount)
            for position in checkStart..<entries.count
            where Self.entryOrder(entries[position], entries[position - 1]) {
                return nil
            }
        }
        var prefix = Array(prefixMaxUpperBound[0..<prefixCount])
        prefix.reserveCapacity(entries.count)
        var maxUpper = prefixCount > 0 ? prefix[prefixCount - 1] : Int.min
        for position in prefixCount..<entries.count {
            maxUpper = max(maxUpper, entries[position].upperBound)
            prefix.append(maxUpper)
        }
        return FrameClockSegmentIndex(
            entriesByLowerBound: entries,
            prefixMaxUpperBound: prefix,
            firstEntry: entries.first,
            lastEntry: entries.max(by: Self.latestEndOrder),
            entriesByID: idEntries
        )
    }

    private init(
        entriesByLowerBound: [Entry],
        prefixMaxUpperBound: [Int],
        firstEntry: Entry?,
        lastEntry: Entry?,
        entriesByID: [UUID: Entry]
    ) {
        self.entriesByLowerBound = entriesByLowerBound
        self.prefixMaxUpperBound = prefixMaxUpperBound
        self.firstEntry = firstEntry
        self.lastEntry = lastEntry
        self.entriesByID = entriesByID
    }

    func replacingText(segmentID: UUID, with text: String) -> FrameClockSegmentIndex? {
        guard let previous = entriesByID[segmentID] else { return nil }
        let replacementSegment = previous.segment.updatingText(text)
        let replacement = Entry(
            id: previous.id,
            sourceOrder: previous.sourceOrder,
            segmentIndex: previous.segmentIndex,
            lowerBound: previous.lowerBound,
            upperBound: previous.upperBound,
            segment: replacementSegment
        )
        guard let sortedOffset = entriesByLowerBound.firstIndex(where: { $0.id == segmentID }) else {
            return nil
        }
        var sortedEntries = entriesByLowerBound
        sortedEntries[sortedOffset] = replacement
        var idEntries = entriesByID
        idEntries[segmentID] = replacement
        return FrameClockSegmentIndex(
            entriesByLowerBound: sortedEntries,
            prefixMaxUpperBound: prefixMaxUpperBound,
            firstEntry: firstEntry?.id == segmentID ? replacement : firstEntry,
            lastEntry: lastEntry?.id == segmentID ? replacement : lastEntry,
            entriesByID: idEntries
        )
    }

    var isEmpty: Bool {
        entriesByLowerBound.isEmpty
    }

    var segmentCount: Int {
        entriesByLowerBound.count
    }

    func activeSegmentID(currentFrame: Int) -> UUID? {
        activeEntry(currentFrame: currentFrame)?.id
    }

    func activeSegmentProjection(currentFrame: Int) -> FrameClockSegmentProjection? {
        activeEntry(currentFrame: currentFrame)?.projection
    }

    func segment(id: UUID) -> SubtitleSegment? {
        entriesByID[id]?.segment
    }

    func contains(id: UUID) -> Bool {
        entriesByID[id] != nil
    }

    private func activeEntry(currentFrame: Int) -> Entry? {
        guard !entriesByLowerBound.isEmpty else {
            return nil
        }

        let normalizedCurrentFrame = max(0, currentFrame)
        if let firstEntry, normalizedCurrentFrame < firstEntry.lowerBound {
            return nil
        }
        if let lastEntry, normalizedCurrentFrame >= lastEntry.upperBound {
            return lastEntry
        }

        var index = upperBound(forLowerBound: normalizedCurrentFrame) - 1
        var best: Entry?
        while index >= 0 {
            if prefixMaxUpperBound[index] <= normalizedCurrentFrame {
                break
            }
            let entry = entriesByLowerBound[index]
            if entry.contains(frame: normalizedCurrentFrame),
               best == nil || entry.sourceOrder < best!.sourceOrder {
                best = entry
            }
            index -= 1
        }
        return best
    }

    private func upperBound(forLowerBound frame: Int) -> Int {
        var low = 0
        var high = entriesByLowerBound.count
        while low < high {
            let mid = (low + high) >> 1
            if entriesByLowerBound[mid].lowerBound <= frame {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}

enum FrameClockSync {
    private struct FrameTimebase: Sendable {
        let frameDurationValue: Int64
        let timescale: CMTimeScale
    }

    nonisolated static let defaultFPS = 30.0

    nonisolated static func normalizeFPS(_ value: Double) -> Double {
        guard value.isFinite, value > 0 else {
            return defaultFPS
        }
        return min(max(value, 1), 240)
    }

    nonisolated static func frame(for time: TimeInterval, fps: Double, mode: FrameRoundingMode = .nearest) -> Int {
        let safeTime = max(0, time.isFinite ? time : 0)
        let frameValue = safeTime * normalizeFPS(fps)
        switch mode {
        case .floor:
            return max(0, Int((frameValue + 0.000001).rounded(.down)))
        case .nearest:
            return max(0, Int((frameValue + 0.5).rounded(.down)))
        case .ceil:
            return max(0, Int((frameValue - 0.000001).rounded(.up)))
        }
    }

    nonisolated static func time(for frame: Int, fps: Double) -> TimeInterval {
        Double(max(frame, 0)) / normalizeFPS(fps)
    }

    nonisolated static func cmTime(for frame: Int, fps: Double) -> CMTime {
        let timebase = frameTimebase(for: fps)
        return CMTime(
            value: CMTimeValue(max(frame, 0)) * CMTimeValue(timebase.frameDurationValue),
            timescale: timebase.timescale
        )
    }

    nonisolated static func frameCount(duration: TimeInterval, fps: Double) -> Int {
        let safeDuration = max(0, duration.isFinite ? duration : 0)
        return max(0, Int((safeDuration * normalizeFPS(fps)).rounded()))
    }

    nonisolated static func clampedFrame(_ frame: Int, totalFrames: Int) -> Int {
        guard totalFrames > 0 else {
            return max(0, frame)
        }
        return max(0, min(frame, totalFrames))
    }

    nonisolated static func snappedTime(_ time: TimeInterval, fps: Double) -> TimeInterval {
        self.time(for: frame(for: time, fps: fps), fps: fps)
    }

    nonisolated static func segmentFrameRange(for segment: SubtitleSegment, fps: Double) -> ClosedRange<Int> {
        let startFrame = frame(for: segment.start, fps: fps, mode: .nearest)
        let endFrame = max(startFrame + 1, frame(for: segment.end, fps: fps, mode: .nearest))
        return startFrame...endFrame
    }

    nonisolated static func maxUpperFrame(
        for subtitles: [SubtitleSegment],
        fps: Double
    ) -> Int {
        var maxUpperFrame = 0
        for subtitle in subtitles {
            let segmentRange = segmentFrameRange(for: subtitle, fps: fps)
            if segmentRange.upperBound > maxUpperFrame {
                maxUpperFrame = segmentRange.upperBound
            }
        }
        return maxUpperFrame
    }

    nonisolated static func activeSegmentID(in subtitles: [SubtitleSegment], currentFrame: Int, fps: Double) -> UUID? {
        FrameClockSegmentIndex(subtitles: subtitles, fps: fps)
            .activeSegmentID(currentFrame: currentFrame)
    }

    static func clockText(frame: Int, fps: Double) -> String {
        time(for: frame, fps: fps).frameClockText
    }

    private nonisolated static func frameTimebase(for fps: Double) -> FrameTimebase {
        let normalized = normalizeFPS(fps)
        if abs(normalized - 23.976) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 24_000)
        }
        if abs(normalized - 29.97) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 30_000)
        }
        if abs(normalized - 47.952) < 0.03 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 48_000)
        }
        if abs(normalized - 59.94) < 0.02 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 60_000)
        }
        if abs(normalized - 119.88) < 0.03 {
            return FrameTimebase(frameDurationValue: 1001, timescale: 120_000)
        }
        return FrameTimebase(
            frameDurationValue: 1000,
            timescale: CMTimeScale(max(1, Int32((normalized * 1000).rounded())))
        )
    }
}

private extension TimeInterval {
    var frameClockText: String {
        let totalSeconds = max(Int(self.rounded(.down)), 0)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
