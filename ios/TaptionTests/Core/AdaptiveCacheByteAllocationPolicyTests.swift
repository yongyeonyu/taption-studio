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

        let oversizeDiagnostics = await memoizer.store(
            WaveformPeakResult(
                waveform: Array(repeating: 1, count: 100),
                duration: 1
            ),
            for: "oversize"
        )
        let oversized = await memoizer.result(for: "oversize")
        #expect(oversized == nil)
        #expect(!oversizeDiagnostics.memoryResultStored)
        let emptyDiagnostics = await memoizer.store(
            WaveformPeakResult(waveform: [], duration: 1),
            for: "empty"
        )
        #expect(!emptyDiagnostics.memoryResultStored)
        snapshot = await memoizer.cacheSnapshotForTesting()
        #expect(snapshot.residentBytes <= 200)
    }

    @Test func waveformPeakOwnerRejectsCompletionAfterItsWaiterWasCancelled() async {
        let memoizer = WaveformAsyncPeakMemoizer {
            1_024
        }
        let gate = WaveformMemoizerTestGate()
        let sharedTask = await memoizer.extractionTask(for: "stale") {
            await gate.wait()
            return WaveformPeakResult(
                waveform: [0.25, 0.75],
                duration: 1
            )
        }
        while await gate.waiterCount() < 1 {
            await Task.yield()
        }
        await memoizer.cancelWaiter(for: sharedTask)
        await gate.resume()
        _ = await sharedTask.task.value
        let stored = await memoizer.result(for: "stale")
        let inFlightCount = await memoizer.inFlightWaiterCountForTesting()

        #expect(inFlightCount == 0)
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

private actor WaveformMemoizerTestGate {
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private var isReleased = false

    func wait() async {
        guard !isReleased else { return }
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func resume() {
        guard !isReleased else { return }
        isReleased = true
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume() }
    }

    func waiterCount() -> Int {
        continuations.count
    }
}
