import Foundation

/// Immutable frame-domain interval index for `O(log n + k)` overlap and point
/// queries. It is safe to build from a snapshot and share across actors.
public struct TimelineIntervalIndex<ID: Hashable & Sendable>: Sendable {
    public struct Interval: Equatable, Sendable {
        public let id: ID
        public let start: Int
        public let end: Int

        public init(id: ID, start: Int, end: Int) {
            self.id = id
            self.start = min(start, end)
            self.end = max(start, end)
        }
    }

    private let sorted: [Interval]
    private let maxEndPrefix: [Int]

    public init(_ intervals: [Interval]) {
        let ordered = intervals.sorted { lhs, rhs in
            lhs.start != rhs.start ? lhs.start < rhs.start : lhs.end < rhs.end
        }
        sorted = ordered
        var prefix: [Int] = []
        prefix.reserveCapacity(ordered.count)
        var running = Int.min
        for interval in ordered {
            running = max(running, interval.end)
            prefix.append(running)
        }
        maxEndPrefix = prefix
    }

    public init(_ triples: [(id: ID, start: Int, end: Int)]) {
        self.init(triples.map { Interval(id: $0.id, start: $0.start, end: $0.end) })
    }

    public var isEmpty: Bool { sorted.isEmpty }
    public var count: Int { sorted.count }

    public func overlapping(_ range: ClosedRange<Int>) -> [Interval] {
        guard !sorted.isEmpty else { return [] }
        let lower = range.lowerBound
        let upper = range.upperBound
        let startBoundary = firstIndexWithStartGreater(than: upper) - 1
        guard startBoundary >= 0 else { return [] }

        var result: [Interval] = []
        var index = startBoundary
        while index >= 0 {
            if maxEndPrefix[index] < lower { break }
            if sorted[index].end >= lower {
                result.append(sorted[index])
            }
            index -= 1
        }
        return result.reversed()
    }

    public func containing(_ frame: Int) -> [Interval] {
        overlapping(frame...frame)
    }

    public func first(containing frame: Int) -> Interval? {
        guard !sorted.isEmpty else { return nil }
        var index = firstIndexWithStartGreater(than: frame) - 1
        while index >= 0 {
            if maxEndPrefix[index] < frame { break }
            if sorted[index].end >= frame {
                return sorted[index]
            }
            index -= 1
        }
        return nil
    }

    private func firstIndexWithStartGreater(than value: Int) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = low + (high - low) / 2
            if sorted[middle].start <= value {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}
