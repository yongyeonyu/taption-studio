import AVFoundation
import Foundation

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
    var diskWriteBytes = 0
    var diskWriteElapsedMilliseconds = 0
    var diskPrunedFileCount = 0
    var diskPrunedBytes = 0
    var diskIOFailed = false
    var diskWriteRejected = false
    var inFlightExtractionCount = 0
    var joinedExistingExtraction = false
    var staleResultRejected = false
    var completedResultStored = false
    var cacheWorkMainThread = false
    var cacheTaskPriorityRawValue = -1

    static let empty = WaveformPeakCacheDiagnostics()

    static func executionSample() -> WaveformPeakCacheDiagnostics {
        var result = WaveformPeakCacheDiagnostics()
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
        result.diskWriteBytes += other.diskWriteBytes
        result.diskWriteElapsedMilliseconds += other.diskWriteElapsedMilliseconds
        result.diskPrunedFileCount += other.diskPrunedFileCount
        result.diskPrunedBytes += other.diskPrunedBytes
        result.diskIOFailed = diskIOFailed || other.diskIOFailed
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
        result.completedResultStored = completedResultStored
            || other.completedResultStored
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
            "disk_write_bytes": .int(diskWriteBytes),
            "disk_write_elapsed_ms": .int(diskWriteElapsedMilliseconds),
            "disk_pruned_file_count": .int(diskPrunedFileCount),
            "disk_pruned_bytes": .int(diskPrunedBytes),
            "disk_io_failed": .bool(diskIOFailed),
            "disk_write_rejected": .bool(diskWriteRejected),
            "in_flight_extraction_count": .int(inFlightExtractionCount),
            "joined_existing_extraction": .bool(joinedExistingExtraction),
            "stale_result_rejected": .bool(staleResultRejected),
            "completed_result_stored": .bool(completedResultStored),
            "cache_work_main_thread": .bool(cacheWorkMainThread),
            "cache_task_priority_raw": .int(cacheTaskPriorityRawValue)
        ]
    }
}

