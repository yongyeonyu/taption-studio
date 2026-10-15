import AVFoundation
import Foundation
import TaptionFileSupportKit

nonisolated enum WaveformMemoryCacheSheddingPolicy {
    static func removalCount(
        entryCount: Int,
        level: AdaptiveCacheSheddingLevel
    ) -> Int {
        let entryCount = max(0, entryCount)
        switch level {
        case .none:
            return 0
        case .trimHalf:
            return entryCount / 2
        case .purgeAll:
            return entryCount
        }
    }
}

/// End-to-end evidence carried with one peak-cache lookup/extraction. Keeping
/// this value on the load result joins memory residency, queue depth and disk
/// I/O with the existing `waveform_loaded` row without logging from the input
/// callback or adding an unbounded event stream.
nonisolated struct WaveformPeakCacheDiagnostics: Equatable, Sendable {
    var memoryCacheHit = false
    var memoryCacheMiss = false
    var memorySnapshotRecorded = false
    var memoryResidentBytes = 0
    var memoryEntryCount = 0
    var memoryEvictedBytes = 0
    var memoryEvictedEntryCount = 0
    var memoryEvictionElapsedMilliseconds = 0
    var diskCacheHit = false
    var diskCacheMiss = false
    var diskReadBytes = 0
    var diskReadElapsedMilliseconds = 0
    var diskDecodeElapsedMilliseconds = 0
    var diskTouchElapsedMilliseconds = 0
    var diskWriteBytes = 0
    var diskWriteElapsedMilliseconds = 0
    var diskEncodeElapsedMilliseconds = 0
    var diskPruneElapsedMilliseconds = 0
    var diskPrunedFileCount = 0
    var diskPrunedBytes = 0
    var diskFailedOperationCount = 0
    var diskIOFailed = false
    var diskDecodeFailed = false
    var diskWriteRejected = false
    var inFlightExtractionCount = 0
    var joinedExistingExtraction = false
    var staleResultRejected = false
    var persistenceWriteOwner = false
    var memoryResultStored = false
    var diskResultStored = false
    var sharedExtractionID = ""
    var cacheWorkMeasured = false
    var cacheWorkMainThread = false
    var cacheTaskPriorityRawValue = -1

    static let empty = WaveformPeakCacheDiagnostics()

    static func executionSample() -> WaveformPeakCacheDiagnostics {
        var result = WaveformPeakCacheDiagnostics()
        result.cacheWorkMeasured = true
        result.cacheWorkMainThread = Thread.isMainThread
        result.cacheTaskPriorityRawValue = Int(Task.currentPriority.rawValue)
        return result
    }

    func merging(_ other: WaveformPeakCacheDiagnostics) -> Self {
        var result = self
        result.memoryCacheHit = memoryCacheHit || other.memoryCacheHit
        result.memoryCacheMiss = memoryCacheMiss || other.memoryCacheMiss
        if other.memorySnapshotRecorded {
            result.memorySnapshotRecorded = true
            result.memoryResidentBytes = other.memoryResidentBytes
            result.memoryEntryCount = other.memoryEntryCount
        }
        result.memoryEvictedBytes += other.memoryEvictedBytes
        result.memoryEvictedEntryCount += other.memoryEvictedEntryCount
        result.memoryEvictionElapsedMilliseconds +=
            other.memoryEvictionElapsedMilliseconds
        result.diskCacheHit = diskCacheHit || other.diskCacheHit
        result.diskCacheMiss = diskCacheMiss || other.diskCacheMiss
        result.diskReadBytes += other.diskReadBytes
        result.diskReadElapsedMilliseconds += other.diskReadElapsedMilliseconds
        result.diskDecodeElapsedMilliseconds +=
            other.diskDecodeElapsedMilliseconds
        result.diskTouchElapsedMilliseconds +=
            other.diskTouchElapsedMilliseconds
        result.diskWriteBytes += other.diskWriteBytes
        result.diskWriteElapsedMilliseconds += other.diskWriteElapsedMilliseconds
        result.diskEncodeElapsedMilliseconds +=
            other.diskEncodeElapsedMilliseconds
        result.diskPruneElapsedMilliseconds +=
            other.diskPruneElapsedMilliseconds
        result.diskPrunedFileCount += other.diskPrunedFileCount
        result.diskPrunedBytes += other.diskPrunedBytes
        result.diskFailedOperationCount += other.diskFailedOperationCount
        result.diskIOFailed = diskIOFailed || other.diskIOFailed
        result.diskDecodeFailed = diskDecodeFailed
            || other.diskDecodeFailed
        result.diskWriteRejected = diskWriteRejected
            || other.diskWriteRejected
        result.inFlightExtractionCount = max(
            inFlightExtractionCount,
            other.inFlightExtractionCount
        )
        result.joinedExistingExtraction = joinedExistingExtraction
            || other.joinedExistingExtraction
        result.staleResultRejected = staleResultRejected
            || other.staleResultRejected
        result.persistenceWriteOwner = persistenceWriteOwner
            || other.persistenceWriteOwner
        result.memoryResultStored = memoryResultStored
            || other.memoryResultStored
        result.diskResultStored = diskResultStored
            || other.diskResultStored
        if !other.sharedExtractionID.isEmpty {
            result.sharedExtractionID = other.sharedExtractionID
        }
        result.cacheWorkMeasured = cacheWorkMeasured
            || other.cacheWorkMeasured
        result.cacheWorkMainThread = cacheWorkMainThread
            || other.cacheWorkMainThread
        if other.cacheTaskPriorityRawValue >= 0 {
            result.cacheTaskPriorityRawValue = other.cacheTaskPriorityRawValue
        }
        return result
    }

    func automationFields() -> [String: AutomationLogValue] {
        [
            "memory_cache_hit": .bool(memoryCacheHit),
            "memory_cache_miss": .bool(memoryCacheMiss),
            "memory_resident_bytes": .int(memoryResidentBytes),
            "memory_entry_count": .int(memoryEntryCount),
            "memory_evicted_bytes": .int(memoryEvictedBytes),
            "memory_evicted_entry_count": .int(memoryEvictedEntryCount),
            "memory_eviction_elapsed_ms": .int(
                memoryEvictionElapsedMilliseconds
            ),
            "disk_cache_hit": .bool(diskCacheHit),
            "disk_cache_miss": .bool(diskCacheMiss),
            "disk_read_bytes": .int(diskReadBytes),
            "disk_read_elapsed_ms": .int(diskReadElapsedMilliseconds),
            "disk_decode_elapsed_ms": .int(
                diskDecodeElapsedMilliseconds
            ),
            "disk_touch_elapsed_ms": .int(diskTouchElapsedMilliseconds),
            "disk_write_bytes": .int(diskWriteBytes),
            "disk_write_elapsed_ms": .int(diskWriteElapsedMilliseconds),
            "disk_encode_elapsed_ms": .int(
                diskEncodeElapsedMilliseconds
            ),
            "disk_prune_elapsed_ms": .int(diskPruneElapsedMilliseconds),
            "disk_pruned_file_count": .int(diskPrunedFileCount),
            "disk_pruned_bytes": .int(diskPrunedBytes),
            "disk_failed_operation_count": .int(
                diskFailedOperationCount
            ),
            "disk_io_failed": .bool(diskIOFailed),
            "disk_decode_failed": .bool(diskDecodeFailed),
            "disk_write_rejected": .bool(diskWriteRejected),
            "in_flight_extraction_count": .int(inFlightExtractionCount),
            "joined_existing_extraction": .bool(joinedExistingExtraction),
            "stale_result_rejected": .bool(staleResultRejected),
            "persistence_write_owner": .bool(persistenceWriteOwner),
            "memory_result_stored": .bool(memoryResultStored),
            "disk_result_stored": .bool(diskResultStored),
            "completed_result_stored": .bool(
                persistenceWriteOwner
                    && (memoryResultStored || diskResultStored)
            ),
            "shared_extraction_id": .string(sharedExtractionID),
            "cache_work_measured": .bool(cacheWorkMeasured),
            "cache_work_main_thread": .bool(cacheWorkMainThread),
            "cache_task_priority_raw": .int(cacheTaskPriorityRawValue)
        ]
    }
}

/// One ordered, synchronous fan-out per shared extraction. Waiters can join or
/// leave under the lock, while the extractor publishes a stable handler
/// snapshot on its own call stack. No callback can be reordered behind
/// completion by an unstructured task.
private nonisolated final class WaveformSharedProgressFanout: @unchecked Sendable {
    typealias ProgressHandler = WaveformAsyncPeakMemoizer.ProgressHandler
    typealias ProgressFractionHandler =
        WaveformAsyncPeakMemoizer.ProgressFractionHandler

    private let lock = NSLock()
    private var progressHandlers: [UUID: ProgressHandler] = [:]
    private var fractionHandlers: [UUID: ProgressFractionHandler] = [:]

    func register(
        waiterID: UUID,
        progressHandler: ProgressHandler?,
        progressFractionHandler: @escaping ProgressFractionHandler
    ) {
        lock.lock()
        if let progressHandler {
            progressHandlers[waiterID] = progressHandler
        }
        fractionHandlers[waiterID] = progressFractionHandler
        lock.unlock()
    }

    func remove(waiterID: UUID) {
        lock.lock()
        progressHandlers.removeValue(forKey: waiterID)
        fractionHandlers.removeValue(forKey: waiterID)
        lock.unlock()
    }

    func removeAll() {
        lock.lock()
        progressHandlers.removeAll()
        fractionHandlers.removeAll()
        lock.unlock()
    }

    var hasProgressHandlers: Bool {
        lock.lock()
        let result = !progressHandlers.isEmpty
        lock.unlock()
        return result
    }

    func publish(_ waveform: WaveformPeakResult) {
        lock.lock()
        let handlers = Array(progressHandlers.values)
        lock.unlock()
        handlers.forEach { $0(waveform) }
    }

    func publishFraction(_ fraction: Double) {
        lock.lock()
        let handlers = Array(fractionHandlers.values)
        lock.unlock()
        handlers.forEach { $0(fraction) }
    }
}

