import Testing
@testable import Taption

@Suite struct TimelineIntervalIndexTests {

    private typealias Index = TimelineIntervalIndex<Int>
    private typealias Interval = Index.Interval

    private func ids(_ intervals: [Interval]) -> [Int] {
        intervals.map(\.id)
    }

    @Test func emptyIndexReturnsNothing() {
        let index = Index([] as [Interval])
        #expect(index.isEmpty)
        #expect(index.count == 0)
        #expect(index.overlapping(0...100).isEmpty)
        #expect(index.containing(5).isEmpty)
        #expect(index.first(containing: 5) == nil)
    }

    @Test func reversedInputIsNormalizedToStartEnd() {
        let index = Index([Interval(id: 1, start: 90, end: 10)])
        let hit = index.containing(50)
        #expect(ids(hit) == [1])
        #expect(index.overlapping(0...50).isEmpty == false) // 10...90 overlaps 0...50
    }

    @Test func reversedInputBoundsAreCorrect() {
        let index = Index([Interval(id: 1, start: 90, end: 10)]) // normalized to 10...90
        #expect(index.overlapping(0...5).isEmpty)       // below start
        #expect(ids(index.overlapping(0...10)) == [1])  // touches start
        #expect(ids(index.overlapping(90...200)) == [1]) // touches end
        #expect(index.overlapping(91...200).isEmpty)     // above end
    }

    @Test func containingRespectsInclusiveBounds() {
        let index = Index([(id: 7, start: 10, end: 20)])
        #expect(index.containing(9).isEmpty)
        #expect(ids(index.containing(10)) == [7]) // inclusive start
        #expect(ids(index.containing(15)) == [7])
        #expect(ids(index.containing(20)) == [7]) // inclusive end
        #expect(index.containing(21).isEmpty)
    }

    @Test func overlappingReturnsAscendingByStart() {
        let index = Index([
            (id: 3, start: 30, end: 40),
            (id: 1, start: 0, end: 12),
            (id: 2, start: 10, end: 25),
        ])
        // window 8...35 overlaps all three; result must be ascending by start.
        #expect(ids(index.overlapping(8...35)) == [1, 2, 3])
    }

    @Test func overlappingExcludesNonIntersecting() {
        let index = Index([
            (id: 1, start: 0, end: 5),
            (id: 2, start: 100, end: 110),
        ])
        #expect(ids(index.overlapping(6...99)) == []) // gap between the two
        #expect(ids(index.overlapping(5...100)) == [1, 2]) // touches both endpoints
    }

    @Test func firstContainingReturnsLatestStartingHit() {
        // Stacked/overlapping intervals all containing frame 50.
        let index = Index([
            (id: 1, start: 0, end: 100),
            (id: 2, start: 40, end: 60),
            (id: 3, start: 48, end: 52),
        ])
        #expect(index.first(containing: 50)?.id == 3) // latest start among hits
        #expect(index.first(containing: 200) == nil)
        #expect(index.first(containing: 0)?.id == 1)
    }

    @Test func denseOverlapAllReported() {
        // 50 intervals all covering the same point.
        let intervals = (0..<50).map { Interval(id: $0, start: $0, end: 1000) }
        let index = Index(intervals)
        let hit = index.containing(500)
        #expect(hit.count == 50)
        #expect(ids(hit) == Array(0..<50)) // ascending by start
    }

    @Test func matchesBruteForceLinearScanAcrossManyQueries() {
        // Deterministic pseudo-random intervals (no Math.random — fixed LCG).
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next(_ bound: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(bound))
        }
        var raw: [Interval] = []
        for i in 0..<200 {
            let a = next(1000)
            let b = next(1000)
            raw.append(Interval(id: i, start: a, end: b))
        }
        let normalized = raw // already normalized in init
        let index = Index(raw)

        func bruteOverlap(_ range: ClosedRange<Int>) -> Set<Int> {
            Set(normalized.filter { $0.start <= range.upperBound && $0.end >= range.lowerBound }.map(\.id))
        }
        func bruteContaining(_ f: Int) -> Set<Int> {
            Set(normalized.filter { $0.start <= f && f <= $0.end }.map(\.id))
        }

        for _ in 0..<300 {
            let a = next(1000)
            let b = next(1000)
            let range = min(a, b)...max(a, b)
            #expect(Set(ids(index.overlapping(range))) == bruteOverlap(range))
            let f = next(1000)
            #expect(Set(ids(index.containing(f))) == bruteContaining(f))
        }
    }
}
