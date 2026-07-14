import CoreMedia
import Foundation

nonisolated struct FrameClockSegmentProjection: Equatable, Sendable {
    let id: UUID
    let sourceOrder: Int
    let segmentIndex: Int
    let lowerBound: Int
    let upperBound: Int
    let segment: SubtitleSegment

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

        let entryOrder: (Entry, Entry) -> Bool = { lhs, rhs in
            if lhs.lowerBound != rhs.lowerBound {
                return lhs.lowerBound < rhs.lowerBound
            }
            if lhs.segmentIndex != rhs.segmentIndex {
                return lhs.segmentIndex < rhs.segmentIndex
            }
            return lhs.sourceOrder < rhs.sourceOrder
        }
        var alreadyOrdered = true
        if entries.count > 1 {
            for index in 1..<entries.count where entryOrder(entries[index], entries[index - 1]) {
                alreadyOrdered = false
                break
            }
        }
        entriesByLowerBound = alreadyOrdered ? entries : entries.sorted(by: entryOrder)

        var prefix: [Int] = []
        prefix.reserveCapacity(entriesByLowerBound.count)
        var maxUpper = Int.min
        for entry in entriesByLowerBound {
            maxUpper = max(maxUpper, entry.upperBound)
            prefix.append(maxUpper)
        }
        prefixMaxUpperBound = prefix

        firstEntry = entriesByLowerBound.first

        lastEntry = entries.max { lhs, rhs in
            if lhs.upperBound != rhs.upperBound {
                return lhs.upperBound < rhs.upperBound
            }
            if lhs.segmentIndex != rhs.segmentIndex {
                return lhs.segmentIndex < rhs.segmentIndex
            }
            return lhs.sourceOrder < rhs.sourceOrder
        }

        entriesByID = idMap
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