/// Lock-backed epoch shared by actor-isolated cache state and work that must run
/// outside the actor (mapped disk reads, encoding and staging writes). A purge
/// advances it before clearing state, so work reserved by an older generation
/// can fail closed without waiting to re-enter the actor.
private nonisolated final class WaveformCachePurgeEpoch: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 0

    func snapshot() -> UInt64 {
        lock.lock()
        let result = value
        lock.unlock()
        return result
    }

    @discardableResult
    func advance() -> UInt64 {
        lock.lock()
        value &+= 1
        let result = value
        lock.unlock()
        return result
    }

    func isCurrent(_ candidate: UInt64) -> Bool {
        lock.lock()
        let result = value == candidate
        lock.unlock()
        return result
    }
}

private enum WaveformSharedCompletion: Sendable {
    case completed(
        waveform: WaveformPeakResult,
        diagnostics: WaveformPeakCacheDiagnostics,
        persistenceOwnerWaiterID: UUID?
    )
    case stale(diagnostics: WaveformPeakCacheDiagnostics)
}

/// A single completion relay per extraction. Every waiter installs one
/// continuation; cancelling a waiter resumes only that continuation, and the
/// extraction's one persistence commit resolves the remaining continuations
/// once. This avoids both per-waiter terminal verdicts and a detached
/// `task.value` observer accumulating for every joined request.
private nonisolated final class WaveformSharedCompletionRelay: @unchecked Sendable {
    private enum State {
        case pending
        case resolved(WaveformSharedCompletion)
    }

    private let lock = NSLock()
    private var state = State.pending
    private var continuations: [
        UUID: CheckedContinuation<WaveformSharedCompletion?, Never>
    ] = [:]
    private var activeWaiterIDs: Set<UUID> = []
    private var cancelledWaiterIDs: Set<UUID> = []
    private var persistenceCommitClaimed = false

    func register(waiterID: UUID) {
        lock.lock()
        if case .pending = state {
            activeWaiterIDs.insert(waiterID)
        }
        lock.unlock()
    }

    func value(waiterID: UUID) async -> WaveformSharedCompletion? {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                install(continuation, waiterID: waiterID)
            }
        } onCancel: {
            cancel(waiterID: waiterID)
        }
    }

    func cancel(waiterID: UUID) {
        lock.lock()
        guard case .pending = state else {
            lock.unlock()
            return
        }
        activeWaiterIDs.remove(waiterID)
        cancelledWaiterIDs.insert(waiterID)
        let continuation = continuations.removeValue(forKey: waiterID)
        lock.unlock()
        continuation?.resume(returning: nil)
    }

    var hasActiveWaiters: Bool {
        lock.lock()
        let result = !activeWaiterIDs.isEmpty
        lock.unlock()
        return result
    }

    /// Linearization point between cancellation and persistence. A cancellation
    /// that removed the last waiter before this claim prevents the commit;
    /// cancellation after it races with an already-authorized completion.
    func claimPersistenceCommit() -> Bool {
        lock.lock()
        guard case .pending = state,
              !persistenceCommitClaimed,
              !activeWaiterIDs.isEmpty else {
            lock.unlock()
            return false
        }
        persistenceCommitClaimed = true
        lock.unlock()
        return true
    }

    func resolveCompleted(
        waveform: WaveformPeakResult,
        diagnostics: WaveformPeakCacheDiagnostics
    ) {
        resolve { activeWaiterIDs in
            .completed(
                waveform: waveform,
                diagnostics: diagnostics,
                persistenceOwnerWaiterID: activeWaiterIDs.first
            )
        }
    }

    func resolveStale(diagnostics: WaveformPeakCacheDiagnostics) {
        resolve { _ in .stale(diagnostics: diagnostics) }
    }

    private func resolve(
        _ makeCompletion: (Set<UUID>) -> WaveformSharedCompletion
    ) {
        lock.lock()
        guard case .pending = state else {
            lock.unlock()
            return
        }
        let completion = makeCompletion(activeWaiterIDs)
        state = .resolved(completion)
        let pending = Array(continuations.values)
        continuations.removeAll()
        activeWaiterIDs.removeAll()
        cancelledWaiterIDs.removeAll()
        lock.unlock()
        pending.forEach { $0.resume(returning: completion) }
    }

    var pendingWaiterCount: Int {
        lock.lock()
        let count = continuations.count
        lock.unlock()
        return count
    }

    private func install(
        _ continuation: CheckedContinuation<
            WaveformSharedCompletion?, Never
        >,
        waiterID: UUID
    ) {
        lock.lock()
        switch state {
        case .pending where cancelledWaiterIDs.remove(waiterID) != nil:
            lock.unlock()
            continuation.resume(returning: nil)
        case .pending:
            continuations[waiterID] = continuation
            lock.unlock()
        case .resolved(let completion):
            lock.unlock()
            continuation.resume(returning: completion)
        }
    }
}

