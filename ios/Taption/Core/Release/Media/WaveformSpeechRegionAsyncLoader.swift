import AVFoundation
import Foundation

actor WaveformAsyncSpeechRegionMemoizer {
    static let shared = WaveformAsyncSpeechRegionMemoizer()
    private static let maxEntries = 8

    struct SharedTask: Sendable {
        let key: String
        let extractionID: UUID
        let waiterID: UUID
        let task: Task<AudioSpeechRegionExtractionResult, Never>
    }

    private struct InFlightExtraction {
        let id: UUID
        let task: Task<AudioSpeechRegionExtractionResult, Never>
        var waiterIDs: Set<UUID>
    }

    private var storage: [String: AudioSpeechRegionExtractionResult] = [:]
    private var entryCosts: [String: Int] = [:]
    private var residentByteCount = 0
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]
    private static let extractionPriority: TaskPriority = .utility

    func shedMemory(_ level: AdaptiveCacheSheddingLevel) {
        enforceByteLimit()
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

    #if DEBUG
    func clear() {
        shedMemory(.purgeAll)
    }

    func waiterCount(for key: String) -> Int {
        inFlight[key]?.waiterIDs.count ?? 0
    }
    #endif

    func result(for key: String) -> AudioSpeechRegionExtractionResult? {
        enforceByteLimit()
        guard let result = storage[key] else {
            return nil
        }
        touch(key)
        return result
    }

    func store(_ result: AudioSpeechRegionExtractionResult, for key: String) {
        guard !result.speechRanges.isEmpty else { return }
        let cost = Self.byteCount(result: result, key: key)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .waveformSpeech
        )
        removeStoredValue(for: key)
        guard cost <= byteLimit else { return }
        storage[key] = result
        entryCosts[key] = cost
        residentByteCount += cost
        touch(key)
        enforceByteLimit(byteLimit: byteLimit)
    }

    func extractionTask(
        for key: String,
        create: @escaping @Sendable () async -> AudioSpeechRegionExtractionResult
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
        let task = Task(priority: Self.extractionPriority) {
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
        _ result: AudioSpeechRegionExtractionResult,
        for sharedTask: SharedTask
    ) -> Bool {
        guard let existing = inFlight[sharedTask.key], existing.id == sharedTask.extractionID else {
            return false
        }
        store(result, for: sharedTask.key)
        inFlight.removeValue(forKey: sharedTask.key)
        return true
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }

    private func enforceByteLimit(byteLimit: Int? = nil) {
        let limit = byteLimit
            ?? AdaptiveCacheByteAllocationPolicy.currentByteLimit(
                for: .waveformSpeech
            )
        while accessOrder.count > Self.maxEntries
                || residentByteCount > max(0, limit),
              let oldest = accessOrder.first {
            removeStoredValue(for: oldest)
        }
    }

    private func removeStoredValue(
        for key: String,
        removesAccessOrder: Bool = true
    ) {
        storage.removeValue(forKey: key)
        residentByteCount = max(
            0,
            residentByteCount - (entryCosts.removeValue(forKey: key) ?? 0)
        )
        if removesAccessOrder {
            accessOrder.removeAll { $0 == key }
        }
    }

    private static func byteCount(
        result: AudioSpeechRegionExtractionResult,
        key: String
    ) -> Int {
        192 + key.utf8.count
            + result.speechRanges.count
                * MemoryLayout<WaveformSpeechRange>.stride
            + result.detectorLabel.utf8.count
            + result.detectorSource.utf8.count
            + result.provenance.estimatedUTF8ByteCount
            + (result.failureDescription?.utf8.count ?? 0)
    }
}

private struct WaveformCachedSpeechRegionResult: Sendable {
    let extraction: AudioSpeechRegionExtractionResult
    let source: String
}

