import Foundation

/// Pure O(log n) frame-domain interval index for timeline overlap (range) and
/// point (stabbing) queries.
///
/// Replaces the O(n) linear scans an editor otherwise runs on every scroll tick
/// ("which clips/subtitles are visible in window [t0,t1]?") and on every tap /
/// playhead move ("which segment(s) contain frame f?"). Those per-eval scans are
/// exactly the kind of repeated hot-path work the reactive-body re-eval audit
/// flagged; an index makes them logarithmic.
///
/// Design follows the perf-technique research (L3 → L1): a sorted-by-start array
/// with a prefix-max of end frames. For per-track, low-overlap timelines (the
/// common subtitle/clip case) this beats an interval *tree* on cache locality and
/// code simplicity while still giving `O(log n + k)` overlap queries via the
/// prefix-max early-out. It is a `nonisolated`, immutable, side-effect-free value
/// built once from a snapshot of the timeline model, so a background prefetcher or
/// the main-actor hit-test can both read it without synchronization.
nonisolated struct TimelineIntervalIndex<ID: Hashable & Sendable>: Sendable {

    /// A single inclusive `[start, end]` frame interval tagged with its model id.
    nonisolated struct Interval: Equatable, Sendable {
        let id: ID
        let start: Int
        let end: Int

        init(id: ID, start: Int, end: Int) {
            self.id = id
            // Tolerate reversed input so callers never build an invalid interval.
            self.start = min(start, end)
            self.end = max(start, end)
        }
    }

    /// Intervals sorted by `start` (ties broken by `end`).
    private let sorted: [Interval]
    /// `maxEndPrefix[i]` = max `end` over `sorted[0...i]`. Non-decreasing, so once
    /// it drops below a query's lower bound while scanning leftward, no earlier
    /// interval can qualify — the early-out that keeps overlap queries near
    /// `O(log n + k)` instead of `O(n)`.
    private let maxEndPrefix: [Int]

    init(_ intervals: [Interval]) {
        let ordered = intervals.sorted { lhs, rhs in
            lhs.start != rhs.start ? lhs.start < rhs.start : lhs.end < rhs.end
        }
        self.sorted = ordered
        var prefix = [Int]()
        prefix.reserveCapacity(ordered.count)
        var running = Int.min
        for interval in ordered {
            running = max(running, interval.end)
            prefix.append(running)
        }
        self.maxEndPrefix = prefix
    }

    /// Convenience: build directly from `(id, start, end)` triples.
    init(_ triples: [(id: ID, start: Int, end: Int)]) {
        self.init(triples.map { Interval(id: $0.id, start: $0.start, end: $0.end) })
    }

    var isEmpty: Bool { sorted.isEmpty }
    var count: Int { sorted.count }

    /// Every interval overlapping the inclusive frame range `lower...upper`.
    /// Overlap ⇔ `interval.start <= upper && interval.end >= lower`.
    /// Results are returned in ascending `start` order.
    func overlapping(_ range: ClosedRange<Int>) -> [Interval] {
        guard !sorted.isEmpty else { return [] }
        let lower = range.lowerBound
        let upper = range.upperBound
        // Highest index whose `start <= upper` (all overlap candidates lie in
        // `sorted[0...startBoundary]`).
        let startBoundary = firstIndexWithStartGreater(than: upper) - 1
        guard startBoundary >= 0 else { return [] }

        var result: [Interval] = []
        var i = startBoundary
        while i >= 0 {
            // Prefix-max early-out: nothing in `sorted[0...i]` reaches `lower`.
            if maxEndPrefix[i] < lower { break }
            if sorted[i].end >= lower {
                result.append(sorted[i])
            }
            i -= 1
        }
        return result.reversed()
    }

    /// Every interval containing frame `f` (stabbing query): `start <= f <= end`.
    func containing(_ f: Int) -> [Interval] {
        overlapping(f...f)
    }

    /// The topmost (latest-starting) interval containing `f`, or `nil`. Useful for
    /// a single hit-test where the front-most segment under the tap wins.
    func first(containing f: Int) -> Interval? {
        guard !sorted.isEmpty else { return nil }
        let startBoundary = firstIndexWithStartGreater(than: f) - 1
        var i = startBoundary
        while i >= 0 {
            if maxEndPrefix[i] < f { break }
            if sorted[i].end >= f {
                return sorted[i]
            }
            i -= 1
        }
        return nil
    }

    // MARK: - Private

    /// Smallest index `i` where `sorted[i].start > value` (i.e. `count` if none) —
    /// a standard upper-bound binary search on the sorted `start` keys.
    private func firstIndexWithStartGreater(than value: Int) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let mid = low + (high - low) / 2
            if sorted[mid].start <= value {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}
