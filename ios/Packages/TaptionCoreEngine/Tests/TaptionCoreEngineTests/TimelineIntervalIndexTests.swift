import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine timeline interval index")
struct TimelineIntervalIndexTests {
    private typealias Index = TimelineIntervalIndex<Int>

    @Test func normalizesBoundsAndReturnsAscendingOverlaps() {
        let index = Index([
            (id: 3, start: 30, end: 40),
            (id: 1, start: 12, end: 0),
            (id: 2, start: 10, end: 25)
        ])

        #expect(index.overlapping(8...35).map(\.id) == [1, 2, 3])
        #expect(index.containing(12).map(\.id) == [1, 2])
    }

    @Test func firstContainingReturnsTheLatestStartingInterval() {
        let index = Index([
            (id: 1, start: 0, end: 100),
            (id: 2, start: 40, end: 60),
            (id: 3, start: 48, end: 52)
        ])

        #expect(index.first(containing: 50)?.id == 3)
        #expect(index.first(containing: 200) == nil)
    }

    @Test func emptyIndexFailsClosed() {
        let index = Index.empty
        #expect(index.isEmpty)
        #expect(index.count == 0)
        #expect(index.overlapping(0...100).isEmpty)
        #expect(index.candidateIndexRange(overlapping: 0...100) == nil)
        #expect(index.interval(atSortedIndex: 0) == nil)
    }

    @Test func candidateWindowIsAllocationFreeAndKeepsAdversarialOverlaps() {
        let index = Index([
            (id: 0, start: 0, end: 1_000),
            (id: 1, start: 10, end: 11),
            (id: 2, start: 20, end: 21),
            (id: 3, start: 30, end: 40),
            (id: 4, start: 50, end: 60)
        ])

        let range = index.candidateIndexRange(overlapping: 35...55)
        #expect(range == 0...4)
        #expect(
            range?.compactMap { index.interval(atSortedIndex: $0) }.map(\.id)
                == [0, 1, 2, 3, 4]
        )
        #expect(index.overlapping(35...55).map(\.id) == [0, 3, 4])
        #expect(index.interval(atSortedIndex: -1) == nil)
        #expect(index.interval(atSortedIndex: index.count) == nil)
    }
}