actor WaveformAsyncPeakMemoizer {
    typealias ProgressHandler = @Sendable (WaveformPeakResult) -> Void
    typealias ProgressFractionHandler = @Sendable (Double) -> Void

    static let shared = WaveformAsyncPeakMemoizer()
    private static let maxEntries = 8
    private let byteLimitProvider: @Sendable () -> Int
    nonisolated private let purgeEpoch = WaveformCachePurgeEpoch()

    struct SharedTask: Sendable {
        let key: String
        let extractionID: UUID
        let purgeEpoch: UInt64
        let waiterID: UUID
        let task: Task<WaveformPeakResult, Never>
        fileprivate let completionRelay: WaveformSharedCompletionRelay
        let inFlightExtractionCount: Int
        let joinedExistingExtraction: Bool
    }

    struct Lookup: Sendable {
        let result: WaveformPeakResult?
        let diagnostics: WaveformPeakCacheDiagnostics
        let purgeEpoch: UInt64
    }

    struct Promotion: Sendable {
        let accepted: Bool
        let diagnostics: WaveformPeakCacheDiagnostics
    }

    private struct InFlightExtraction {
        let id: UUID
        let purgeEpoch: UInt64
        let task: Task<WaveformPeakResult, Never>
        let progressFanout: WaveformSharedProgressFanout
        let completionRelay: WaveformSharedCompletionRelay
        var preparationTask:
            Task<WaveformPeakDiskCache.PreparedStore, Never>?
        var waiterIDs: Set<UUID>
    }

    private var storage: [String: WaveformPeakResult] = [:]
    private var entryCosts: [String: Int] = [:]
    private var residentByteCount = 0
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]

    init(
        byteLimitProvider: @escaping @Sendable () -> Int = {
            AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .waveformPeaks
            )
        }
    ) {
        self.byteLimitProvider = byteLimitProvider
    }

    func lookup(for key: String) -> Lookup {
        let lookupEpoch = purgeEpoch.snapshot()
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        let eviction = enforceByteLimit()
        diagnostics.memoryEvictedEntryCount = eviction.count
        diagnostics.memoryEvictedBytes = eviction.bytes
        diagnostics.memoryEvictionElapsedMilliseconds = eviction.elapsedMilliseconds
        if let result = storage[key] {
            touch(key)
            diagnostics.memoryCacheHit = true
            diagnostics.memorySnapshotRecorded = true
            diagnostics.memoryResidentBytes = residentByteCount
            diagnostics.memoryEntryCount = storage.count
            diagnostics.inFlightExtractionCount = inFlight.count
            return Lookup(
                result: result,
                diagnostics: diagnostics,
                purgeEpoch: lookupEpoch
            )
        }
        diagnostics.memoryCacheMiss = true
        diagnostics.memorySnapshotRecorded = true
        diagnostics.memoryResidentBytes = residentByteCount
        diagnostics.memoryEntryCount = storage.count
        diagnostics.inFlightExtractionCount = inFlight.count
        return Lookup(
            result: nil,
            diagnostics: diagnostics,
            purgeEpoch: lookupEpoch
        )
    }

    nonisolated func purgeEpochSnapshot() -> UInt64 {
        purgeEpoch.snapshot()
    }

    nonisolated func isPurgeEpochCurrent(_ candidate: UInt64) -> Bool {
        purgeEpoch.isCurrent(candidate)
    }

    func promotePersistedResultIfCurrent(
        _ result: WaveformPeakResult,
        for key: String,
        expectedPurgeEpoch: UInt64
    ) -> Promotion {
        guard purgeEpoch.isCurrent(expectedPurgeEpoch) else {
            var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
            diagnostics.staleResultRejected = true
            diagnostics.memorySnapshotRecorded = true
            diagnostics.memoryResidentBytes = residentByteCount
            diagnostics.memoryEntryCount = storage.count
            diagnostics.inFlightExtractionCount = inFlight.count
            return Promotion(accepted: false, diagnostics: diagnostics)
        }
        return Promotion(
            accepted: true,
            diagnostics: store(result, for: key)
        )
    }

    /// Final derived-result commit serialized with `shedMemory(.purgeAll)`.
    /// Checking the epoch outside this actor leaves a TOCTOU window where a
    /// reset can finish and an older detached derived job recreates the disk
    /// entry immediately afterward.
    func commitPreparedDerivedResultIfCurrent(
        _ preparedStore: WaveformPeakDiskCache.PreparedStore,
        expectedPurgeEpoch: UInt64
    ) -> Bool {
        guard purgeEpoch.isCurrent(expectedPurgeEpoch) else {
            WaveformPeakDiskCache.discard(preparedStore)
            return false
        }
        _ = WaveformPeakDiskCache.commit(preparedStore)
        return true
    }

    func result(for key: String) -> WaveformPeakResult? {
        lookup(for: key).result
    }

    @discardableResult
    func store(
        _ result: WaveformPeakResult,
        for key: String
    ) -> WaveformPeakCacheDiagnostics {
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        guard !result.waveform.isEmpty else { return diagnostics }
        let cost = Self.byteCount(result: result, key: key)
        let byteLimit = max(0, byteLimitProvider())
        removeStoredValue(for: key)
        guard cost <= byteLimit else {
            diagnostics.memorySnapshotRecorded = true
            diagnostics.memoryResidentBytes = residentByteCount
            diagnostics.memoryEntryCount = storage.count
            return diagnostics
        }
        storage[key] = result
        entryCosts[key] = cost
        residentByteCount += cost
        touch(key)
        let eviction = enforceByteLimit(byteLimit: byteLimit)
        diagnostics.memorySnapshotRecorded = true
        diagnostics.memoryResidentBytes = residentByteCount
        diagnostics.memoryEntryCount = storage.count
        diagnostics.memoryEvictedEntryCount = eviction.count
        diagnostics.memoryEvictedBytes = eviction.bytes
        diagnostics.memoryEvictionElapsedMilliseconds = eviction.elapsedMilliseconds
        diagnostics.inFlightExtractionCount = inFlight.count
        diagnostics.memoryResultStored = storage[key] != nil
        return diagnostics
    }

    func shedMemory(_ level: AdaptiveCacheSheddingLevel) {
        if level == .purgeAll {
            // This is the linearization point for actor-external reads and
            // staging work. Advance before removing any resident entry.
            purgeEpoch.advance()
        }
        // A live byte-cap reduction may keep the same pressure-stage label and
        // therefore arrives as `.none`. Enforce the concrete cap before any
        // optional stage-based shedding.
        _ = enforceByteLimit()
        let removalCount = WaveformMemoryCacheSheddingPolicy.removalCount(
            entryCount: accessOrder.count,
            level: level
        )
        if removalCount > 0 {
            for key in accessOrder.prefix(removalCount) {
                removeStoredValue(for: key, removesAccessOrder: false)
            }
            accessOrder.removeFirst(removalCount)
        }
        if level == .purgeAll {
            let purgedExtractions = Array(inFlight.values)
            inFlight.removeAll()
            purgedExtractions.forEach { extraction in
                extraction.progressFanout.removeAll()
                extraction.preparationTask?.cancel()
                extraction.task.cancel()
                var diagnostics =
                    WaveformPeakCacheDiagnostics.executionSample()
                diagnostics.staleResultRejected = true
                diagnostics.sharedExtractionID = extraction.id.uuidString
                diagnostics.inFlightExtractionCount = 0
                extraction.completionRelay.resolveStale(
                    diagnostics: diagnostics
                )
            }
        }
    }

    func extractionTask(
        for key: String,
        create: @escaping @Sendable () async -> WaveformPeakResult
    ) -> SharedTask {
        extractionTask(
            for: key,
            progressHandler: nil,
            progressFractionHandler: { _ in }
        ) { _, _ in
            await create()
        }
    }

    func extractionTask(
        for key: String,
        progressHandler: ProgressHandler?,
        progressFractionHandler: @escaping ProgressFractionHandler,
        create: @escaping @Sendable (
            _ progressHandler: ProgressHandler?,
            _ progressFractionHandler: @escaping ProgressFractionHandler
        ) async -> WaveformPeakResult
    ) -> SharedTask {
        let waiterID = UUID()
        if var existing = inFlight[key] {
            existing.waiterIDs.insert(waiterID)
            existing.completionRelay.register(waiterID: waiterID)
            existing.progressFanout.register(
                waiterID: waiterID,
                progressHandler: progressHandler,
                progressFractionHandler: progressFractionHandler
            )
            inFlight[key] = existing
            return SharedTask(
                key: key,
                extractionID: existing.id,
                purgeEpoch: existing.purgeEpoch,
                waiterID: waiterID,
                task: existing.task,
                completionRelay: existing.completionRelay,
                inFlightExtractionCount: inFlight.count,
                joinedExistingExtraction: true
            )
        }
        let extractionID = UUID()
        let progressFanout = WaveformSharedProgressFanout()
        progressFanout.register(
            waiterID: waiterID,
            progressHandler: progressHandler,
            progressFractionHandler: progressFractionHandler
        )
        let completionRelay = WaveformSharedCompletionRelay()
        completionRelay.register(waiterID: waiterID)
        let extractionPurgeEpoch = purgeEpoch.snapshot()
        let sharedProgress: ProgressHandler?
        if progressFanout.hasProgressHandlers {
            sharedProgress = { waveform in
                progressFanout.publish(waveform)
            }
        } else {
            sharedProgress = nil
        }
        let task = Task(priority: .utility) { [self] in
            let result = await create(
                sharedProgress,
                progressFanout.publishFraction
            )
            await completeExtraction(
                result,
                for: key,
                extractionID: extractionID,
                completionRelay: completionRelay
            )
            return result
        }
        inFlight[key] = InFlightExtraction(
            id: extractionID,
            purgeEpoch: extractionPurgeEpoch,
            task: task,
            progressFanout: progressFanout,
            completionRelay: completionRelay,
            preparationTask: nil,
            waiterIDs: [waiterID]
        )
        return SharedTask(
            key: key,
            extractionID: extractionID,
            purgeEpoch: extractionPurgeEpoch,
            waiterID: waiterID,
            task: task,
            completionRelay: completionRelay,
            inFlightExtractionCount: inFlight.count,
            joinedExistingExtraction: false
        )
    }

    func cancelWaiter(for sharedTask: SharedTask) {
        guard var existing = inFlight[sharedTask.key], existing.id == sharedTask.extractionID else {
            return
        }
        existing.waiterIDs.remove(sharedTask.waiterID)
        existing.progressFanout.remove(waiterID: sharedTask.waiterID)
        existing.completionRelay.cancel(waiterID: sharedTask.waiterID)
        guard existing.waiterIDs.isEmpty else {
            inFlight[sharedTask.key] = existing
            return
        }
        inFlight.removeValue(forKey: sharedTask.key)
        existing.preparationTask?.cancel()
        existing.task.cancel()
    }

    private func completeExtraction(
        _ result: WaveformPeakResult,
        for key: String,
        extractionID: UUID,
        completionRelay: WaveformSharedCompletionRelay
    ) async {
        guard var existing = inFlight[key],
              existing.id == extractionID,
              purgeEpoch.isCurrent(existing.purgeEpoch),
              completionRelay.hasActiveWaiters else {
            return
        }

        // Encoding and the multi-megabyte staging write must not occupy the
        // memoizer actor: unrelated lookups, waiter cancellation and a memory
        // pressure purge remain prompt while this work runs. The unique stage
        // cannot become a cache hit until the actor validates the extraction
        // token and performs the short atomic commit below.
        let extractionPurgeEpoch = existing.purgeEpoch
        let purgeEpoch = self.purgeEpoch
        let preparationTask = Task.detached(priority: .utility) {
            WaveformPeakDiskCache.prepareStore(
                result,
                for: key,
                extractionID: extractionID,
                shouldCancel: {
                    Task.isCancelled
                        || !purgeEpoch.isCurrent(extractionPurgeEpoch)
                }
            )
        }
        existing.preparationTask = preparationTask
        inFlight[key] = existing
        let preparedStore = await preparationTask.value

        guard let current = inFlight[key],
              current.id == extractionID,
              purgeEpoch.isCurrent(current.purgeEpoch),
              completionRelay.claimPersistenceCommit() else {
            WaveformPeakDiskCache.discard(preparedStore)
            if let abandoned = inFlight[key],
               abandoned.id == extractionID {
                abandoned.progressFanout.removeAll()
                inFlight.removeValue(forKey: key)
            }
            return
        }

        var diagnostics = store(result, for: key)
        diagnostics.persistenceWriteOwner = true
        diagnostics = diagnostics.merging(
            WaveformPeakDiskCache.commit(preparedStore)
        )
        current.progressFanout.removeAll()
        inFlight.removeValue(forKey: key)
        diagnostics.inFlightExtractionCount = inFlight.count
        diagnostics.sharedExtractionID = extractionID.uuidString
        completionRelay.resolveCompleted(
            waveform: result,
            diagnostics: diagnostics
        )
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func enforceByteLimit(
        byteLimit: Int? = nil
    ) -> (count: Int, bytes: Int, elapsedMilliseconds: Int) {
        let start = DiagnosticsClock.now()
        let limit = byteLimit
            ?? max(0, byteLimitProvider())
        var removedCount = 0
        var removedBytes = 0
        while accessOrder.count > Self.maxEntries
                || residentByteCount > max(0, limit),
              let oldest = accessOrder.first {
            removedBytes += removeStoredValue(for: oldest)
            removedCount += 1
        }
        return (
            removedCount,
            removedBytes,
            DiagnosticsClock.elapsedMillisecondsInt(since: start)
        )
    }

    @discardableResult
    private func removeStoredValue(
        for key: String,
        removesAccessOrder: Bool = true
    ) -> Int {
        storage.removeValue(forKey: key)
        let removedBytes = entryCosts.removeValue(forKey: key) ?? 0
        residentByteCount = max(
            0,
            residentByteCount - removedBytes
        )
        if removesAccessOrder {
            accessOrder.removeAll { $0 == key }
        }
        return removedBytes
    }

    private static func byteCount(
        result: WaveformPeakResult,
        key: String
    ) -> Int {
        128 + key.utf8.count
            + result.waveform.count * MemoryLayout<Float>.stride
    }

    func cacheSnapshotForTesting() -> (entryCount: Int, residentBytes: Int) {
        (storage.count, residentByteCount)
    }

    func inFlightWaiterCountForTesting() -> Int {
        inFlight.values.reduce(0) { partial, extraction in
            partial + extraction.waiterIDs.count
        }
    }

    func pendingCompletionWaiterCountForTesting() -> Int {
        inFlight.values.reduce(0) { partial, extraction in
            partial + extraction.completionRelay.pendingWaiterCount
        }
    }

    /// Deterministic seam for the cancellation-handler/actor-removal race. It
    /// removes the relay waiter immediately while deliberately leaving the
    /// actor waiter set untouched until the test chooses to reconcile it.
    func cancelCompletionRelayWaiterForTesting(
        for sharedTask: SharedTask
    ) {
        sharedTask.completionRelay.cancel(waiterID: sharedTask.waiterID)
    }

    func persistenceOwnerWaiterIDForTesting(
        for sharedTask: SharedTask
    ) async -> UUID? {
        guard let completion = await sharedTask.completionRelay.value(
            waiterID: sharedTask.waiterID
        ) else {
            return nil
        }
        guard case .completed(
            _,
            _,
            let persistenceOwnerWaiterID
        ) = completion else {
            return nil
        }
        return persistenceOwnerWaiterID
    }
}

