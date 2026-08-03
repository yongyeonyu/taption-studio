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
        let index = Index([] as [Index.Interval])
        #expect(index.isEmpty)
        #expect(index.count == 0)
        #expect(index.overlapping(0...100).isEmpty)
    }
}