actor WaveformAsyncPeakMemoizer {
    static let shared = WaveformAsyncPeakMemoizer()
    private static let maxEntries = 8
    private let byteLimitProvider: @Sendable () -> Int

    struct SharedTask: Sendable {
        let key: String
        let extractionID: UUID
        let waiterID: UUID
        let task: Task<WaveformPeakResult, Never>
        let inFlightExtractionCount: Int
        let joinedExistingExtraction: Bool
    }

    struct Lookup: Sendable {
        let result: WaveformPeakResult?
        let diagnostics: WaveformPeakCacheDiagnostics
    }

    private struct InFlightExtraction {
        let id: UUID
        let task: Task<WaveformPeakResult, Never>
        var waiterIDs: Set<UUID>
        var didStoreResult: Bool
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
            return Lookup(result: result, diagnostics: diagnostics)
        }
        diagnostics.memoryCacheMiss = true
        diagnostics.memorySnapshotRecorded = true
        diagnostics.memoryResidentBytes = residentByteCount
        diagnostics.memoryEntryCount = storage.count
        diagnostics.inFlightExtractionCount = inFlight.count
        return Lookup(result: nil, diagnostics: diagnostics)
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
        return diagnostics
    }

    func shedMemory(_ level: AdaptiveCacheSheddingLevel) {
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
            inFlight.values.forEach { $0.task.cancel() }
            inFlight.removeAll()
        }
    }

    func extractionTask(
        for key: String,
        create: @escaping @Sendable () async -> WaveformPeakResult
    ) -> SharedTask {
        let waiterID = UUID()
        if var existing = inFlight[key] {
            existing.waiterIDs.insert(waiterID)
            inFlight[key] = existing
            return SharedTask(
                key: key,
                extractionID: existing.id,
                waiterID: waiterID,
                task: existing.task,
                inFlightExtractionCount: inFlight.count,
                joinedExistingExtraction: true
            )
        }
        let extractionID = UUID()
        let task = Task(priority: .utility) {
            await create()
        }
        inFlight[key] = InFlightExtraction(
            id: extractionID,
            task: task,
            waiterIDs: [waiterID],
            didStoreResult: false
        )
        return SharedTask(
            key: key,
            extractionID: extractionID,
            waiterID: waiterID,
            task: task,
            inFlightExtractionCount: inFlight.count,
            joinedExistingExtraction: false
        )
    }

    func cancelWaiter(for sharedTask: SharedTask) {
        guard var existing = inFlight[sharedTask.key], existing.id == sharedTask.extractionID else {
            return
        }
        existing.waiterIDs.remove(sharedTask.waiterID)
        guard existing.waiterIDs.isEmpty else {
            inFlight[sharedTask.key] = existing
            return
        }
        inFlight.removeValue(forKey: sharedTask.key)
        existing.task.cancel()
    }

    @discardableResult
    func storeCompletedResult(
        _ result: WaveformPeakResult,
        for sharedTask: SharedTask
    ) -> WaveformPeakCacheDiagnostics {
        guard var existing = inFlight[sharedTask.key],
              existing.id == sharedTask.extractionID,
              existing.waiterIDs.contains(sharedTask.waiterID) else {
            var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
            diagnostics.staleResultRejected = true
            diagnostics.inFlightExtractionCount = inFlight.count
            return diagnostics
        }
        var diagnostics: WaveformPeakCacheDiagnostics
        if existing.didStoreResult {
            diagnostics = WaveformPeakCacheDiagnostics.executionSample()
            diagnostics.memorySnapshotRecorded = true
            diagnostics.memoryResidentBytes = residentByteCount
            diagnostics.memoryEntryCount = storage.count
        } else {
            diagnostics = store(result, for: sharedTask.key)
            diagnostics.completedResultStored = true
            existing.didStoreResult = true
        }
        existing.waiterIDs.remove(sharedTask.waiterID)
        if existing.waiterIDs.isEmpty {
            inFlight.removeValue(forKey: sharedTask.key)
        } else {
            inFlight[sharedTask.key] = existing
        }
        diagnostics.inFlightExtractionCount = inFlight.count
        diagnostics.joinedExistingExtraction =
            sharedTask.joinedExistingExtraction
        return diagnostics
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
}

private nonisolated struct WaveformCachedPeakResult: Sendable {
    let waveform: WaveformPeakResult
    let source: String
    let cacheDiagnostics: WaveformPeakCacheDiagnostics
}