private nonisolated struct WaveformCachedPeakResult: Sendable {
    let waveform: WaveformPeakResult
    let source: String
    let cacheDiagnostics: WaveformPeakCacheDiagnostics
}

private nonisolated struct WaveformCachedPeakLookup: Sendable {
    let cached: WaveformCachedPeakResult?
    let diagnostics: WaveformPeakCacheDiagnostics
    let isStale: Bool

    static let unavailable = WaveformCachedPeakLookup(
        cached: nil,
        diagnostics: .empty,
        isStale: false
    )
}

/// Shared little-endian binary codec for a `WaveformPeakResult`: a `TPWFPEAK2`
/// magic, a JSON header (`schema`/`key`/`duration`/`peakCount`), then the peaks
/// as IEEE-754 bit patterns. Extracted verbatim from `WaveformPeakDiskCache` so
/// the project-bundled waveform asset (`AISSProjectWaveformPeakAssetStore`)
/// reuses the exact verified framing, per-value `[0, 1]` clamp,
/// finite/positive-duration guard, and `peakCount` bound instead of duplicating
/// the format. Callers pass the schema and the maximum peak count, so the global
/// disk cache and the project asset share one persistence bound
/// (`WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount`) instead of the
/// display downsample bound.
nonisolated enum WaveformPeakBinaryCodec {
    static let magic = Data("TPWFPEAK2".utf8)

    private struct Header: Codable {
        let schema: String
        let key: String
        let duration: TimeInterval
        let peakCount: Int
    }

    /// Encodes `result` under `key`, returning `nil` when the peaks are empty,
    /// exceed `maximumPeakCount`, or the duration is not finite and positive.
    static func encode(
        _ result: WaveformPeakResult,
        key: String,
        schema: String,
        maximumPeakCount: Int,
        shouldCancel: @Sendable () -> Bool = { false }
    ) -> Data? {
        guard !shouldCancel(),
              !result.waveform.isEmpty,
              result.waveform.count <= maximumPeakCount,
              result.duration.isFinite,
              result.duration > 0
        else {
            return nil
        }

        let header = Header(
            schema: schema,
            key: key,
            duration: result.duration,
            peakCount: result.waveform.count
        )
        guard let headerData = try? JSONEncoder().encode(header) else {
            return nil
        }

        var data = Data()
        data.reserveCapacity(
            magic.count + MemoryLayout<UInt32>.size + headerData.count
                + result.waveform.count * MemoryLayout<UInt32>.size
        )
        data.append(magic)
        WaveformCacheByteCodec.appendUInt32(UInt32(headerData.count), to: &data)
        data.append(headerData)
        for (index, peak) in result.waveform.enumerated() {
            if index.isMultiple(of: 4_096), shouldCancel() {
                return nil
            }
            let persistedPeak: Float
            if peak.isFinite {
                persistedPeak = max(Float(0), min(Float(1), abs(peak)))
            } else {
                persistedPeak = 0
            }
            WaveformCacheByteCodec.appendUInt32(
                persistedPeak.bitPattern,
                to: &data
            )
        }
        return shouldCancel() ? nil : data
    }

    /// Decodes `data`, returning `nil` (fail-closed) on any magic, header,
    /// schema, key, duration, or bound mismatch — including a `peakCount` above
    /// `maximumPeakCount` or a payload shorter than the declared peaks.
    static func decode(
        _ data: Data,
        expectedKey: String,
        schema: String,
        maximumPeakCount: Int
    ) -> WaveformPeakResult? {
        guard data.count >= magic.count + MemoryLayout<UInt32>.size,
              data.prefix(magic.count) == magic
        else {
            return nil
        }

        var offset = magic.count
        guard let headerLength = WaveformCacheByteCodec.readUInt32(from: data, offset: offset) else { return nil }
        offset += MemoryLayout<UInt32>.size
        let resolvedHeaderLength = Int(headerLength)
        guard resolvedHeaderLength > 0,
              data.count >= offset + resolvedHeaderLength
        else {
            return nil
        }

        let headerData = data[offset..<(offset + resolvedHeaderLength)]
        offset += resolvedHeaderLength
        guard let header = try? JSONDecoder().decode(Header.self, from: Data(headerData)),
              header.schema == schema,
              header.key == expectedKey,
              header.duration.isFinite,
              header.duration > 0,
              header.peakCount > 0,
              header.peakCount <= maximumPeakCount,
              data.count >= offset + header.peakCount * MemoryLayout<UInt32>.size
        else {
            return nil
        }

        var peaks: [Float] = []
        peaks.reserveCapacity(header.peakCount)
        for index in 0..<header.peakCount {
            let peakOffset = offset + index * MemoryLayout<UInt32>.size
            guard let rawValue = WaveformCacheByteCodec.readUInt32(from: data, offset: peakOffset) else {
                return nil
            }
            let peak = Float(bitPattern: rawValue)
            peaks.append(peak.isFinite ? max(0, min(1, peak)) : 0)
        }
        return WaveformPeakResult(waveform: peaks, duration: header.duration)
    }
}

