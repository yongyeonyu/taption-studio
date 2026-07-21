import AVFoundation
import CryptoKit
import Foundation

private actor WaveformAsyncPeakMemoizer {
    static let shared = WaveformAsyncPeakMemoizer()
    private static let maxEntries = 8

    struct SharedTask: Sendable {
        let key: String
        let extractionID: UUID
        let waiterID: UUID
        let task: Task<WaveformPeakResult, Never>
    }

    private struct InFlightExtraction {
        let id: UUID
        let task: Task<WaveformPeakResult, Never>
        var waiterIDs: Set<UUID>
    }

    private var storage: [String: WaveformPeakResult] = [:]
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]

    func result(for key: String) -> WaveformPeakResult? {
        guard let result = storage[key] else {
            return nil
        }
        touch(key)
        return result
    }

    func store(_ result: WaveformPeakResult, for key: String) {
        guard !result.waveform.isEmpty else { return }
        storage[key] = result
        touch(key)
        while accessOrder.count > Self.maxEntries {
            let removedKey = accessOrder.removeFirst()
            storage.removeValue(forKey: removedKey)
        }
    }

    func removeAll() {
        storage.removeAll()
        accessOrder.removeAll()
        inFlight.removeAll()
    }

    func storedKeyCountForTesting() -> Int {
        storage.count
    }

    static var maxEntriesForTesting: Int { maxEntries }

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
                task: existing.task
            )
        }
        let extractionID = UUID()
        let task = Task(priority: .userInitiated) {
            await create()
        }
        inFlight[key] = InFlightExtraction(
            id: extractionID,
            task: task,
            waiterIDs: [waiterID]
        )
        return SharedTask(
            key: key,
            extractionID: extractionID,
            waiterID: waiterID,
            task: task
        )
    }

    /// Joins an *already in-flight* extraction as a new waiter without ever
    /// starting one. Returns `nil` when nothing is in flight for the key. The
    /// added waiter keeps the shared extraction alive even if the original
    /// requester cancels, so the source-reuse path can await the same decode
    /// instead of launching a second (composition) decode of the same audio.
    func joinInFlightExtraction(for key: String) -> SharedTask? {
        guard var existing = inFlight[key] else { return nil }
        let waiterID = UUID()
        existing.waiterIDs.insert(waiterID)
        inFlight[key] = existing
        return SharedTask(
            key: key,
            extractionID: existing.id,
            waiterID: waiterID,
            task: existing.task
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

    func storeCompletedResult(_ result: WaveformPeakResult, for sharedTask: SharedTask) {
        guard let existing = inFlight[sharedTask.key], existing.id == sharedTask.extractionID else {
            return
        }
        store(result, for: sharedTask.key)
        inFlight.removeValue(forKey: sharedTask.key)
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}

private struct WaveformCachedPeakResult: Sendable {
    let waveform: WaveformPeakResult
    let source: String
}

private nonisolated enum WaveformPeakDiskCache {
    private static let folderName = "TaptionWaveformPeakCache"
    private static let schema = "taption.waveform.peak_cache.v3.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private static let magic = Data("TPWFPEAK2".utf8)
    private static let fileExtension = "tpwf"
    /// Per-file source-peak ceiling (F10). Decoupled from the 96 000
    /// *display*-downsample cap: canonical long-source peaks are the raw
    /// extractor output (30 min × 96 pps = 172 800 points), which the old
    /// display cap silently refused to persist, forcing a full re-decode on every
    /// warm reopen. 524 288 peaks (~2 MB per file at 4 bytes/point) admits the
    /// canonical 172 800 plus generous headroom while staying inside the bounded
    /// global budget below (≥ 48 files fit in 96 MB, but only 24 are kept).
    static let maximumPeakCount = 524_288
    /// Header-declared density (points/second) must be a plausible extractor
    /// value; anything outside this range is treated as corruption and rejected
    /// (F8). Legacy files carry no density (`nil`) and remain valid.
    static let minimumValidPointsPerSecond = 1
    static let maximumValidPointsPerSecond = 100_000
    private static let maximumStoredFiles = 24
    private static let maximumStoredBytes = 96 * 1024 * 1024

    private struct Header: Codable {
        let schema: String
        let key: String
        let duration: TimeInterval
        let peakCount: Int
        /// Extractor-selected output density persisted alongside the peaks so a
        /// disk-cache hit carries the same explicit `pointsPerSecond` a fresh
        /// extraction would. Optional so pre-existing (legacy) cache files, which
        /// were written without this key, still decode — they resolve to `nil`
        /// and the consumer safely falls back to the density inference.
        let pointsPerSecond: Int?
    }

    static func load(for key: String) -> WaveformPeakResult? {
        guard let url = fileURL(for: key),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.count >= magic.count + MemoryLayout<UInt32>.size,
              data.prefix(magic.count) == magic
        else {
            return nil
        }

        var offset = magic.count
        guard let headerLength = readUInt32(from: data, offset: offset) else { return nil }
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
              header.key == key,
              header.duration.isFinite,
              header.duration > 0,
              header.peakCount > 0,
              header.peakCount <= maximumPeakCount,
              isPointsPerSecondHeaderValid(header),
              data.count >= offset + header.peakCount * MemoryLayout<UInt32>.size
        else {
            return nil
        }

        var peaks: [Float] = []
        peaks.reserveCapacity(header.peakCount)
        for index in 0..<header.peakCount {
            let peakOffset = offset + index * MemoryLayout<UInt32>.size
            guard let rawValue = readUInt32(from: data, offset: peakOffset) else {
                return nil
            }
            let peak = Float(bitPattern: rawValue)
            peaks.append(peak.isFinite ? max(0, min(1, peak)) : 0)
        }

        touch(url)
        return WaveformPeakResult(
            waveform: peaks,
            duration: header.duration,
            pointsPerSecond: header.pointsPerSecond
        )
    }

    /// F8 header validity: a `nil` density is a valid legacy file. A present
    /// density must be positive, in the plausible extractor range, and *coherent*
    /// with the stored `peakCount ≈ duration × pps` (a corrupted density that
    /// disagrees with the peak count is rejected rather than trusted). The
    /// coherence band absorbs the extractor's `ceil` rounding plus a small
    /// fractional slack for composition-derived densities.
    private static func isPointsPerSecondHeaderValid(_ header: Header) -> Bool {
        guard let pps = header.pointsPerSecond else { return true }
        guard pps >= minimumValidPointsPerSecond, pps <= maximumValidPointsPerSecond else {
            return false
        }
        let expected = header.duration * Double(pps)
        let tolerance = max(2.0, expected * 0.02)
        return abs(Double(header.peakCount) - expected) <= tolerance
    }

    static func store(_ result: WaveformPeakResult, for key: String) {
        guard !result.waveform.isEmpty,
              result.waveform.count <= maximumPeakCount,
              result.duration.isFinite,
              result.duration > 0,
              let url = fileURL(for: key),
              let directory = cacheDirectory()
        else {
            return
        }

        let persistedPeaks = result.waveform.map { peak in
            guard peak.isFinite else { return Float(0) }
            return max(Float(0), min(Float(1), abs(peak)))
        }
        let header = Header(
            schema: schema,
            key: key,
            duration: result.duration,
            peakCount: persistedPeaks.count,
            pointsPerSecond: result.pointsPerSecond
        )
        guard let headerData = try? JSONEncoder().encode(header) else {
            return
        }

        var data = Data()
        data.reserveCapacity(
            magic.count + MemoryLayout<UInt32>.size + headerData.count + persistedPeaks.count * MemoryLayout<UInt32>.size
        )
        data.append(magic)
        appendUInt32(UInt32(headerData.count), to: &data)
        data.append(headerData)
        for peak in persistedPeaks {
            appendUInt32(peak.bitPattern, to: &data)
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            prune(in: directory)
        } catch {
            try? FileManager.default.removeItem(at: url)
        }
    }

    static func removeAll() {
        guard let directory = cacheDirectory() else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    private static func cacheDirectory() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private static func fileURL(for key: String) -> URL? {
        cacheDirectory()?.appendingPathComponent(hashedFilename(for: key)).appendingPathExtension(fileExtension)
    }

    /// Test seam: the on-disk path a given key hashes to, so a corruption test can
    /// overwrite the bytes and assert the loader rejects the file.
    static func fileURLForTesting(_ key: String) -> URL? {
        fileURL(for: key)
    }

    private static func hashedFilename(for key: String) -> String {
        let digest = SHA256.hash(data: Data(key.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func touch(_ url: URL) {
        try? FileManager.default.setAttributes(
            [.modificationDate: Date()],
            ofItemAtPath: url.path
        )
    }

    private static func prune(in directory: URL) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        var entries: [(url: URL, modifiedAt: Date, size: Int)] = files.compactMap { url in
            guard url.pathExtension == fileExtension,
                  let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            else {
                return nil
            }
            return (url, values.contentModificationDate ?? .distantPast, values.fileSize ?? 0)
        }
        entries.sort { $0.modifiedAt > $1.modifiedAt }

        var totalBytes = 0
        for (index, entry) in entries.enumerated() {
            totalBytes += max(0, entry.size)
            if index >= maximumStoredFiles || totalBytes > maximumStoredBytes {
                try? FileManager.default.removeItem(at: entry.url)
            }
        }
    }

    private static func appendUInt32(_ value: UInt32, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { buffer in
            data.append(buffer.bindMemory(to: UInt8.self))
        }
    }

    private static func readUInt32(from data: Data, offset: Int) -> UInt32? {
        guard offset >= 0, data.count >= offset + MemoryLayout<UInt32>.size else {
            return nil
        }
        var rawValue: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &rawValue) { buffer in
            data.copyBytes(to: buffer, from: offset..<(offset + MemoryLayout<UInt32>.size))
        }
        return UInt32(littleEndian: rawValue)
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
    /// What the decode counters attribute a real decode of this request to (F12).
    /// A file-URL open is the primary source by default.
    let decodeRole: WaveformDecodeRole

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        fps: Double,
        publishesProgress: Bool = true,
        refreshesCachedResult: Bool = false,
        decodeRole: WaveformDecodeRole = .source
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.fps = fps
        self.publishesProgress = publishesProgress
        self.refreshesCachedResult = refreshesCachedResult
        self.decodeRole = decodeRole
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
    /// What the decode counters attribute a real decode of this request to (F12).
    /// The caller tags a primary-source asset `.source` and a composition-audio
    /// fallback `.composition`.
    let decodeRole: WaveformDecodeRole

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double,
        priorityFrameWindow: AudioWaveformExtractor.PriorityFrameWindow? = nil,
        publishesProgress: Bool = true,
        refreshesCachedResult: Bool = false,
        decodeRole: WaveformDecodeRole = .other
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
        self.decodeRole = decodeRole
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
}

nonisolated enum WaveformAsyncLoadProgressNotification {
    nonisolated static let name = Notification.Name("WaveformLoadProgress")
    nonisolated static let requestIDKey = "requestID"
    nonisolated static let waveformKey = "waveform"
    nonisolated static let cacheKey = "cache"
    nonisolated static let elapsedMillisecondsKey = "elapsedMilliseconds"
    nonisolated static let kindKey = "kind"
    nonisolated static let cachedPreviewKind = "cached_preview"
}

/// What kind of media a real waveform decode is extracting, so the process-scoped
/// decode counters can prove a source-reuse A/B directly from the decoder (F12).
nonisolated enum WaveformDecodeRole: String, Sendable {
    /// The primary raw source media itself (file-URL open or the primary-source
    /// asset). Its peaks are what the composition reuse synthesizes from.
    case source
    /// The assembled multisource *composition* audio (the full-decode fallback a
    /// reuse miss/rejection scheduled). With reuse ON this count stays 0.
    case composition
    /// Any other waveform decode with no reuse-relevant identity.
    case other
}

/// Process-scoped decode-execution counters (rev10, F12). Bumped at the *real*
/// extractor boundary — only when a brand-new full audio decode actually starts,
/// never when the memoizer joins an in-flight extraction or a resident / disk
/// cache hit short-circuits it. A device A/B reads these run-scoped counts to
/// prove the reuse claim from the decoder itself rather than from test-runner
/// intent: with source reuse ON, `completed(.composition)` stays 0 while
/// `completed(.source)` is 1; with reuse OFF, `completed(.composition)` is 1.
/// A decode is tens of seconds, so a single lock-guarded bump per boundary is far
/// off any hot path. The ContentViewModel resets these per media-load session so
/// each project-open reports its own counts even if the process is reused.
final class WaveformDecodeCounters: @unchecked Sendable {
    static let shared = WaveformDecodeCounters()

    private let lock = NSLock()
    private var startedByRole: [String: Int] = [:]
    private var completedByRole: [String: Int] = [:]

    func markStarted(_ role: WaveformDecodeRole) {
        lock.lock()
        startedByRole[role.rawValue, default: 0] += 1
        lock.unlock()
    }

    func markCompleted(_ role: WaveformDecodeRole) {
        lock.lock()
        completedByRole[role.rawValue, default: 0] += 1
        lock.unlock()
    }

    func started(_ role: WaveformDecodeRole) -> Int {
        lock.lock(); defer { lock.unlock() }
        return startedByRole[role.rawValue, default: 0]
    }

    func completed(_ role: WaveformDecodeRole) -> Int {
        lock.lock(); defer { lock.unlock() }
        return completedByRole[role.rawValue, default: 0]
    }

    /// Clears all counts so the next media-load session's decodes are counted from
    /// zero. Called on the main actor at `beginMediaLoadSession`.
    func reset() {
        lock.lock()
        startedByRole = [:]
        completedByRole = [:]
        lock.unlock()
    }
}

/// Process-scoped snapshot of the last source-reuse stage timing (source-wait /
/// synthesis / end-to-end, in milliseconds), captured at the real reuse-completion
/// boundary so the run-scoped `nle_waveform_decode_counts` diagnostic can surface
/// the reuse stage costs alongside the decode counts. Reset per media-load session
/// (so a non-reuse open reports zero, not a stale prior reuse). A single
/// lock-guarded write per completed reuse is far off any frame hot path.
final class NLEWaveformReuseTimingSnapshot: @unchecked Sendable {
    static let shared = NLEWaveformReuseTimingSnapshot()

    private let lock = NSLock()
    private var recorded = false
    private var sourceWaitMS = 0
    private var synthesisMS = 0
    private var endToEndMS = 0

    func record(sourceWaitMS: Int, synthesisMS: Int, endToEndMS: Int) {
        lock.lock()
        recorded = true
        self.sourceWaitMS = max(0, sourceWaitMS)
        self.synthesisMS = max(0, synthesisMS)
        self.endToEndMS = max(0, endToEndMS)
        lock.unlock()
    }

    /// (recorded, sourceWaitMS, synthesisMS, endToEndMS). `recorded` is false when
    /// no reuse completed this session — the diagnostic then reports source/synth 0.
    func current() -> (recorded: Bool, sourceWaitMS: Int, synthesisMS: Int, endToEndMS: Int) {
        lock.lock(); defer { lock.unlock() }
        return (recorded, sourceWaitMS, synthesisMS, endToEndMS)
    }

    func reset() {
        lock.lock()
        recorded = false
        sourceWaitMS = 0
        synthesisMS = 0
        endToEndMS = 0
        lock.unlock()
    }
}

enum WaveformAsyncLoader {
    /// Wraps a real extractor invocation so the process-scoped decode counters
    /// bump exactly around an actual decode boundary (F12). Only the branches that
    /// truly run the extractor — a memoizer miss or an un-cacheable request — call
    /// this, so a joined in-flight extraction / resident cache hit is never
    /// counted as a fresh decode.
    private nonisolated static func countingDecode(
        role: WaveformDecodeRole,
        _ body: () async -> WaveformPeakResult
    ) async -> WaveformPeakResult {
        WaveformDecodeCounters.shared.markStarted(role)
        let result = await body()
        WaveformDecodeCounters.shared.markCompleted(role)
        return result
    }

    nonisolated static func load(request: WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        load(request: request, extractor: { url, progressHandler in
            await AudioWaveformExtractor.load(
                from: url,
                framesPerSecondHint: request.fps,
                progressHandler: request.publishesProgress ? progressHandler : nil
            )
        })
    }

    nonisolated static func load(request: WaveformAsyncAssetLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        Task(priority: .userInitiated) {
            let start = Date()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start
                )
            }

            if let cached = await cachedWaveform(for: request) {
                let cachedResult = makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source
                )
                guard request.refreshesCachedResult else {
                    return cachedResult
                }
                publishCachedPreview(cachedResult)
            }

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let waveform = await countingDecode(role: request.decodeRole) {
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
                        ) : nil
                    )
                }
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
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(for: cacheKey) {
                await countingDecode(role: request.decodeRole) {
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
                        ) : nil
                    )
                }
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
            await WaveformAsyncPeakMemoizer.shared.storeCompletedResult(waveform, for: sharedTask)
            WaveformPeakDiskCache.store(waveform, for: sharedTask.key)
            return makeResult(
                requestID: request.requestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start)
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
        Task(priority: .userInitiated) {
            let start = Date()
            if Task.isCancelled {
                return cancelledResult(for: request, startedAt: start)
            }

            if let cached = await cachedWaveform(for: request) {
                let cachedResult = makeResult(
                    for: request,
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source
                )
                guard request.refreshesCachedResult else {
                    return cachedResult
                }
                publishCachedPreview(cachedResult)
            }

            guard let cacheKey = cacheKey(for: request.url) else {
                let waveform = await countingDecode(role: request.decodeRole) {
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
                if Task.isCancelled {
                    return cancelledResult(for: request, startedAt: start)
                }
                return makeResult(
                    for: request,
                    waveform: waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(for: cacheKey) {
                await countingDecode(role: request.decodeRole) {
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
            }
            let waveform = await awaitSharedWaveform(sharedTask)
            if Task.isCancelled {
                await WaveformAsyncPeakMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(for: request, startedAt: start)
            }
            await WaveformAsyncPeakMemoizer.shared.storeCompletedResult(waveform, for: sharedTask)
            WaveformPeakDiskCache.store(waveform, for: sharedTask.key)
            return makeResult(
                for: request,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: start)
            )
        }
    }

    private nonisolated static func progressPublisher(
        requestID: UUID,
        sourceID: String,
        durationHint: TimeInterval?,
        fps: Double,
        startedAt: Date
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
        cacheSource: String = "extracted"
    ) -> WaveformAsyncLoadResult {
        makeResult(
            requestID: request.requestID,
            sourceID: request.sourceID,
            durationHint: request.durationHint,
            fps: request.fps,
            waveform: waveform,
            elapsedMilliseconds: elapsedMilliseconds,
            cacheHit: cacheHit,
            cacheSource: cacheSource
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
        cacheSource: String = "extracted"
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
            cacheSource: cacheSource
        )
    }

    private nonisolated static func cancelledResult(for request: WaveformAsyncLoadRequest, startedAt: Date) -> WaveformAsyncLoadResult {
        cancelledResult(
            requestID: request.requestID,
            durationHint: request.durationHint,
            startedAt: startedAt
        )
    }

    private nonisolated static func cancelledResult(
        requestID: UUID,
        durationHint: TimeInterval?,
        startedAt: Date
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

    private nonisolated static func elapsedMilliseconds(since start: Date) -> Int {
        max(0, Int(Date().timeIntervalSince(start) * 1000))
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

    private nonisolated static func cachedWaveform(
        for request: WaveformAsyncLoadRequest
    ) async -> WaveformCachedPeakResult? {
        guard let cacheKey = cacheKey(for: request.url) else {
            return nil
        }
        return await cachedWaveform(for: cacheKey)
    }

    private nonisolated static func cachedWaveform(
        for request: WaveformAsyncAssetLoadRequest
    ) async -> WaveformCachedPeakResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return nil
        }
        return await cachedWaveform(for: cacheKey)
    }

    private nonisolated static func cachedWaveform(
        for cacheKey: String
    ) async -> WaveformCachedPeakResult? {
        if let cached = await WaveformAsyncPeakMemoizer.shared.result(for: cacheKey) {
            return WaveformCachedPeakResult(waveform: cached, source: "memory")
        }
        guard let persisted = WaveformPeakDiskCache.load(for: cacheKey) else {
            return nil
        }
        await WaveformAsyncPeakMemoizer.shared.store(persisted, for: cacheKey)
        return WaveformCachedPeakResult(waveform: persisted, source: "disk")
    }

    private nonisolated static func resolvedCacheKey(
        for request: WaveformAsyncAssetLoadRequest
    ) -> String? {
        if let cacheKey = request.cacheKey, !cacheKey.isEmpty {
            return memoizedCacheKey(base: cacheKey)
        }
        return nil
    }

    /// The un-memoized file identity base for a URL (path + size + mtime). The
    /// source-reuse path uses this exact base as its `forCacheKey:` argument so a
    /// composition reuse joins the same in-flight extraction the raw source open
    /// started. Single source of truth for `cacheKey(for:)`.
    ///
    /// Exposed (internal) so a file-backed primary source open can store the
    /// identical stable identity in `nlePrimarySourceWaveformCacheKey` (F11): the
    /// composition reuse path re-applies `memoizedCacheKey` to this exact base and
    /// therefore joins the same in-flight decode rather than starting a second one.
    /// Returns `nil` for a non-file URL or an unreadable file, so the caller keeps
    /// its legacy nil-key/`.file` provenance.
    nonisolated static func fileCacheKeyBase(for url: URL) -> String? {
        let fileURL = url.standardizedFileURL
        guard fileURL.isFileURL else {
            return nil
        }
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        return [
            "file",
            fileURL.path,
            String(fileSize),
            String(modifiedAt)
        ].joined(separator: "|")
    }

    private nonisolated static func cacheKey(for url: URL) -> String? {
        fileCacheKeyBase(for: url).map { memoizedCacheKey(base: $0) }
    }

    /// Test hook: the same file-identity base a live source open would use, so a
    /// test can drive `residentOrInFlightSourcePeaks(forCacheKey:)` against a
    /// real in-flight extraction of a temp file.
    nonisolated static func fileCacheKeyBaseForTesting(_ url: URL) -> String? {
        fileCacheKeyBase(for: url)
    }

    private nonisolated static func memoizedCacheKey(
        base: String
    ) -> String {
        "timeline_pts_v2|\(base)"
    }

    /// Source-reuse readiness for a cache key: returns resident peaks if already
    /// extracted, OR — critically — *awaits an in-flight extraction of the same
    /// source* rather than starting a second decode. When a project opens while
    /// the raw source waveform is still being extracted (the common owner case),
    /// this joins that extraction so the composition path never re-decodes the
    /// same audio. Returns `(nil, false)` only on a true miss (neither resident
    /// nor in flight), so the caller then falls back to a full composition
    /// decode. `wasInFlight` is `true` when the peaks came from a joined
    /// in-flight extraction, for bounded diagnostics.
    nonisolated static func residentOrInFlightSourcePeaks(
        forCacheKey cacheKey: String
    ) async -> (peaks: WaveformPeakResult?, wasInFlight: Bool) {
        guard !cacheKey.isEmpty else { return (nil, false) }
        let memoizedKey = memoizedCacheKey(base: cacheKey)
        if let cached = await cachedWaveform(for: memoizedKey)?.waveform {
            return (cached, false)
        }
        guard let sharedTask = await WaveformAsyncPeakMemoizer.shared
            .joinInFlightExtraction(for: memoizedKey) else {
            return (nil, false)
        }
        let waveform = await awaitSharedWaveform(sharedTask)
        guard !waveform.waveform.isEmpty else { return (nil, true) }
        // Memoize the joined result (no-op if the original owner already stored
        // and removed the in-flight entry); this never launches a new decode.
        await WaveformAsyncPeakMemoizer.shared.storeCompletedResult(waveform, for: sharedTask)
        return (waveform, true)
    }

    nonisolated static func resetWaveformPeakCachesForTesting(includeDisk: Bool = true) async {
        await purgeMemoryCaches()
        if includeDisk {
            WaveformPeakDiskCache.removeAll()
        }
    }

    // MARK: - F8/F10 persistent-cache test seams

    /// Persists source peaks to the on-disk cache under `key` (F10), so a test can
    /// prove a canonical 172 800-point long source survives an app restart /
    /// memory purge and reloads with its explicit density intact.
    nonisolated static func storeDiskPeaksForTesting(_ result: WaveformPeakResult, forKey key: String) {
        WaveformPeakDiskCache.store(result, for: key)
    }

    /// Reads source peaks back from the on-disk cache under `key`.
    nonisolated static func loadDiskPeaksForTesting(forKey key: String) -> WaveformPeakResult? {
        WaveformPeakDiskCache.load(for: key)
    }

    /// The on-disk path `key` maps to, so a corruption test can overwrite it.
    nonisolated static func diskCacheFileURLForTesting(forKey key: String) -> URL? {
        WaveformPeakDiskCache.fileURLForTesting(key)
    }

    /// The bounded per-file source-peak ceiling (F10).
    nonisolated static var diskCacheMaximumPeakCountForTesting: Int {
        WaveformPeakDiskCache.maximumPeakCount
    }

    nonisolated static func memoizedStoredKeyCountForTesting() async -> Int {
        await WaveformAsyncPeakMemoizer.shared.storedKeyCountForTesting()
    }

    nonisolated static var memoizerMaxEntriesForTesting: Int {
        WaveformAsyncPeakMemoizer.maxEntriesForTesting
    }

    nonisolated static func purgeMemoryCaches() async {
        await WaveformAsyncPeakMemoizer.shared.removeAll()
        await WaveformSpeechRegionCombinedMemoizer.shared.removeAll()
    }
}
