import CoreMedia
import Foundation
import Testing
@testable import Taption

/// `SmartCutSampleTable.presentedCount` answers "how many frames are shown in
/// this window" from a sorted copy of the presentation times, because the table
/// itself is in DECODE order and cannot be searched. The index is only
/// trustworthy if it agrees with the scan it replaced on every window the
/// planner can ask for, so that is what these tests pin — including a decode
/// order that is deliberately not sorted, which is the case the index exists for.
@Suite struct SmartCutSampleTableCountTests {
    /// 30 fps source whose decode order is not presentation order: 0, 3, 1, 2, 6,
    /// 4, 5, 9, 7, 8. Sorted it is 0…9, so a window count is easy to check by hand.
    private static func decodeOrderedTable() -> SmartCutSampleTable {
        let decodeOrder = [0, 3, 1, 2, 6, 4, 5, 9, 7, 8]
        var table = SmartCutSampleTable()
        table.presentationTimes = decodeOrder.map { CMTime(value: Int64($0), timescale: 30) }
        table.decodeTimes = table.presentationTimes
        table.isSync = decodeOrder.map { _ in true }
        table.sortedPresentationTimes = table.presentationTimes.sorted { CMTimeCompare($0, $1) < 0 }
        return table
    }

    /// The definition the index replaced, kept here as the oracle.
    private static func scan(_ table: SmartCutSampleTable, _ lower: CMTime, _ upper: CMTime) -> Int {
        table.presentationTimes.reduce(0) { $0 + ($1 >= lower && $1 < upper ? 1 : 0) }
    }

    @Test func theIndexAgreesWithTheScanOnADecodeOrderedTable() {
        let table = Self.decodeOrderedTable()
        #expect(
            table.presentationTimes != table.sortedPresentationTimes,
            "the fixture is pointless if it is already sorted"
        )
        for lowerTicks in -4...20 {
            for upperTicks in (lowerTicks + 1)...24 {
                let lower = CMTime(value: Int64(lowerTicks), timescale: 30)
                let upper = CMTime(value: Int64(upperTicks), timescale: 30)
                #expect(
                    table.presentedCount(from: lower, to: upper) == Self.scan(table, lower, upper),
                    "window [\(lowerTicks)/30, \(upperTicks)/30)"
                )
            }
        }
    }

    @Test func anUnbuiltOrMismatchedIndexFallsBackToTheScan() {
        var table = Self.decodeOrderedTable()
        let lower = CMTime.zero
        let upper = CMTime(value: 4, timescale: 30)

        table.sortedPresentationTimes = []
        #expect(table.presentedCount(from: lower, to: upper) == 4, "0, 1, 2, 3 are inside")

        // A stale or half-filled index must not answer from the wrong list.
        table.sortedPresentationTimes = [CMTime(value: 0, timescale: 30)]
        #expect(table.presentedCount(from: lower, to: upper) == 4)
    }

    @Test func infiniteBoundsCountToTheEnds() {
        let table = Self.decodeOrderedTable()
        #expect(table.presentedCount(from: CMTime(value: 4, timescale: 30), to: .positiveInfinity) == 6)
        #expect(table.presentedCount(from: .negativeInfinity, to: .positiveInfinity) == 10)
        #expect(table.presentedCount(from: .zero, to: .negativeInfinity) == 0)
    }

    @Test func anEmptyTableCountsNothing() {
        let table = SmartCutSampleTable()
        #expect(table.presentedCount(from: .zero, to: .positiveInfinity) == 0)
        #expect(table.presentedCount(from: .negativeInfinity, to: .zero) == 0)
    }
}