/// The global peak cache keyed by original-media identity. Internal (not
/// private) so a focused test can drive `store`/`load` directly and prove the
/// cap round-trip and the cap rejection log.
nonisolated enum WaveformPeakDiskCache {
    /// 24 entries / 96 MiB total. At the persistence cap one payload is 4.0 MiB,
    /// so a full 24-entry cache is exactly 96 MiB — the byte budget already sizes
    /// the LRU for long-form media and needed no widening.
    static let files = WaveformDiskCacheDirectory(
        folderName: "TaptionWaveformPeakCache",
        fileExtension: "tpwf",
        maximumStoredFiles: 24,
        maximumStoredBytes: 96 * 1024 * 1024
    )
    private static let schema = "taption.waveform.peak_cache.v3.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private static let stagingFolderName = ".staging"
    private static let stagingSessionID = UUID().uuidString
    private static let stagingLock = NSLock()
    /// Persistence bound, not the display downsample bound. Using
    /// `WaveformPeaks.maxDisplayPoints` here silently capped the cache at 16m40s
    /// of media and re-decoded everything longer on every launch.
    static let maximumPeakCount = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
    static let maximumExpandedByteCount = maximumPeakCount
        * MemoryLayout<UInt32>.size
        + 64 * 1_024

    struct Lookup: Sendable {
        let result: WaveformPeakResult?
        let diagnostics: WaveformPeakCacheDiagnostics
    }

    struct PreparedStore: Sendable {
        fileprivate let stagedURL: URL?
        fileprivate let destinationURL: URL?
        fileprivate let directoryURL: URL?
        fileprivate let diagnostics: WaveformPeakCacheDiagnostics
    }

    static func loadWithDiagnostics(for key: String) -> Lookup {
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        guard let url = files.fileURL(for: key) else {
            diagnostics.diskCacheMiss = true
            diagnostics.diskIOFailed = true
            diagnostics.diskFailedOperationCount += 1
            return Lookup(result: nil, diagnostics: diagnostics)
        }
        let readStartedAt = DiagnosticsClock.now()
        do {
            guard let payload = try files.payload(
                for: key,
                maximumExpandedByteCount: maximumExpandedByteCount
            ) else {
                diagnostics.diskCacheMiss = true
                diagnostics.diskIOFailed = true
                diagnostics.diskFailedOperationCount += 1
                return Lookup(result: nil, diagnostics: diagnostics)
            }
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: readStartedAt
                )
            diagnostics.diskReadBytes = payload.storedByteCount
            let decodeStartedAt = DiagnosticsClock.now()
            guard let result = WaveformPeakBinaryCodec.decode(
                payload.data,
                expectedKey: key,
                schema: schema,
                maximumPeakCount: maximumPeakCount
            ) else {
                diagnostics.diskDecodeElapsedMilliseconds =
                    DiagnosticsClock.elapsedMillisecondsInt(
                        since: decodeStartedAt
                    )
                diagnostics.diskCacheMiss = true
                diagnostics.diskDecodeFailed = true
                diagnostics.diskFailedOperationCount += 1
                return Lookup(result: nil, diagnostics: diagnostics)
            }
            diagnostics.diskDecodeElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: decodeStartedAt
                )
            files.migrateLegacyPayloadIfNeeded(
                payload,
                for: key,
                maximumExpandedByteCount: maximumExpandedByteCount
            )
            let touchStartedAt = DiagnosticsClock.now()
            let didTouch = files.touch(url)
            diagnostics.diskTouchElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: touchStartedAt
                )
            if !didTouch {
                diagnostics.diskFailedOperationCount += 1
                diagnostics.diskIOFailed = true
            }
            diagnostics.diskCacheHit = true
            return Lookup(result: result, diagnostics: diagnostics)
        } catch is TaptionGzip.StreamError {
            diagnostics.diskCacheMiss = true
            diagnostics.diskDecodeFailed = true
            diagnostics.diskFailedOperationCount += 1
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: readStartedAt
                )
            return Lookup(result: nil, diagnostics: diagnostics)
        } catch {
            // A missing entry is a normal cache miss, while any other mapped
            // read failure remains visible in the same bounded result row.
            diagnostics.diskCacheMiss = true
            let isMissing = (error as NSError).code
                == NSFileReadNoSuchFileError
            diagnostics.diskIOFailed = !isMissing
            if !isMissing {
                diagnostics.diskFailedOperationCount += 1
            }
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: readStartedAt
                )
            return Lookup(result: nil, diagnostics: diagnostics)
        }
    }

    static func load(for key: String) -> WaveformPeakResult? {
        loadWithDiagnostics(for: key).result
    }

    @discardableResult
    static func store(
        _ result: WaveformPeakResult,
        for key: String
    ) -> WaveformPeakCacheDiagnostics {
        commit(
            prepareStore(
                result,
                for: key,
                extractionID: UUID()
            )
        )
    }

    static func prepareStore(
        _ result: WaveformPeakResult,
        for key: String,
        extractionID: UUID,
        shouldCancel: @Sendable () -> Bool = { Task.isCancelled }
    ) -> PreparedStore {
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        guard !shouldCancel() else {
            return PreparedStore(
                stagedURL: nil,
                destinationURL: nil,
                directoryURL: nil,
                diagnostics: diagnostics
            )
        }
        // Never refuse a payload without saying so. The previous silent
        // `return nil` is why a 96,000-peak bound survived unnoticed while every
        // long source re-decoded on each launch.
        guard !WaveformPeakPersistenceCapPolicy.exceedsCap(
            peakCount: result.waveform.count,
            cap: maximumPeakCount
        ) else {
            AutomationLogger.shared.log(
                WaveformPeakPersistenceCapPolicy.rejectionEvent,
                fields: WaveformPeakPersistenceCapPolicy.rejectionFields(
                    cache: "waveform_peak_disk_cache",
                    peakCount: result.waveform.count,
                    duration: result.duration,
                    cap: maximumPeakCount
                )
            )
            diagnostics.diskWriteRejected = true
            return PreparedStore(
                stagedURL: nil,
                destinationURL: nil,
                directoryURL: nil,
                diagnostics: diagnostics
            )
        }
        guard let url = files.fileURL(for: key),
              let directory = files.directoryURL else {
            diagnostics.diskWriteRejected = true
            return PreparedStore(
                stagedURL: nil,
                destinationURL: nil,
                directoryURL: nil,
                diagnostics: diagnostics
            )
        }
        guard let stagingLocation = stagingLocation(
            destinationURL: url,
            directoryURL: directory,
            extractionID: extractionID
        ) else {
            diagnostics.diskIOFailed = true
            diagnostics.diskFailedOperationCount += 1
            return PreparedStore(
                stagedURL: nil,
                destinationURL: url,
                directoryURL: directory,
                diagnostics: diagnostics
            )
        }
        let stagedURL = stagingLocation.url
        diagnostics.diskFailedOperationCount +=
            stagingLocation.failedCleanupCount
        diagnostics.diskIOFailed = stagingLocation.failedCleanupCount > 0
        let encodeStartedAt = DiagnosticsClock.now()
        let encodedData = WaveformPeakBinaryCodec.encode(
            result,
            key: key,
            schema: schema,
            maximumPeakCount: maximumPeakCount,
            shouldCancel: shouldCancel
        )
        diagnostics.diskEncodeElapsedMilliseconds =
            DiagnosticsClock.elapsedMillisecondsInt(
                since: encodeStartedAt
            )
        guard let data = encodedData else {
            diagnostics.diskWriteRejected = !shouldCancel()
            cleanupStagingExtraction(containing: stagedURL)
            return PreparedStore(
                stagedURL: nil,
                destinationURL: url,
                directoryURL: directory,
                diagnostics: diagnostics
            )
        }

        var writeStartedAt: CFTimeInterval?
        var writeSucceeded = false
        do {
            guard !shouldCancel() else {
                cleanupStagingExtraction(containing: stagedURL)
                return PreparedStore(
                    stagedURL: nil,
                    destinationURL: url,
                    directoryURL: directory,
                    diagnostics: diagnostics
                )
            }
            writeStartedAt = DiagnosticsClock.now()
            diagnostics.diskWriteBytes = try files.writeCompressedPayload(
                data,
                to: stagedURL,
                maximumExpandedByteCount: maximumExpandedByteCount
            )
            diagnostics.diskWriteElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: writeStartedAt ?? DiagnosticsClock.now()
                )
            if shouldCancel() {
                try? FileManager.default.removeItem(at: stagedURL)
                cleanupStagingExtraction(containing: stagedURL)
            } else {
                writeSucceeded = true
            }
        } catch {
            if let writeStartedAt {
                diagnostics.diskWriteElapsedMilliseconds =
                    DiagnosticsClock.elapsedMillisecondsInt(
                        since: writeStartedAt
                    )
            }
            try? FileManager.default.removeItem(at: stagedURL)
            cleanupStagingExtraction(containing: stagedURL)
            diagnostics.diskIOFailed = true
            diagnostics.diskFailedOperationCount += 1
        }
        return PreparedStore(
            stagedURL: writeSucceeded ? stagedURL : nil,
            destinationURL: url,
            directoryURL: directory,
            diagnostics: diagnostics
        )
    }

    static func commit(
        _ preparedStore: PreparedStore
    ) -> WaveformPeakCacheDiagnostics {
        var diagnostics = preparedStore.diagnostics
        guard let stagedURL = preparedStore.stagedURL,
              let destinationURL = preparedStore.destinationURL,
              let directoryURL = preparedStore.directoryURL else {
            return diagnostics
        }
        let commitStartedAt = DiagnosticsClock.now()
        do {
            if FileManager.default.fileExists(
                atPath: destinationURL.path
            ) {
                _ = try FileManager.default.replaceItemAt(
                    destinationURL,
                    withItemAt: stagedURL
                )
            } else {
                try FileManager.default.moveItem(
                    at: stagedURL,
                    to: destinationURL
                )
            }
            diagnostics.diskWriteElapsedMilliseconds +=
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: commitStartedAt
                )
            let pruneStartedAt = DiagnosticsClock.now()
            let pruneResult = files.prune(in: directoryURL)
            diagnostics.diskPruneElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: pruneStartedAt
                )
            diagnostics.diskPrunedFileCount = pruneResult.removedFileCount
            diagnostics.diskPrunedBytes = pruneResult.removedByteCount
            diagnostics.diskFailedOperationCount +=
                pruneResult.failedOperationCount
            diagnostics.diskIOFailed = diagnostics.diskIOFailed
                || pruneResult.failedOperationCount > 0
            diagnostics.diskResultStored = FileManager.default.fileExists(
                atPath: destinationURL.path
            )
        } catch {
            diagnostics.diskWriteElapsedMilliseconds +=
                DiagnosticsClock.elapsedMillisecondsInt(
                    since: commitStartedAt
                )
            try? FileManager.default.removeItem(at: stagedURL)
            diagnostics.diskIOFailed = true
            diagnostics.diskFailedOperationCount += 1
        }
        cleanupStagingExtraction(containing: stagedURL)
        return diagnostics
    }

    static func discard(_ preparedStore: PreparedStore) {
        guard let stagedURL = preparedStore.stagedURL else { return }
        try? FileManager.default.removeItem(at: stagedURL)
        cleanupStagingExtraction(containing: stagedURL)
    }

    static func removeAll() {
        files.removeAll()
    }

    private struct StagingLocation {
        let url: URL
        let failedCleanupCount: Int
    }

    /// Each process writes into one private staging session. On first/next
    /// preparation it removes only sibling sessions, which can only belong to a
    /// terminated process; active extractions in this process share the current
    /// session and are never swept out from under one another.
    private static func stagingLocation(
        destinationURL: URL,
        directoryURL: URL,
        extractionID: UUID
    ) -> StagingLocation? {
        stagingLock.lock()
        defer { stagingLock.unlock() }
        let fileManager = FileManager.default
        let stagingRoot = directoryURL.appendingPathComponent(
            stagingFolderName,
            isDirectory: true
        )
        let sessionDirectory = stagingRoot.appendingPathComponent(
            stagingSessionID,
            isDirectory: true
        )
        let extractionDirectory = sessionDirectory.appendingPathComponent(
            extractionID.uuidString,
            isDirectory: true
        )
        do {
            try fileManager.createDirectory(
                at: extractionDirectory,
                withIntermediateDirectories: true
            )
            let sessions = try fileManager.contentsOfDirectory(
                at: stagingRoot,
                includingPropertiesForKeys: nil,
                options: []
            )
            var failedCleanupCount = 0
            for session in sessions
                where session.lastPathComponent != stagingSessionID {
                do {
                    try fileManager.removeItem(at: session)
                } catch {
                    failedCleanupCount += 1
                }
            }
            return StagingLocation(
                url: extractionDirectory.appendingPathComponent(
                    "\(destinationURL.lastPathComponent)."
                        + "\(extractionID.uuidString).stage"
                ),
                failedCleanupCount: failedCleanupCount
            )
        } catch {
            return nil
        }
    }

    private static func cleanupStagingExtraction(containing url: URL) {
        stagingLock.lock()
        defer { stagingLock.unlock() }
        let extractionDirectory = url.deletingLastPathComponent()
        let sessionDirectory = extractionDirectory.deletingLastPathComponent()
        guard sessionDirectory.lastPathComponent == stagingSessionID,
              let extractionEntries = try? FileManager.default
                  .contentsOfDirectory(
                  at: extractionDirectory,
                  includingPropertiesForKeys: nil
              ),
              extractionEntries.isEmpty else {
            return
        }
        try? FileManager.default.removeItem(at: extractionDirectory)
        guard let sessionEntries = try? FileManager.default
            .contentsOfDirectory(
                at: sessionDirectory,
                includingPropertiesForKeys: nil
            ),
            sessionEntries.isEmpty else {
            return
        }
        try? FileManager.default.removeItem(at: sessionDirectory)
    }
}