private nonisolated struct WaveformCachedPeakLookup: Sendable {
    let cached: WaveformCachedPeakResult?
    let diagnostics: WaveformPeakCacheDiagnostics

    static let unavailable = WaveformCachedPeakLookup(
        cached: nil,
        diagnostics: .empty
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
        maximumPeakCount: Int
    ) -> Data? {
        guard !result.waveform.isEmpty,
              result.waveform.count <= maximumPeakCount,
              result.duration.isFinite,
              result.duration > 0
        else {
            return nil
        }

        let persistedPeaks = result.waveform.map { peak -> Float in
            guard peak.isFinite else { return Float(0) }
            return max(Float(0), min(Float(1), abs(peak)))
        }
        let header = Header(
            schema: schema,
            key: key,
            duration: result.duration,
            peakCount: persistedPeaks.count
        )
        guard let headerData = try? JSONEncoder().encode(header) else {
            return nil
        }

        var data = Data()
        data.reserveCapacity(
            magic.count + MemoryLayout<UInt32>.size + headerData.count + persistedPeaks.count * MemoryLayout<UInt32>.size
        )
        data.append(magic)
        WaveformCacheByteCodec.appendUInt32(UInt32(headerData.count), to: &data)
        data.append(headerData)
        for peak in persistedPeaks {
            WaveformCacheByteCodec.appendUInt32(peak.bitPattern, to: &data)
        }
        return data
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
    /// Persistence bound, not the display downsample bound. Using
    /// `WaveformPeaks.maxDisplayPoints` here silently capped the cache at 16m40s
    /// of media and re-decoded everything longer on every launch.
    static let maximumPeakCount = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount

    struct Lookup: Sendable {
        let result: WaveformPeakResult?
        let diagnostics: WaveformPeakCacheDiagnostics
    }

    static func loadWithDiagnostics(for key: String) -> Lookup {
        let start = DiagnosticsClock.now()
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
        guard let url = files.fileURL(for: key) else {
            diagnostics.diskCacheMiss = true
            diagnostics.diskIOFailed = true
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(since: start)
            return Lookup(result: nil, diagnostics: diagnostics)
        }
        do {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            diagnostics.diskReadBytes = data.count
            guard let result = WaveformPeakBinaryCodec.decode(
                data,
                expectedKey: key,
                schema: schema,
                maximumPeakCount: maximumPeakCount
            ) else {
                diagnostics.diskCacheMiss = true
                diagnostics.diskIOFailed = true
                diagnostics.diskReadElapsedMilliseconds =
                    DiagnosticsClock.elapsedMillisecondsInt(since: start)
                return Lookup(result: nil, diagnostics: diagnostics)
            }
            files.touch(url)
            diagnostics.diskCacheHit = true
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(since: start)
            return Lookup(result: result, diagnostics: diagnostics)
        } catch {
            // A missing entry is a normal cache miss, while any other mapped
            // read failure remains visible in the same bounded result row.
            diagnostics.diskCacheMiss = true
            diagnostics.diskIOFailed = (error as NSError).code
                != NSFileReadNoSuchFileError
            diagnostics.diskReadElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(since: start)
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
        let start = DiagnosticsClock.now()
        var diagnostics = WaveformPeakCacheDiagnostics.executionSample()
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
            diagnostics.diskWriteElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(since: start)
            return diagnostics
        }
        guard let url = files.fileURL(for: key),
              let directory = files.directoryURL,
              let data = WaveformPeakBinaryCodec.encode(
                  result,
                  key: key,
                  schema: schema,
                  maximumPeakCount: maximumPeakCount
              )
        else {
            diagnostics.diskWriteRejected = true
            diagnostics.diskWriteElapsedMilliseconds =
                DiagnosticsClock.elapsedMillisecondsInt(since: start)
            return diagnostics
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            diagnostics.diskWriteBytes = data.count
            let pruneResult = files.prune(in: directory)
            diagnostics.diskPrunedFileCount = pruneResult.removedFileCount
            diagnostics.diskPrunedBytes = pruneResult.removedByteCount
        } catch {
            try? FileManager.default.removeItem(at: url)
            diagnostics.diskIOFailed = true
        }
        diagnostics.diskWriteElapsedMilliseconds =
            DiagnosticsClock.elapsedMillisecondsInt(since: start)
        return diagnostics
    }

    static func removeAll() {
        files.removeAll()
    }
}

nonisolated enum WaveformLoadState: Equatable, Sendable {
    case idle
    case loading(requestID: UUID)
    case loaded(requestID: UUID, peakCount: Int, cacheLevelCount: Int)
    case empty(requestID: UUID)
    case cancelled(requestID: UUID)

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
        case .idle, .loading, .cancelled:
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

enum WaveformAsyncLoader {
    nonisolated static func load(request: WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        let fractionPublisher = progressFractionPublisher(requestID: request.requestID)
        return load(request: request, extractor: { url, progressHandler in
            await AudioWaveformExtractor.load(
                from: url,
                framesPerSecondHint: request.fps,
                progressHandler: request.publishesProgress ? progressHandler : nil,
                progressFractionHandler: fractionPublisher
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

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let waveform = await AudioWaveformExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    priorityFrameWindow: request.priorityFrameWindow,
                    progressHandler: request.publishesProgress ? progressPublisher(
                        requestID: request.requestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        startedAt: start
                    ) : nil,
                    progressFractionHandler: progressFractionPublisher(
                        requestID: request.requestID
                    )
                )
                if Task.isCancelled {
                    return cancelledResult(
                        requestID: request.requestID,
                        durationHint: request.durationHint,
                        startedAt: start
                    )
                }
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

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(for: cacheKey) {
                await AudioWaveformExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    priorityFrameWindow: request.priorityFrameWindow,
                    progressHandler: request.publishesProgress ? progressPublisher(
                        requestID: request.requestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        startedAt: start
                    ) : nil,
                    progressFractionHandler: progressFractionPublisher(
                        requestID: request.requestID
                    )
                )
            }
            let waveform = await awaitSharedWaveform(sharedTask)
            if Task.isCancelled {
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start
                )
            }
            let memoryStoreDiagnostics = await WaveformAsyncPeakMemoizer.shared
                .storeCompletedResult(waveform, for: sharedTask)
            let diskStoreDiagnostics = memoryStoreDiagnostics
                .completedResultStored
                ? WaveformPeakDiskCache.store(waveform, for: sharedTask.key)
                : .empty
            return makeResult(
                requestID: request.requestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheDiagnostics: cacheLookup.diagnostics
                    .merging(extractionDiagnostics(for: sharedTask))
                    .merging(memoryStoreDiagnostics)
                    .merging(diskStoreDiagnostics)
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
            guard let cached = cacheLookup.cached,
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
        load(request: request, extractor: { url, _ in
            await extractor(url)
        })
    }

    private nonisolated static func load(
        request: WaveformAsyncLoadRequest,
        extractor: @escaping @Sendable (
            URL,
            @escaping @Sendable (WaveformPeakResult) -> Void
        ) async -> WaveformPeakResult
    ) -> Task<WaveformAsyncLoadResult, Never> {
        Task(priority: .utility) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(for: request, startedAt: start)
            }

            let cacheLookup = await cachedWaveformLookup(for: request)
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

            guard let cacheKey = cacheKey(for: request.url) else {
                let waveform = await extractor(
                    request.url,
                    progressPublisher(
                        requestID: request.requestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        startedAt: start
                    )
                )
                if Task.isCancelled {
                    return cancelledResult(for: request, startedAt: start)
                }
                return makeResult(
                    for: request,
                    waveform: waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheDiagnostics: cacheLookup.diagnostics
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(for: cacheKey) {
                await extractor(
                    request.url,
                    progressPublisher(
                        requestID: request.requestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        startedAt: start
                    )
                )
            }
            let waveform = await awaitSharedWaveform(sharedTask)
            if Task.isCancelled {
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(for: request, startedAt: start)
            }
            let memoryStoreDiagnostics = await WaveformAsyncPeakMemoizer.shared
                .storeCompletedResult(waveform, for: sharedTask)
            let diskStoreDiagnostics = memoryStoreDiagnostics
                .completedResultStored
                ? WaveformPeakDiskCache.store(waveform, for: sharedTask.key)
                : .empty
            return makeResult(
                for: request,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheDiagnostics: cacheLookup.diagnostics
                    .merging(extractionDiagnostics(for: sharedTask))
                    .merging(memoryStoreDiagnostics)
                    .merging(diskStoreDiagnostics)
            )
        }
    }

    private nonisolated static func progressPublisher(
        requestID: UUID,
        sourceID: String,
        durationHint: TimeInterval?,
        fps: Double,
        startedAt: CFTimeInterval
    ) -> @Sendable (WaveformPeakResult) -> Void {
        { waveform in
            Task.detached(priority: .utility) {
                let duration = durationHint.flatMap { $0 > 0 ? $0 : nil }
                    ?? waveform.duration
                let preparedCache = WaveformLowResolutionCache.build(
                    peaks: waveform.waveform,
                    duration: duration,
                    fps: fps,
                    sourceID: sourceID
                )
                NotificationCenter.default.post(
                    name: WaveformAsyncLoadProgressNotification.name,
                    object: nil,
                    userInfo: [
                        WaveformAsyncLoadProgressNotification.requestIDKey: requestID,
                        WaveformAsyncLoadProgressNotification.waveformKey: waveform,
                        WaveformAsyncLoadProgressNotification.cacheKey: preparedCache,
                        WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey: elapsedMilliseconds(since: startedAt)
                    ]
                )
            }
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
            cacheDiagnostics: cacheDiagnostics
        )
    }

    private nonisolated static func cancelledResult(
        for request: WaveformAsyncLoadRequest,
        startedAt: CFTimeInterval
    ) -> WaveformAsyncLoadResult {
        cancelledResult(
            requestID: request.requestID,
            durationHint: request.durationHint,
            startedAt: startedAt
        )
    }

    private nonisolated static func cancelledResult(
        requestID: UUID,
        durationHint: TimeInterval?,
        startedAt: CFTimeInterval
    ) -> WaveformAsyncLoadResult {
        WaveformAsyncLoadResult(
            requestID: requestID,
            waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
            cache: .empty,
            elapsedMilliseconds: elapsedMilliseconds(since: startedAt),
            isCancelled: true,
            cacheHit: false,
            cacheSource: "cancelled"
        )
    }

    private nonisolated static func elapsedMilliseconds(since start: CFTimeInterval) -> Int {
        DiagnosticsClock.elapsedMillisecondsInt(since: start)
    }

    private nonisolated static func awaitSharedWaveform(
        _ sharedTask: WaveformAsyncPeakMemoizer.SharedTask
    ) async -> WaveformPeakResult {
        // A cancelled waiter must detach before its shared extraction can populate the cache.
        await withTaskCancellationHandler {
            await sharedTask.task.value
        } onCancel: {
            Task {
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
            }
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
        if let cached = memoryLookup.result {
            return WaveformCachedPeakLookup(
                cached: WaveformCachedPeakResult(
                    waveform: cached,
                    source: "memory",
                    cacheDiagnostics: memoryLookup.diagnostics
                ),
                diagnostics: memoryLookup.diagnostics
            )
        }
        let diskLookup = WaveformPeakDiskCache.loadWithDiagnostics(for: cacheKey)
        let lookupDiagnostics = memoryLookup.diagnostics
            .merging(diskLookup.diagnostics)
        guard let persisted = diskLookup.result else {
            return WaveformCachedPeakLookup(
                cached: nil,
                diagnostics: lookupDiagnostics
            )
        }
        let memoryStoreDiagnostics = await WaveformAsyncPeakMemoizer.shared
            .store(persisted, for: cacheKey)
        let diagnostics = lookupDiagnostics.merging(memoryStoreDiagnostics)
        return WaveformCachedPeakLookup(
            cached: WaveformCachedPeakResult(
                waveform: persisted,
                source: "disk",
                cacheDiagnostics: diagnostics
            ),
            diagnostics: diagnostics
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
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        return memoizedCacheKey(base: [
            "file",
            fileURL.path,
            String(fileSize),
            String(modifiedAt)
        ].joined(separator: "|"))
    }

    private nonisolated static func memoizedCacheKey(
        base: String
    ) -> String {
        "timeline_pts_v2|\(base)"
    }

    /// The canonical original-media identity key the disk/memory caches use for a
    /// plain file source — file identity only (standardized path + byte size +
    /// mtime), never a cut list or NLE composition. Exposed so the project-bundled
    /// waveform asset can fingerprint by original media identity: a pure
    /// split/reorder/trim of that one source keeps the same key, while a genuine
    /// media change (different bytes / mtime) yields a new key that fails closed.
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
        Task.detached(priority: .utility) {
            await WaveformAsyncPeakMemoizer.shared.store(result, for: memoKey)
            WaveformPeakDiskCache.store(result, for: memoKey)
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
