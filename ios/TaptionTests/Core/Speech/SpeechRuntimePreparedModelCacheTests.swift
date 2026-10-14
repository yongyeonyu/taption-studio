import Foundation
import Testing
@testable import TaptionSpeechRuntimeKit

struct SpeechRuntimePreparedModelCacheTests {
    private enum Failure: Error { case load }

    private actor Gate {
        private var isOpen = false
        private var continuations: [CheckedContinuation<Void, Never>] = []
        private(set) var loadCount = 0
        private(set) var cancelledLoadCount = 0
        func load(_ value: String) async -> String {
            loadCount += 1
            if !isOpen {
                await withCheckedContinuation { continuations.append($0) }
            }
            if Task.isCancelled { cancelledLoadCount += 1 }
            return value
        }
        func open() {
            isOpen = true
            let pending = continuations
            continuations.removeAll()
            pending.forEach { $0.resume() }
        }
    }

    private func waitForWaiters(_ count: Int, cache: SpeechRuntimePreparedModelCache<String>,
                                key: String = "model") async throws {
        for _ in 0..<500 {
            if await cache.pendingWaiterCount(for: key) == count { return }
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(await cache.pendingWaiterCount(for: key) == count)
    }

    @Test func concurrentPreparationLoadsOnceAndWarmReuseDoesNotReload() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        let gate = Gate()
        let first = Task { try await cache.acquire(key: "model") { await gate.load("loaded") } }
        try await waitForWaiters(1, cache: cache)
        let second = Task { try await cache.acquire(key: "model") { await gate.load("duplicate") } }
        try await waitForWaiters(2, cache: cache)
        await gate.open()
        let results = try await [first.value, second.value]
        #expect(results.map(\.resource) == ["loaded", "loaded"])
        #expect(results.map(\.joinedInFlight) == [false, true])
        #expect(results.allSatisfy { !$0.cacheHit })
        let warm = try await cache.acquire(key: "model") { await gate.load("unnecessary") }
        #expect(warm.cacheHit && !warm.joinedInFlight && warm.resource == "loaded")
        #expect(await gate.loadCount == 1)
    }

    @Test func differentModelPathsNeverSharePreparedResources() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        let firstGate = Gate()
        let secondGate = Gate()
        let first = Task { try await cache.acquire(key: "first") { await firstGate.load("one") } }
        let second = Task { try await cache.acquire(key: "second") { await secondGate.load("two") } }
        try await waitForWaiters(1, cache: cache, key: "first")
        try await waitForWaiters(1, cache: cache, key: "second")
        await firstGate.open()
        await secondGate.open()
        #expect(try await first.value.resource == "one")
        #expect(try await second.value.resource == "two")
    }

    @Test func deletedModelCannotBeRepopulatedByItsOldPendingLoad() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        let gate = Gate()
        let stale = Task { try await cache.acquire(key: "model") { await gate.load("old") } }
        try await waitForWaiters(1, cache: cache)
        #expect(await cache.invalidate(key: "model"))
        let fresh = try await cache.acquire(key: "model") { "replacement" }
        await gate.open()
        await #expect(throws: CancellationError.self) { try await stale.value }
        let cached = try await cache.acquire(key: "model") { "wrong" }
        #expect(fresh.resource == "replacement")
        #expect(cached.cacheHit && cached.resource == "replacement")
    }

    @Test func memoryReleaseInvalidatesBothCachedAndPendingResources() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        _ = try await cache.acquire(key: "cached") { "cached" }
        let gate = Gate()
        let pending = Task { try await cache.acquire(key: "model") { await gate.load("pending") } }
        try await waitForWaiters(1, cache: cache)
        #expect(await cache.invalidate())
        await gate.open()
        await #expect(throws: CancellationError.self) { try await pending.value }
        let replacement = try await cache.acquire(key: "cached") { "fresh" }
        #expect(!replacement.cacheHit && replacement.resource == "fresh")
    }

    @Test func cachedSecondaryCanBeReleasedWithoutCancellingPendingPrimary() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        _ = try await cache.acquire(key: "secondary") { "secondary" }

        let primaryGate = Gate()
        let primary = Task {
            try await cache.acquire(key: "primary") { await primaryGate.load("primary") }
        }
        try await waitForWaiters(1, cache: cache, key: "primary")
        for _ in 0..<500 {
            if await primaryGate.loadCount == 1 { break }
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(await primaryGate.loadCount == 1)

        #expect(await cache.invalidate(key: "secondary"))
        #expect(await cache.pendingWaiterCount(for: "primary") == 1)
        await primaryGate.open()

        let preparedPrimary = try await primary.value
        #expect(preparedPrimary.resource == "primary")
        #expect(!preparedPrimary.cacheHit && !preparedPrimary.joinedInFlight)
        #expect(await primaryGate.cancelledLoadCount == 0)
        let warmPrimary = try await cache.acquire(key: "primary") { "unexpected reload" }
        #expect(warmPrimary.cacheHit && warmPrimary.resource == "primary")
        #expect(await primaryGate.loadCount == 1)
    }

    @Test func failedPreparationCanBeRetried() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        await #expect(throws: Failure.self) {
            try await cache.acquire(key: "model") { throw Failure.load }
        }
        let retry = try await cache.acquire(key: "model") { "retry" }
        #expect(!retry.cacheHit && !retry.joinedInFlight && retry.resource == "retry")
        #expect(await cache.pendingWaiterCount(for: "model") == 0)
    }

    @Test func cancelledWaiterDoesNotCancelTheOtherRecognitionRequest() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        let gate = Gate()
        let cancelled = Task { try await cache.acquire(key: "model") { await gate.load("shared") } }
        try await waitForWaiters(1, cache: cache)
        let remaining = Task { try await cache.acquire(key: "model") { await gate.load("duplicate") } }
        try await waitForWaiters(2, cache: cache)
        cancelled.cancel()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(try await remaining.value.resource == "shared")
        #expect(await gate.loadCount == 1)
    }

    @Test func lastCancelledWaiterCancelsTheUnderlyingPreparation() async throws {
        let cache = SpeechRuntimePreparedModelCache<String>()
        let gate = Gate()
        let request = Task { try await cache.acquire(key: "model") { await gate.load("orphan") } }
        try await waitForWaiters(1, cache: cache)
        for _ in 0..<500 {
            if await gate.loadCount == 1 { break }
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(await gate.loadCount == 1)
        request.cancel()
        try await waitForWaiters(0, cache: cache)
        await gate.open()
        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(await gate.cancelledLoadCount == 1)
        let retry = try await cache.acquire(key: "model") { "new request" }
        #expect(!retry.cacheHit && !retry.joinedInFlight && retry.resource == "new request")
    }
}