nonisolated enum WaveformLoadState: Equatable, Sendable {
    case idle
    case loading(requestID: UUID)
    case loaded(requestID: UUID, peakCount: Int, cacheLevelCount: Int)
    case empty(requestID: UUID)
    case cancelled(requestID: UUID)
    case failed(requestID: UUID, message: String)

    var isLoading: Bool {
        if case .loading = self {
            return true
        }
        return false
    }

    var usesFallbackTimeline: Bool {
        if case .empty = self {
            return true
        }
        return false
    }

    var isResolvedForPresentation: Bool {
        switch self {
        case .loaded, .empty:
            return true
        case .idle, .loading, .cancelled, .failed:
            return false
        }
    }

    var accessibilityValue: String {
        switch self {
        case .idle:
            return "idle"
        case .loading:
            return "loading"
        case .loaded(_, let peakCount, let cacheLevelCount):
            return "loaded \(peakCount) peaks \(cacheLevelCount) cache levels"
        case .empty:
            return "fallback no waveform"
        case .cancelled:
            return "cancelled"
        case .failed(_, let message):
            return message
        }
    }
}

nonisolated struct WaveformAsyncLoadRequest: Equatable, Sendable {
    let requestID: UUID
    let url: URL
    let sourceID: String
    let durationHint: TimeInterval?
    let fps: Double
    let publishesProgress: Bool
    let refreshesCachedResult: Bool

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        fps: Double,
        publishesProgress: Bool = true,
        refreshesCachedResult: Bool = false
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.fps = fps
        self.publishesProgress = publishesProgress
        self.refreshesCachedResult = refreshesCachedResult
    }
}

nonisolated struct WaveformAsyncAssetLoadRequest: @unchecked Sendable {
    let requestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let fps: Double
    let priorityFrameWindow: AudioWaveformExtractor.PriorityFrameWindow?
    let publishesProgress: Bool
    let refreshesCachedResult: Bool

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double,
        priorityFrameWindow: AudioWaveformExtractor.PriorityFrameWindow? = nil,
        publishesProgress: Bool = true,
        refreshesCachedResult: Bool = false
    ) {
        self.requestID = requestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.fps = fps
        self.priorityFrameWindow = priorityFrameWindow
        self.publishesProgress = publishesProgress
        self.refreshesCachedResult = refreshesCachedResult
    }
}

nonisolated struct WaveformAsyncLoadResult: Equatable, Sendable {
    let requestID: UUID
    let waveform: WaveformPeakResult
    let cache: WaveformLowResolutionCache
    let elapsedMilliseconds: Int
    let isCancelled: Bool
    let cacheHit: Bool
    let cacheSource: String
    let cacheDiagnostics: WaveformPeakCacheDiagnostics

    init(
        requestID: UUID,
        waveform: WaveformPeakResult,
        cache: WaveformLowResolutionCache,
        elapsedMilliseconds: Int,
        isCancelled: Bool,
        cacheHit: Bool,
        cacheSource: String,
        cacheDiagnostics: WaveformPeakCacheDiagnostics = .empty
    ) {
        self.requestID = requestID
        self.waveform = waveform
        self.cache = cache
        self.elapsedMilliseconds = elapsedMilliseconds
        self.isCancelled = isCancelled
        self.cacheHit = cacheHit
        self.cacheSource = cacheSource
        self.cacheDiagnostics = cacheDiagnostics
    }
}

nonisolated enum WaveformAsyncLoadProgressNotification {
    nonisolated static let name = Notification.Name("WaveformLoadProgress")
    nonisolated static let requestIDKey = "requestID"
    nonisolated static let waveformKey = "waveform"
    nonisolated static let cacheKey = "cache"
    nonisolated static let elapsedMillisecondsKey = "elapsedMilliseconds"
    nonisolated static let kindKey = "kind"
    nonisolated static let cachedPreviewKind = "cached_preview"
    /// Lightweight numeric progress: `requestIDKey` + `fractionKey` only, no
    /// peaks payload. Posted straight from the decode thread (throttled at the
    /// extractor to about 1%/250ms) so the loading placeholder can show
    /// "Loading waveform… NN%". Posted for every extraction, including loads
    /// with `publishesProgress == false` — that flag gates only the heavy
    /// partial-peaks snapshots whose absence keeps the parallel cold decode
    /// eligible.
    nonisolated static let progressFractionKind = "progress_fraction"
    nonisolated static let fractionKey = "fraction"
}

/// Serializes the expensive partial-waveform cache preparation for one
/// request. The extractor can keep decoding without blocking, while partial
/// snapshots are posted FIFO and are drained (or suppressed on cancellation)
/// before the request publishes its terminal result.
private nonisolated final class WaveformPartialProgressPublisher: @unchecked Sendable {
    private let queue: DispatchQueue
    private let stateLock = NSLock()
    private var isActive = true
    private let requestID: UUID
    private let sourceID: String
    private let durationHint: TimeInterval?
    private let fps: Double
    private let startedAt: CFTimeInterval

    init(
        requestID: UUID,
        sourceID: String,
        durationHint: TimeInterval?,
        fps: Double,
        startedAt: CFTimeInterval
    ) {
        self.requestID = requestID
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.fps = fps
        self.startedAt = startedAt
        queue = DispatchQueue(
            label: "taption.waveform.partial-progress.\(requestID.uuidString)",
            qos: .utility
        )
    }

    func publish(_ waveform: WaveformPeakResult) {
        guard activeSnapshot() else { return }
        queue.async { [self] in
            guard activeSnapshot() else { return }
            let duration = durationHint.flatMap { $0 > 0 ? $0 : nil }
                ?? waveform.duration
            let preparedCache = WaveformLowResolutionCache.build(
                peaks: waveform.waveform,
                duration: duration,
                fps: fps,
                sourceID: sourceID
            )
            guard activeSnapshot() else { return }
            NotificationCenter.default.post(
                name: WaveformAsyncLoadProgressNotification.name,
                object: nil,
                userInfo: [
                    WaveformAsyncLoadProgressNotification.requestIDKey:
                        requestID,
                    WaveformAsyncLoadProgressNotification.waveformKey:
                        waveform,
                    WaveformAsyncLoadProgressNotification.cacheKey:
                        preparedCache,
                    WaveformAsyncLoadProgressNotification
                        .elapsedMillisecondsKey:
                        DiagnosticsClock.elapsedMillisecondsInt(
                            since: startedAt
                        )
                ]
            )
        }
    }

    func finish() {
        queue.sync {}
        deactivate()
    }

    func cancel() {
        deactivate()
    }

    private func activeSnapshot() -> Bool {
        stateLock.lock()
        let active = isActive
        stateLock.unlock()
        return active
    }

    private func deactivate() {
        stateLock.lock()
        isActive = false
        stateLock.unlock()
    }
}

private nonisolated struct WaveformAwaitedSharedCompletion: Sendable {
    let waveform: WaveformPeakResult
    let diagnostics: WaveformPeakCacheDiagnostics
    let isStale: Bool
}

enum WaveformAsyncLoader {
    nonisolated static func load(request: WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        load(request: request, extractor: { url, progressHandler, fractionHandler in
            await AudioWaveformExtractor.load(
                from: url,
                framesPerSecondHint: request.fps,
                progressHandler: request.publishesProgress ? progressHandler : nil,
                progressFractionHandler: fractionHandler
            )
        })
    }

