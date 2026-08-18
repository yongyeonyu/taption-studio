import Foundation
import TaptionCoreEngine

/// App-facing value seam for the package-owned interval index. Package types do
/// not leak into UI callers, so only this engine adapter imports the module.
nonisolated struct TimelineIntervalIndex<ID: Hashable & Sendable>: Sendable {
    nonisolated struct Interval: Equatable, Sendable {
        let id: ID
        let start: Int
        let end: Int

        init(id: ID, start: Int, end: Int) {
            self.id = id
            self.start = min(start, end)
            self.end = max(start, end)
        }

        fileprivate init(
            _ packageValue: TaptionCoreEngine.TimelineIntervalIndex<ID>.Interval
        ) {
            id = packageValue.id
            start = packageValue.start
            end = packageValue.end
        }

        fileprivate var packageValue:
            TaptionCoreEngine.TimelineIntervalIndex<ID>.Interval {
            .init(id: id, start: start, end: end)
        }
    }

    private let packageIndex: TaptionCoreEngine.TimelineIntervalIndex<ID>

    init(_ intervals: [Interval]) {
        packageIndex = TaptionCoreEngine.TimelineIntervalIndex(
            intervals.map(\.packageValue)
        )
    }

    init(_ triples: [(id: ID, start: Int, end: Int)]) {
        packageIndex = TaptionCoreEngine.TimelineIntervalIndex(triples)
    }

    var isEmpty: Bool { packageIndex.isEmpty }
    var count: Int { packageIndex.count }
    static var empty: Self { Self([Interval]()) }

    func candidateIndexRange(
        overlapping range: ClosedRange<Int>
    ) -> ClosedRange<Int>? {
        packageIndex.candidateIndexRange(overlapping: range)
    }

    func interval(atSortedIndex index: Int) -> Interval? {
        packageIndex.interval(atSortedIndex: index).map(Interval.init)
    }

    func overlapping(_ range: ClosedRange<Int>) -> [Interval] {
        packageIndex.overlapping(range).map(Interval.init)
    }

    func containing(_ frame: Int) -> [Interval] {
        packageIndex.containing(frame).map(Interval.init)
    }

    func first(containing frame: Int) -> Interval? {
        packageIndex.first(containing: frame).map(Interval.init)
    }
}
