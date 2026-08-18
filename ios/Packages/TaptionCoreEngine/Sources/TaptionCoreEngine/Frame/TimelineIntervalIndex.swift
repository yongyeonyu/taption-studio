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
    public static var empty: Self { Self([Interval]()) }

    /// Returns the contiguous sorted-index window that can overlap the range
    /// without materializing an interval array.
    ///
    /// The window may contain false positives when an earlier long interval
    /// raises the prefix maximum across later short intervals. Callers that
    /// project retained UI nodes should still test the returned interval's
    /// exact bounds. The operation itself is O(log n) and allocation-free.
    public func candidateIndexRange(
        overlapping range: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        guard !sorted.isEmpty else { return nil }
        let endIndex = firstIndexWithStartGreater(than: range.upperBound) - 1
        guard endIndex >= 0 else { return nil }
        let startIndex = firstIndexWithMaximumEndAtLeast(range.lowerBound)
        guard startIndex <= endIndex else { return nil }
        return startIndex...endIndex
    }

    /// Reads one interval from the immutable sorted storage without allocating.
    public func interval(atSortedIndex index: Int) -> Interval? {
        guard sorted.indices.contains(index) else { return nil }
        return sorted[index]
    }

    public func overlapping(_ range: ClosedRange<Int>) -> [Interval] {
        guard let candidateRange = candidateIndexRange(overlapping: range) else {
            return []
        }
        var result: [Interval] = []
        result.reserveCapacity(candidateRange.count)
        for index in candidateRange {
            if sorted[index].end >= range.lowerBound {
                result.append(sorted[index])
            }
        }
        return result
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

    private func firstIndexWithMaximumEndAtLeast(_ value: Int) -> Int {
        var low = 0
        var high = maxEndPrefix.count
        while low < high {
            let middle = low + (high - low) / 2
            if maxEndPrefix[middle] < value {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }
}