    nonisolated static func load(request: WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        Task(priority: .utility) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start
                )
            }

            let cacheLookup = await cachedWaveformLookup(for: request)
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start,
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }
            if cacheLookup.isStale {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start,
                    cacheSource: "stale_rejected",
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }
            if let cached = cacheLookup.cached {
                let cachedResult = makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source,
                    cacheDiagnostics: cached.cacheDiagnostics
                )
                guard request.refreshesCachedResult else {
                    return cachedResult
                }
                publishCachedPreview(cachedResult)
            }

            let partialProgress = request.publishesProgress
                ? WaveformPartialProgressPublisher(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    startedAt: start
                )
                : nil

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let waveform = await AudioWaveformExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    priorityFrameWindow: request.priorityFrameWindow,
                    progressHandler: partialProgress?.publish,
                    progressFractionHandler: progressFractionPublisher(
                        requestID: request.requestID
                    )
                )
                if Task.isCancelled {
                    partialProgress?.cancel()
                    return cancelledResult(
                        requestID: request.requestID,
                        durationHint: request.durationHint,
                        startedAt: start
                    )
                }
                partialProgress?.finish()
                return makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(
                for: cacheKey,
                progressHandler: partialProgress?.publish,
                progressFractionHandler: progressFractionPublisher(
                    requestID: request.requestID
                )
            ) { sharedProgress, sharedProgressFraction in
                await AudioWaveformExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    priorityFrameWindow: request.priorityFrameWindow,
                    progressHandler: sharedProgress,
                    progressFractionHandler: sharedProgressFraction
                )
            }
            guard let sharedCompletion = await awaitSharedWaveform(
                sharedTask
            ) else {
                partialProgress?.cancel()
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(
                    for: sharedTask
                )
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start,
                    cacheDiagnostics: cacheLookup.diagnostics
                        .merging(extractionDiagnostics(for: sharedTask))
                )
            }
            let completionDiagnostics = cacheLookup.diagnostics
                .merging(extractionDiagnostics(for: sharedTask))
                .merging(sharedCompletion.diagnostics)
            if sharedCompletion.isStale {
                partialProgress?.cancel()
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start,
                    cacheSource: "stale_rejected",
                    cacheDiagnostics: completionDiagnostics
                )
            }
            if Task.isCancelled {
                partialProgress?.cancel()
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start,
                    cacheDiagnostics: completionDiagnostics
                )
            }
            partialProgress?.finish()
            return makeResult(
                requestID: request.requestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                waveform: sharedCompletion.waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheDiagnostics: completionDiagnostics
            )
        }
    }

    /// Reads only the already-built waveform cache for a Photos-library asset.
    ///
    /// Project open deliberately delays extraction until the player has shown
    /// its first frame. That delay must not also delay a disk/memory cache hit:
    /// the cached pixels are cheap to restore and keep the waveform visible if
    /// the user starts dragging while the background refresh is still gated.
    nonisolated static func cachedPreview(
        request: WaveformAsyncAssetLoadRequest
    ) -> Task<WaveformAsyncLoadResult?, Never> {
        Task(priority: .utility) {
            let start = DiagnosticsClock.now()
            guard !Task.isCancelled else {
                return nil
            }
            let cacheLookup = await cachedWaveformLookup(for: request)
            guard !cacheLookup.isStale,
                  let cached = cacheLookup.cached,
                  !Task.isCancelled else { return nil }
            return makeResult(
                requestID: request.requestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                waveform: cached.waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheHit: true,
                cacheSource: cached.source,
                cacheDiagnostics: cached.cacheDiagnostics
            )
        }
    }

    nonisolated static func load(
        request: WaveformAsyncLoadRequest,
        extractor: @escaping @Sendable (URL) async -> WaveformPeakResult
    ) -> Task<WaveformAsyncLoadResult, Never> {
        load(request: request, extractor: { url, _, _ in
            await extractor(url)
        })
    }

    private nonisolated static func load(
        request: WaveformAsyncLoadRequest,
        extractor: @escaping @Sendable (
            URL,
            (@Sendable (WaveformPeakResult) -> Void)?,
            @escaping @Sendable (Double) -> Void
        ) async -> WaveformPeakResult
    ) -> Task<WaveformAsyncLoadResult, Never> {
        Task(priority: .utility) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(for: request, startedAt: start)
            }

            let cacheLookup = await cachedWaveformLookup(for: request)
            if Task.isCancelled {
                return cancelledResult(
                    for: request,
                    startedAt: start,
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }
            if cacheLookup.isStale {
                return cancelledResult(
                    for: request,
                    startedAt: start,
                    cacheSource: "stale_rejected",
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }
            if let cached = cacheLookup.cached {
                let cachedResult = makeResult(
                    for: request,
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source,
                    cacheDiagnostics: cached.cacheDiagnostics
                )
                guard request.refreshesCachedResult else {
                    return cachedResult
                }
                publishCachedPreview(cachedResult)
            }

            let partialProgress = WaveformPartialProgressPublisher(
                requestID: request.requestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                startedAt: start
            )

            guard let cacheKey = cacheKey(for: request.url) else {
                let waveform = await extractor(
                    request.url,
                    partialProgress.publish,
                    progressFractionPublisher(
                        requestID: request.requestID
                    )
                )
                if Task.isCancelled {
                    partialProgress.cancel()
                    return cancelledResult(for: request, startedAt: start)
                }
                partialProgress.finish()
                return makeResult(
                    for: request,
                    waveform: waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(
                for: cacheKey,
                progressHandler: partialProgress.publish,
                progressFractionHandler: progressFractionPublisher(
                    requestID: request.requestID
                )
            ) { sharedProgress, sharedProgressFraction in
                await extractor(
                    request.url,
                    sharedProgress,
                    sharedProgressFraction
                )
            }
            guard let sharedCompletion = await awaitSharedWaveform(
                sharedTask
            ) else {
                partialProgress.cancel()
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(
                    for: sharedTask
                )
                return cancelledResult(
                    for: request,
                    startedAt: start,
                    cacheDiagnostics: cacheLookup.diagnostics
                        .merging(extractionDiagnostics(for: sharedTask))
                )
            }
            let completionDiagnostics = cacheLookup.diagnostics
                .merging(extractionDiagnostics(for: sharedTask))
                .merging(sharedCompletion.diagnostics)
            if sharedCompletion.isStale {
                partialProgress.cancel()
                return cancelledResult(
                    for: request,
                    startedAt: start,
                    cacheSource: "stale_rejected",
                    cacheDiagnostics: completionDiagnostics
                )
            }
            if Task.isCancelled {
                partialProgress.cancel()
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(
                    for: request,
                    startedAt: start,
                    cacheDiagnostics: completionDiagnostics
                )
            }
            partialProgress.finish()
            return makeResult(
                for: request,
                waveform: sharedCompletion.waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheDiagnostics: completionDiagnostics
            )
        }
    }

    /// Posts the lightweight "NN%" fraction directly from the decode thread.
    /// No payload copy and no detached task: the extractor throttles calls to
    /// about 1%/250ms, and main-queue observers hop via their observer queue.
    /// Internal so the combined waveform+VAD loader posts the same
    /// notification shape for its single-reader extraction.
    nonisolated static func progressFractionPublisher(
        requestID: UUID
    ) -> @Sendable (Double) -> Void {
        let startedAt = DiagnosticsClock.now()
        return { fraction in
            NotificationCenter.default.post(
                name: WaveformAsyncLoadProgressNotification.name,
                object: nil,
                userInfo: [
                    WaveformAsyncLoadProgressNotification.requestIDKey: requestID,
                    WaveformAsyncLoadProgressNotification.fractionKey: fraction,
                    WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey:
                        elapsedMilliseconds(since: startedAt),
                    WaveformAsyncLoadProgressNotification.kindKey:
                        WaveformAsyncLoadProgressNotification.progressFractionKind
                ]
            )
        }
    }

    private nonisolated static func publishCachedPreview(
        _ result: WaveformAsyncLoadResult
    ) {
        NotificationCenter.default.post(
            name: WaveformAsyncLoadProgressNotification.name,
            object: nil,
            userInfo: [
                WaveformAsyncLoadProgressNotification.requestIDKey: result.requestID,
                WaveformAsyncLoadProgressNotification.waveformKey: result.waveform,
                WaveformAsyncLoadProgressNotification.cacheKey: result.cache,
                WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey:
                    result.elapsedMilliseconds,
                WaveformAsyncLoadProgressNotification.kindKey:
                    WaveformAsyncLoadProgressNotification.cachedPreviewKind
            ]
        )
    }

    nonisolated static func makeResult(
        for request: WaveformAsyncLoadRequest,
        waveform: WaveformPeakResult,
        elapsedMilliseconds: Int,
        cacheHit: Bool = false,
        cacheSource: String = "extracted",
        cacheDiagnostics: WaveformPeakCacheDiagnostics = .empty
    ) -> WaveformAsyncLoadResult {
        makeResult(
            requestID: request.requestID,
            sourceID: request.sourceID,
            durationHint: request.durationHint,
            fps: request.fps,
            waveform: waveform,
            elapsedMilliseconds: elapsedMilliseconds,
            cacheHit: cacheHit,
            cacheSource: cacheSource,
            cacheDiagnostics: cacheDiagnostics
        )
    }

    nonisolated static func makeResult(
        requestID: UUID,
        sourceID: String,
        durationHint: TimeInterval?,
        fps: Double,
        waveform: WaveformPeakResult,
        elapsedMilliseconds: Int,
        cacheHit: Bool = false,
        cacheSource: String = "extracted",
        cacheDiagnostics: WaveformPeakCacheDiagnostics = .empty
    ) -> WaveformAsyncLoadResult {
        let measuredDiagnostics = cacheDiagnostics.merging(
            .executionSample()
        )
        let duration = durationHint.flatMap { $0 > 0 ? $0 : nil } ?? waveform.duration
        let cache = WaveformLowResolutionCache.build(
            peaks: waveform.waveform,
            duration: duration,
            fps: fps,
            sourceID: sourceID
        )
        return WaveformAsyncLoadResult(
            requestID: requestID,
            waveform: waveform,
            cache: cache,
            elapsedMilliseconds: max(0, elapsedMilliseconds),
            isCancelled: false,
            cacheHit: cacheHit,
            cacheSource: cacheSource,
            cacheDiagnostics: measuredDiagnostics
        )
    }

    private nonisolated static func cancelledResult(
        for request: WaveformAsyncLoadRequest,
        startedAt: CFTimeInterval,
        cacheSource: String = "cancelled",
        cacheDiagnostics: WaveformPeakCacheDiagnostics = .empty
    ) -> WaveformAsyncLoadResult {
        cancelledResult(
            requestID: request.requestID,
            durationHint: request.durationHint,
            startedAt: startedAt,
            cacheSource: cacheSource,
            cacheDiagnostics: cacheDiagnostics
        )
    }

    private nonisolated static func cancelledResult(
        requestID: UUID,
        durationHint: TimeInterval?,
        startedAt: CFTimeInterval,
        cacheSource: String = "cancelled",
        cacheDiagnostics: WaveformPeakCacheDiagnostics = .empty
    ) -> WaveformAsyncLoadResult {
        WaveformAsyncLoadResult(
            requestID: requestID,
            waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
            cache: .empty,
            elapsedMilliseconds: elapsedMilliseconds(since: startedAt),
            isCancelled: true,
            cacheHit: false,
            cacheSource: cacheSource,
            cacheDiagnostics: cacheDiagnostics
        )
    }

    private nonisolated static func elapsedMilliseconds(since start: CFTimeInterval) -> Int {
        DiagnosticsClock.elapsedMillisecondsInt(since: start)
    }

    private nonisolated static func awaitSharedWaveform(
        _ sharedTask: WaveformAsyncPeakMemoizer.SharedTask
    ) async -> WaveformAwaitedSharedCompletion? {
        guard let completion = await sharedTask.completionRelay.value(
            waiterID: sharedTask.waiterID
        ) else {
            return nil
        }
        switch completion {
        case .completed(
            let waveform,
            var diagnostics,
            let persistenceOwnerWaiterID
        ):
            if persistenceOwnerWaiterID != sharedTask.waiterID {
                // The commit is a shared success, but its write-cost fields
                // belong to exactly one request row. Joined waiters still get
                // the same terminal verdict and shared extraction identity.
                diagnostics.persistenceWriteOwner = false
                diagnostics.memoryResultStored = false
                diagnostics.diskResultStored = false
                diagnostics.diskWriteBytes = 0
                diagnostics.diskWriteElapsedMilliseconds = 0
                diagnostics.diskEncodeElapsedMilliseconds = 0
                diagnostics.diskPruneElapsedMilliseconds = 0
                diagnostics.diskPrunedFileCount = 0
                diagnostics.diskPrunedBytes = 0
            }
            return WaveformAwaitedSharedCompletion(
                waveform: waveform,
                diagnostics: diagnostics,
                isStale: false
            )
        case .stale(let diagnostics):
            return WaveformAwaitedSharedCompletion(
                waveform: WaveformPeakResult(waveform: [], duration: 0),
                diagnostics: diagnostics,
                isStale: true
            )
        }
    }

    private nonisolated static func extractionDiagnostics(
        for sharedTask: WaveformAsyncPeakMemoizer.SharedTask
    ) -> WaveformPeakCacheDiagnostics {
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        diagnostics.inFlightExtractionCount =
            sharedTask.inFlightExtractionCount
        diagnostics.joinedExistingExtraction =
            sharedTask.joinedExistingExtraction
        diagnostics.sharedExtractionID =
            sharedTask.extractionID.uuidString
        return diagnostics
    }

    private nonisolated static func cachedWaveformLookup(
        for request: WaveformAsyncLoadRequest
    ) async -> WaveformCachedPeakLookup {
        guard let cacheKey = cacheKey(for: request.url) else {
            return .unavailable
        }
        return await cachedWaveformLookup(for: cacheKey)
    }

    private nonisolated static func cachedWaveformLookup(
        for request: WaveformAsyncAssetLoadRequest
    ) async -> WaveformCachedPeakLookup {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return .unavailable
        }
        return await cachedWaveformLookup(for: cacheKey)
    }

    private nonisolated static func cachedWaveformLookup(
        for cacheKey: String
    ) async -> WaveformCachedPeakLookup {
        let memoryLookup = await WaveformAsyncPeakMemoizer.shared.lookup(
            for: cacheKey
        )
        guard WaveformAsyncPeakMemoizer.shared.isPurgeEpochCurrent(
            memoryLookup.purgeEpoch
        ) else {
            var diagnostics = memoryLookup.diagnostics
            diagnostics.staleResultRejected = true
            return WaveformCachedPeakLookup(
                cached: nil,
                diagnostics: diagnostics,
                isStale: true
            )
        }
        if let cached = memoryLookup.result {
            return WaveformCachedPeakLookup(
                cached: WaveformCachedPeakResult(
                    waveform: cached,
                    source: "memory",
                    cacheDiagnostics: memoryLookup.diagnostics
                ),
                diagnostics: memoryLookup.diagnostics,
                isStale: false
            )
        }
        let diskLookup = WaveformPeakDiskCache.loadWithDiagnostics(for: cacheKey)
        let lookupDiagnostics = memoryLookup.diagnostics
            .merging(diskLookup.diagnostics)
        guard let persisted = diskLookup.result else {
            guard WaveformAsyncPeakMemoizer.shared.isPurgeEpochCurrent(
                memoryLookup.purgeEpoch
            ) else {
                var diagnostics = lookupDiagnostics
                diagnostics.staleResultRejected = true
                return WaveformCachedPeakLookup(
                    cached: nil,
                    diagnostics: diagnostics,
                    isStale: true
                )
            }
            return WaveformCachedPeakLookup(
                cached: nil,
                diagnostics: lookupDiagnostics,
                isStale: false
            )
        }
        let promotion = await WaveformAsyncPeakMemoizer.shared
            .promotePersistedResultIfCurrent(
                persisted,
                for: cacheKey,
                expectedPurgeEpoch: memoryLookup.purgeEpoch
            )
        let diagnostics = lookupDiagnostics.merging(promotion.diagnostics)
        guard promotion.accepted else {
            return WaveformCachedPeakLookup(
                cached: nil,
                diagnostics: diagnostics,
                isStale: true
            )
        }
        return WaveformCachedPeakLookup(
            cached: WaveformCachedPeakResult(
                waveform: persisted,
                source: "disk",
                cacheDiagnostics: diagnostics
            ),
            diagnostics: diagnostics,
            isStale: false
        )
    }

    private nonisolated static func resolvedCacheKey(
        for request: WaveformAsyncAssetLoadRequest
    ) -> String? {
        if let cacheKey = request.cacheKey, !cacheKey.isEmpty {
            return memoizedCacheKey(base: cacheKey)
        }
        return nil
    }

    private nonisolated static func cacheKey(for url: URL) -> String? {
        let fileURL = url.standardizedFileURL
        guard fileURL.isFileURL else {
            return nil
        }
        // URL resource values can retain old metadata. A fresh stat also keeps
        // subsecond changes and detects an in-place rewrite whose mtime was
        // restored, without reading a multi-gigabyte source on the edit path.
        guard let stamp = try? TaptionFileChangeStamp.read(at: fileURL) else { return nil }
        return memoizedCacheKey(base: [
            "file_stat_v1",
            fileURL.path,
            stamp.token
        ].joined(separator: "|"))
    }

    private nonisolated static func memoizedCacheKey(
        base: String
    ) -> String {
        "timeline_pts_v2|\(base)"
    }

    /// The canonical original-media identity key the disk/memory caches use for a
    /// plain file source — fresh filesystem identity and change metadata,
    /// never a cut list or NLE composition. Exposed so the project-bundled
    /// waveform asset can fingerprint by original media identity: a pure
    /// split/reorder/trim of that one source keeps the same key, while a genuine
    /// media rewrite/replacement rekeys even when size and mtime are retained.
    /// This is a filesystem change token, not a proof of full content equality;
    /// external providers that do not maintain change metadata need separate proof.
    nonisolated static func canonicalMediaCacheKey(for url: URL) -> String? {
        cacheKey(for: url)
    }

    /// Seeds the shared memory + disk peak caches with a waveform that was
    /// produced without decoding (source-domain derived assembly), under the
    /// same key an extraction for `cacheKey` would have written. A later
    /// request with the identical composition signature — undo/redo, or a
    /// reopen while the process is still warm — then hits the cache instead of
    /// re-deriving. Peak counts above the persistence cap are refused (and
    /// logged) by the disk store, exactly as an extracted result of the same
    /// size would be.
    nonisolated static func storeDerivedResult(
        _ result: WaveformPeakResult,
        for cacheKey: String
    ) {
        guard !cacheKey.isEmpty, !result.waveform.isEmpty else { return }
        let memoKey = memoizedCacheKey(base: cacheKey)
        let memoizer = WaveformAsyncPeakMemoizer.shared
        let reservedPurgeEpoch = memoizer.purgeEpochSnapshot()
        Task.detached(priority: .utility) {
            let promotion = await memoizer.promotePersistedResultIfCurrent(
                result,
                for: memoKey,
                expectedPurgeEpoch: reservedPurgeEpoch
            )
            guard promotion.accepted,
                  memoizer.isPurgeEpochCurrent(reservedPurgeEpoch) else {
                return
            }
            let preparedStore = WaveformPeakDiskCache.prepareStore(
                result,
                for: memoKey,
                extractionID: UUID(),
                shouldCancel: {
                    Task.isCancelled
                        || !memoizer.isPurgeEpochCurrent(
                            reservedPurgeEpoch
                        )
                }
            )
            _ = await memoizer.commitPreparedDerivedResultIfCurrent(
                preparedStore,
                expectedPurgeEpoch: reservedPurgeEpoch
            )
        }
    }

    nonisolated static func resetWaveformPeakCachesForTesting(includeDisk: Bool = true) async {
        await purgeMemoryCaches()
        if includeDisk {
            WaveformPeakDiskCache.removeAll()
        }
    }

    nonisolated static func purgeMemoryCaches() async {
        await shedMemoryCaches(.purgeAll)
    }

    nonisolated static func shedMemoryCaches(
        _ level: AdaptiveCacheSheddingLevel
    ) async {
        await WaveformAsyncPeakMemoizer.shared.shedMemory(level)
        await WaveformSpeechRegionCombinedMemoizer.shared.shedMemory(level)
    }
}