private nonisolated enum WaveformSpeechRegionDiskCache {
    private static let files = WaveformDiskCacheDirectory(
        folderName: "TaptionWaveformSpeechRegionCache",
        fileExtension: "tpvad",
        maximumStoredFiles: 24,
        maximumStoredBytes: 16 * 1024 * 1024
    )
    private static let schema = "taption.waveform.speech_region_disk_cache.v3.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private static let maximumRangeCount = 100_000

    private struct Payload: Codable {
        let schema: String
        let key: String
        let duration: TimeInterval
        let detectorLabel: String
        let detectorSource: String
        let provenance: SpeechAnalysisProvenance
        let speechRanges: [WaveformSpeechRange]
    }

    static func load(for key: String) -> AudioSpeechRegionExtractionResult? {
        guard let url = files.fileURL(for: key),
              let storedPayload = try? files.payload(
                  for: key,
                  maximumExpandedByteCount: files.maximumStoredBytes
              ),
              let payload = try? JSONDecoder().decode(
                  Payload.self,
                  from: storedPayload.data
              ),
              payload.schema == schema,
              payload.key == key,
              payload.duration.isFinite,
              payload.duration > 0,
              !payload.detectorLabel.isEmpty,
              !payload.detectorSource.isEmpty,
              payload.provenance.schema == SpeechAnalysisProvenance.currentSchema,
              !payload.speechRanges.isEmpty,
              payload.speechRanges.count <= maximumRangeCount
        else {
            return nil
        }

        let ranges = sanitizedRanges(payload.speechRanges, duration: payload.duration)
        guard !ranges.isEmpty else {
            return nil
        }

        files.migrateLegacyPayloadIfNeeded(
            storedPayload,
            for: key,
            maximumExpandedByteCount: files.maximumStoredBytes
        )
        files.touch(url)
        return AudioSpeechRegionExtractionResult(
            speechRanges: ranges,
            duration: payload.duration,
            detectorLabel: payload.detectorLabel,
            detectorSource: payload.detectorSource,
            provenance: payload.provenance
        )
    }

    static func store(_ result: AudioSpeechRegionExtractionResult, for key: String) {
        guard result.duration.isFinite,
              result.duration > 0,
              let url = files.fileURL(for: key),
              let directory = files.directoryURL
        else {
            return
        }
        let ranges = sanitizedRanges(result.speechRanges, duration: result.duration)
        guard !ranges.isEmpty,
              ranges.count <= maximumRangeCount
        else {
            return
        }

        let payload = Payload(
            schema: schema,
            key: key,
            duration: result.duration,
            detectorLabel: result.detectorLabel,
            detectorSource: result.detectorSource,
            provenance: result.provenance,
            speechRanges: ranges
        )
        guard let data = try? JSONEncoder().encode(payload),
              data.count <= files.maximumStoredBytes
        else {
            return
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            _ = try files.writeCompressedPayload(
                data,
                to: url,
                maximumExpandedByteCount: files.maximumStoredBytes
            )
            files.prune(in: directory)
        } catch {
            // Caching is an optimisation: the extraction result is already in
            // memory, so a failed write changes nothing except that the next
            // run recomputes. It used to be invisible; log it.
            Self.logCacheWriteFailure(url: url, error: error)
        }
    }

    /// The cache key is deliberately not logged: it embeds the media asset
    /// identifier, which is user content.
    private nonisolated static func logCacheWriteFailure(url: URL, error: Error) {
        AutomationLogger.shared.log(
            "waveform_speech_region_cache_write_failed",
            fields: [
                "status": .string("error"),
                "path": .string(AutomationLogger.pathTail(url)),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    static func removeAll() {
        files.removeAll()
    }

    private static func sanitizedRanges(
        _ ranges: [WaveformSpeechRange],
        duration: TimeInterval
    ) -> [WaveformSpeechRange] {
        guard duration.isFinite, duration > 0 else {
            return []
        }
        var sanitized: [WaveformSpeechRange] = []
        sanitized.reserveCapacity(min(ranges.count, maximumRangeCount))
        for range in ranges.prefix(maximumRangeCount) {
            guard range.start.isFinite,
                  range.end.isFinite
            else {
                continue
            }
            let start = max(0, min(duration, range.start))
            let end = max(0, min(duration, range.end))
            guard end > start else {
                continue
            }
            sanitized.append(WaveformSpeechRange(start: start, end: end))
        }
        return sanitized
    }
}

enum WaveformSpeechRegionLoadState: Equatable, Sendable {
    case idle
    case loading(requestID: UUID, progress: Double)
    case loaded(requestID: UUID, rangeCount: Int, detectorLabel: String)
    case empty(requestID: UUID, detectorLabel: String)
    case cancelled(requestID: UUID)

    var accessibilityValue: String {
        switch self {
        case .idle:
            return "idle"
        case .loading(_, let progress):
            return "loading \(Int((progress * 100).rounded()))%"
        case .loaded(_, let rangeCount, let detectorLabel):
            return "loaded \(rangeCount) ranges \(detectorLabel)"
        case .empty(_, let detectorLabel):
            return "empty \(detectorLabel)"
        case .cancelled:
            return "cancelled"
        }
    }
}

struct WaveformSpeechRegionLoadRequest: Equatable, Sendable {
    let requestID: UUID
    let url: URL
    let sourceID: String
    let durationHint: TimeInterval?
    /// Source frame rate for the frame-grid contract (13/14). Optional and
    /// fail-closed: `nil` keeps the exact unquantized analysis instead of
    /// substituting a default rate that would misalign 60 fps / NTSC sources.
    let fps: Double?
    let sensitivitySettings: WaveformVADSensitivitySettings
    let noiseSuppressionEnabled: Bool
    let fusionStrategy: AudioSpeechRegionFusionStrategy

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        fps: Double? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.fps = fps
        self.sensitivitySettings = sensitivitySettings.normalized
        self.noiseSuppressionEnabled = noiseSuppressionEnabled
        self.fusionStrategy = fusionStrategy
    }
}

struct WaveformSpeechRegionAssetLoadRequest: @unchecked Sendable {
    let requestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    /// See `WaveformSpeechRegionLoadRequest.fps` — optional, fail-closed.
    let fps: Double?
    let sensitivitySettings: WaveformVADSensitivitySettings
    let noiseSuppressionEnabled: Bool
    let fusionStrategy: AudioSpeechRegionFusionStrategy

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) {
        self.requestID = requestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.fps = fps
        self.sensitivitySettings = sensitivitySettings.normalized
        self.noiseSuppressionEnabled = noiseSuppressionEnabled
        self.fusionStrategy = fusionStrategy
    }
}

nonisolated struct WaveformSpeechRegionLoadResult: Equatable, Sendable {
    let requestID: UUID
    let extraction: AudioSpeechRegionExtractionResult
    let elapsedMilliseconds: Int
    let isCancelled: Bool
    let cacheHit: Bool
    let cacheSource: String

    init(
        requestID: UUID,
        extraction: AudioSpeechRegionExtractionResult,
        elapsedMilliseconds: Int,
        isCancelled: Bool,
        cacheHit: Bool = false,
        cacheSource: String = "extracted"
    ) {
        self.requestID = requestID
        self.extraction = extraction
        self.elapsedMilliseconds = elapsedMilliseconds
        self.isCancelled = isCancelled
        self.cacheHit = cacheHit
        self.cacheSource = cacheSource
    }
}

enum WaveformSpeechRegionAsyncLoader {
    nonisolated private static let cacheSchema = "taption.waveform.speech_region_cache.v4.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    nonisolated private static let detectorLabel = "WebRTC VAD (BSD)"
    nonisolated private static let detectorSource = "webrtc_vad_bsd"
    nonisolated private static let extractionPriority: TaskPriority = .utility

    nonisolated static func load(
        request: WaveformSpeechRegionLoadRequest
    ) -> Task<WaveformSpeechRegionLoadResult, Never> {
        load(request: request, extractor: { url in
            await AudioSpeechRegionExtractor.load(
                from: url,
                framesPerSecondHint: request.fps,
                sensitivitySettings: request.sensitivitySettings,
                noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                fusionStrategy: request.fusionStrategy,
                onProgress: { progress in
                    NotificationCenter.default.post(
                        name: Notification.Name("WaveformSpeechRegionLoadProgress"),
                        object: nil,
                        userInfo: [
                            "requestID": request.requestID,
                            "progress": progress
                        ]
                    )
                }
            )
        })
    }

    nonisolated static func load(
        request: WaveformSpeechRegionAssetLoadRequest
    ) -> Task<WaveformSpeechRegionLoadResult, Never> {
        Task(priority: extractionPriority) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    sourceFPS: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    startedAt: start
                )
            }

            if let cached = await cachedSpeechRegions(for: request) {
                return WaveformSpeechRegionLoadResult(
                    requestID: request.requestID,
                    extraction: cached.extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false,
                    cacheHit: true,
                    cacheSource: cached.source
                )
            }

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let extraction = await AudioSpeechRegionExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    onProgress: { progress in
                        NotificationCenter.default.post(
                            name: Notification.Name("WaveformSpeechRegionLoadProgress"),
                            object: nil,
                            userInfo: [
                                "requestID": request.requestID,
                                "progress": progress
                            ]
                        )
                    }
                )
                if Task.isCancelled {
                    return cancelledResult(
                        requestID: request.requestID,
                        durationHint: request.durationHint,
                        sourceFPS: request.fps,
                        sensitivitySettings: request.sensitivitySettings,
                        noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                        fusionStrategy: request.fusionStrategy,
                        startedAt: start
                    )
                }
                return WaveformSpeechRegionLoadResult(
                    requestID: request.requestID,
                    extraction: extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false
                )
            }

            let sharedTask = await WaveformAsyncSpeechRegionMemoizer.shared.extractionTask(for: cacheKey) {
                await AudioSpeechRegionExtractor.load(
                    from: request.asset,
                    framesPerSecondHint: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    onProgress: { progress in
                        NotificationCenter.default.post(
                            name: Notification.Name("WaveformSpeechRegionLoadProgress"),
                            object: nil,
                            userInfo: [
                                "requestID": request.requestID,
                                "progress": progress
                            ]
                        )
                    }
                )
            }
            let extraction = await awaitSharedSpeechRegions(sharedTask)
            if Task.isCancelled {
                await WaveformAsyncSpeechRegionMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    sourceFPS: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    startedAt: start
                )
            }
            let stored = await WaveformAsyncSpeechRegionMemoizer.shared.storeCompletedResult(
                extraction,
                for: sharedTask
            )
            if stored {
                WaveformSpeechRegionDiskCache.store(extraction, for: sharedTask.key)
            }
            return WaveformSpeechRegionLoadResult(
                requestID: request.requestID,
                extraction: extraction,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                isCancelled: false
            )
        }
    }

    nonisolated static func load(
        request: WaveformSpeechRegionLoadRequest,
        extractor: @escaping @Sendable (URL) async -> AudioSpeechRegionExtractionResult
    ) -> Task<WaveformSpeechRegionLoadResult, Never> {
        Task(priority: extractionPriority) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    sourceFPS: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    startedAt: start
                )
            }

            if let cached = await cachedSpeechRegions(for: request) {
                return WaveformSpeechRegionLoadResult(
                    requestID: request.requestID,
                    extraction: cached.extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false,
                    cacheHit: true,
                    cacheSource: cached.source
                )
            }

            guard let cacheKey = cacheKey(
                for: request.url,
                durationHint: request.durationHint,
                sourceFPS: request.fps,
                sensitivitySettings: request.sensitivitySettings,
                noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                fusionStrategy: request.fusionStrategy
            ) else {
                let extraction = await extractor(request.url)
                if Task.isCancelled {
                    return cancelledResult(
                        requestID: request.requestID,
                        durationHint: request.durationHint,
                        sourceFPS: request.fps,
                        sensitivitySettings: request.sensitivitySettings,
                        noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                        fusionStrategy: request.fusionStrategy,
                        startedAt: start
                    )
                }
                return WaveformSpeechRegionLoadResult(
                    requestID: request.requestID,
                    extraction: extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false
                )
            }

            let sharedTask = await WaveformAsyncSpeechRegionMemoizer.shared.extractionTask(for: cacheKey) {
                await extractor(request.url)
            }
            let extraction = await awaitSharedSpeechRegions(sharedTask)
            if Task.isCancelled {
                await WaveformAsyncSpeechRegionMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    sourceFPS: request.fps,
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                    fusionStrategy: request.fusionStrategy,
                    startedAt: start
                )
            }
            let stored = await WaveformAsyncSpeechRegionMemoizer.shared.storeCompletedResult(
                extraction,
                for: sharedTask
            )
            if stored {
                WaveformSpeechRegionDiskCache.store(extraction, for: sharedTask.key)
            }
            return WaveformSpeechRegionLoadResult(
                requestID: request.requestID,
                extraction: extraction,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                isCancelled: false
            )
        }
    }

    private nonisolated static func cancelledResult(
        requestID: UUID,
        durationHint: TimeInterval?,
        sourceFPS: Double?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy,
        startedAt: CFTimeInterval
    ) -> WaveformSpeechRegionLoadResult {
        WaveformSpeechRegionLoadResult(
            requestID: requestID,
            extraction: AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: durationHint ?? 0,
                detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                ),
                detectorSource: AudioSpeechRegionExtractor.detectorSource(
                    noiseSuppressionEnabled: noiseSuppressionEnabled
                ),
                provenance: AudioSpeechRegionExtractor.provenance(
                    sensitivitySettings: sensitivitySettings,
                    noiseSuppressionEnabled: noiseSuppressionEnabled,
                    fusionStrategy: fusionStrategy,
                    sourceFPS: sourceFPS
                )
            ),
            elapsedMilliseconds: elapsedMilliseconds(since: startedAt),
            isCancelled: true,
            cacheHit: false,
            cacheSource: "cancelled"
        )
    }

    private nonisolated static func cachedSpeechRegions(
        for request: WaveformSpeechRegionLoadRequest
    ) async -> WaveformCachedSpeechRegionResult? {
        guard let cacheKey = cacheKey(
            for: request.url,
            durationHint: request.durationHint,
            sourceFPS: request.fps,
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            fusionStrategy: request.fusionStrategy
        ) else {
            return nil
        }
        return await cachedSpeechRegions(for: cacheKey)
    }

    private nonisolated static func cachedSpeechRegions(
        for request: WaveformSpeechRegionAssetLoadRequest
    ) async -> WaveformCachedSpeechRegionResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return nil
        }
        return await cachedSpeechRegions(for: cacheKey)
    }

    private nonisolated static func cachedSpeechRegions(
        for cacheKey: String
    ) async -> WaveformCachedSpeechRegionResult? {
        if let cached = await WaveformAsyncSpeechRegionMemoizer.shared.result(for: cacheKey) {
            return WaveformCachedSpeechRegionResult(extraction: cached, source: "memory")
        }
        guard let persisted = WaveformSpeechRegionDiskCache.load(for: cacheKey) else {
            return nil
        }
        await WaveformAsyncSpeechRegionMemoizer.shared.store(persisted, for: cacheKey)
        return WaveformCachedSpeechRegionResult(extraction: persisted, source: "disk")
    }

    private nonisolated static func resolvedCacheKey(
        for request: WaveformSpeechRegionAssetLoadRequest
    ) -> String? {
        guard let base = request.cacheKey, !base.isEmpty else {
            return nil
        }
        return memoizedCacheKey(
            base: base,
            durationHint: request.durationHint,
            sourceFPS: request.fps,
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            fusionStrategy: request.fusionStrategy
        )
    }

    private nonisolated static func cacheKey(
        for url: URL,
        durationHint: TimeInterval?,
        sourceFPS: Double?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy
    ) -> String? {
        let fileURL = url.standardizedFileURL
        guard fileURL.isFileURL else {
            return nil
        }
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = String(
            format: "%.6f",
            resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0
        )
        let base = [
            "file",
            fileURL.path,
            String(fileSize),
            modifiedAt
        ].joined(separator: "|")
        return memoizedCacheKey(
            base: base,
            durationHint: durationHint,
            sourceFPS: sourceFPS,
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy
        )
    }

    private nonisolated static func memoizedCacheKey(
        base: String,
        durationHint: TimeInterval?,
        sourceFPS: Double?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool,
        fusionStrategy: AudioSpeechRegionFusionStrategy
    ) -> String {
        let duration = Int(((durationHint ?? 0) * 1000).rounded())
        let analysisProvenance = AudioSpeechRegionExtractor.provenance(
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled,
            fusionStrategy: fusionStrategy,
            sourceFPS: sourceFPS
        )
        return [
            cacheSchema,
            base,
            detectorSource,
            detectorLabel,
            sensitivitySettings.cacheKeyComponent,
            analysisProvenance.cacheKeyComponent,
            noiseSuppressionEnabled ? "apm_ns_on" : "apm_ns_off",
            String(duration)
        ].joined(separator: "|")
    }

    private nonisolated static func awaitSharedSpeechRegions(
        _ sharedTask: WaveformAsyncSpeechRegionMemoizer.SharedTask
    ) async -> AudioSpeechRegionExtractionResult {
        // A cancelled waiter must detach before its shared extraction can populate the cache.
        await withTaskCancellationHandler {
            await sharedTask.task.value
        } onCancel: {
            Task {
                await WaveformAsyncSpeechRegionMemoizer.shared.cancelWaiter(for: sharedTask)
            }
        }
    }

    private nonisolated static func elapsedMilliseconds(since start: CFTimeInterval) -> Int {
        DiagnosticsClock.elapsedMillisecondsInt(since: start)
    }

    nonisolated static func resetSpeechRegionCachesForTesting(includeDisk: Bool = true) async {
        await purgeMemoryCaches()
        if includeDisk {
            WaveformSpeechRegionDiskCache.removeAll()
        }
    }

    #if DEBUG
    nonisolated static func inFlightWaiterCountForTesting(
        request: WaveformSpeechRegionLoadRequest
    ) async -> Int {
        guard let key = cacheKey(
            for: request.url,
            durationHint: request.durationHint,
            sourceFPS: request.fps,
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            fusionStrategy: request.fusionStrategy
        ) else {
            return 0
        }
        return await WaveformAsyncSpeechRegionMemoizer.shared.waiterCount(for: key)
    }
    #endif

    nonisolated static func purgeMemoryCaches() async {
        await shedMemoryCaches(.purgeAll)
    }

    nonisolated static func shedMemoryCaches(
        _ level: AdaptiveCacheSheddingLevel
    ) async {
        await WaveformAsyncSpeechRegionMemoizer.shared.shedMemory(level)
    }
}
