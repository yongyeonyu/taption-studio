import Foundation
import Testing
@testable import Taption

struct AdaptiveCacheByteAllocationPolicyTests {
    @Test func concreteConsumerSharesNeverExceedAppWideBudget() {
        for totalBudget in [0, 1, 9_999, 10_000, 1_000_003, Int.max / 4] {
            let assigned = AdaptiveCacheConsumer.allCases.reduce(0) {
                $0 + AdaptiveCacheByteAllocationPolicy.byteLimit(
                    for: $1,
                    totalBudgetBytes: totalBudget
                )
            }
            #expect(assigned <= max(0, totalBudget))
        }
        #expect(
            AdaptiveCacheConsumer.allCases.reduce(0) {
                $0 + $1.basisPoints
            } == AdaptiveCacheByteAllocationPolicy.totalBasisPoints
        )
    }

    @Test func categorySharesMatchTheirConcreteOwners() {
        let totalBudget = 1_000_000
        for category in AdaptiveCacheCategory.allCases {
            let consumerBytes = AdaptiveCacheConsumer.allCases
                .filter { $0.category == category }
                .reduce(0) {
                    $0 + AdaptiveCacheByteAllocationPolicy.byteLimit(
                        for: $1,
                        totalBudgetBytes: totalBudget
                    )
                }
            #expect(
                consumerBytes == AdaptiveCacheByteAllocationPolicy.byteLimit(
                    for: category,
                    totalBudgetBytes: totalBudget
                )
            )
        }
    }

    @Test func metalLODSelectionKeepsCoarsestEntriesUnderHardCap() {
        let retained = AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
            byteCounts: [800, 400, 200, 100],
            byteLimit: 350
        )
        #expect(retained == [2, 3])
        #expect(retained.reduce(0) { $0 + [800, 400, 200, 100][$1] } <= 350)
        #expect(AdaptiveCacheByteAllocationPolicy.retainedLODIndices(
            byteCounts: [4],
            byteLimit: 0
        ).isEmpty)
    }

    @Test func waveformPeakOwnerEvictsLRUByBytesAndRejectsOversizeEntry() async {
        let memoizer = WaveformAsyncPeakMemoizer {
            200
        }
        _ = await memoizer.store(
            WaveformPeakResult(
                waveform: Array(repeating: 0.5, count: 10),
                duration: 1
            ),
            for: "a"
        )
        let secondStore = await memoizer.store(
            WaveformPeakResult(
                waveform: Array(repeating: 0.5, count: 10),
                duration: 1
            ),
            for: "b"
        )
        #expect(secondStore.memoryEvictedEntryCount == 1)
        #expect(secondStore.memoryEvictedBytes > 0)
        #expect(secondStore.memoryResidentBytes <= 200)

        let evicted = await memoizer.result(for: "a")
        let retained = await memoizer.result(for: "b")
        #expect(evicted == nil)
        #expect(retained != nil)
        var snapshot = await memoizer.cacheSnapshotForTesting()
        #expect(snapshot.entryCount == 1)
        #expect(snapshot.residentBytes <= 200)

        _ = await memoizer.store(
            WaveformPeakResult(
                waveform: Array(repeating: 1, count: 100),
                duration: 1
            ),
            for: "oversize"
        )
        let oversized = await memoizer.result(for: "oversize")
        #expect(oversized == nil)
        snapshot = await memoizer.cacheSnapshotForTesting()
        #expect(snapshot.residentBytes <= 200)
    }

    @Test func waveformPeakOwnerRejectsCompletionAfterItsWaiterWasCancelled() async {
        let memoizer = WaveformAsyncPeakMemoizer {
            1_024
        }
        let sharedTask = await memoizer.extractionTask(for: "stale") {
            WaveformPeakResult(waveform: [0.25, 0.75], duration: 1)
        }
        await memoizer.cancelWaiter(for: sharedTask)

        let diagnostics = await memoizer.storeCompletedResult(
            WaveformPeakResult(waveform: [0.25, 0.75], duration: 1),
            for: sharedTask
        )
        let stored = await memoizer.result(for: "stale")

        #expect(diagnostics.staleResultRejected)
        #expect(diagnostics.inFlightExtractionCount == 0)
        #expect(stored == nil)
    }

    @Test func waveformPeakOwnerReportsAJoinedInFlightExtraction() async {
        let memoizer = WaveformAsyncPeakMemoizer {
            1_024
        }
        let first = await memoizer.extractionTask(for: "joined") {
            WaveformPeakResult(waveform: [0.5], duration: 1)
        }
        let second = await memoizer.extractionTask(for: "joined") {
            WaveformPeakResult(waveform: [1], duration: 1)
        }

        #expect(first.joinedExistingExtraction == false)
        #expect(second.joinedExistingExtraction)
        #expect(second.inFlightExtractionCount == 1)

        await memoizer.cancelWaiter(for: first)
        await memoizer.cancelWaiter(for: second)
    }
}
