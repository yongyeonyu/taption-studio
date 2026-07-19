import AVFoundation
import CryptoKit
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
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]
    private static let extractionPriority: TaskPriority = .utility

    func removeAll() {
        inFlight.values.forEach { $0.task.cancel() }
        storage.removeAll()
        accessOrder.removeAll()
        inFlight.removeAll()
    }

    #if DEBUG
    func clear() {
        removeAll()
    }
    #endif

    func result(for key: String) -> AudioSpeechRegionExtractionResult? {
        guard let result = storage[key] else {
            return nil
        }
        touch(key)
        return result
    }

    func store(_ result: AudioSpeechRegionExtractionResult, for key: String) {
        guard !result.speechRanges.isEmpty else { return }
        storage[key] = result
        touch(key)
        while accessOrder.count > Self.maxEntries {
            let removedKey = accessOrder.removeFirst()
            storage.removeValue(forKey: removedKey)
        }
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
}

private struct WaveformCachedSpeechRegionResult: Sendable {
    let extraction: AudioSpeechRegionExtractionResult
    let source: String
}

private nonisolated enum WaveformSpeechRegionDiskCache {
    private static let folderName = "TaptionWaveformSpeechRegionCache"
    private static let schema = "taption.waveform.speech_region_disk_cache.v2.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private static let fileExtension = "tpvad"
    private static let maximumRangeCount = 100_000
    private static let maximumStoredFiles = 24
    private static let maximumStoredBytes = 16 * 1024 * 1024

    private struct Payload: Codable {
        let schema: String
        let key: String
        let duration: TimeInterval
        let detectorLabel: String
        let detectorSource: String
        let speechRanges: [WaveformSpeechRange]
    }

    static func load(for key: String) -> AudioSpeechRegionExtractionResult? {
        guard let url = fileURL(for: key),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.count <= maximumStoredBytes,
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schema == schema,
              payload.key == key,
              payload.duration.isFinite,
              payload.duration > 0,
              !payload.detectorLabel.isEmpty,
              !payload.detectorSource.isEmpty,
              !payload.speechRanges.isEmpty,
              payload.speechRanges.count <= maximumRangeCount
        else {
            return nil
        }

        let ranges = sanitizedRanges(payload.speechRanges, duration: payload.duration)
        guard !ranges.isEmpty else {
            return nil
        }

        touch(url)
        return AudioSpeechRegionExtractionResult(
            speechRanges: ranges,
            duration: payload.duration,
            detectorLabel: payload.detectorLabel,
            detectorSource: payload.detectorSource
        )
    }

    static func store(_ result: AudioSpeechRegionExtractionResult, for key: String) {
        guard result.duration.isFinite,
              result.duration > 0,
              let url = fileURL(for: key),
              let directory = cacheDirectory()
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
            speechRanges: ranges
        )
        guard let data = try? JSONEncoder().encode(payload),
              data.count <= maximumStoredBytes
        else {
            return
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

    private static func cacheDirectory() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(folderName, isDirectory: true)
    }

    private static func fileURL(for key: String) -> URL? {
        cacheDirectory()?.appendingPathComponent(hashedFilename(for: key)).appendingPathExtension(fileExtension)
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
    let sensitivitySettings: WaveformVADSensitivitySettings
    let noiseSuppressionEnabled: Bool

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.sensitivitySettings = sensitivitySettings.normalized
        self.noiseSuppressionEnabled = noiseSuppressionEnabled
    }
}

struct WaveformSpeechRegionAssetLoadRequest: @unchecked Sendable {
    let requestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let sensitivitySettings: WaveformVADSensitivitySettings
    let noiseSuppressionEnabled: Bool

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false
    ) {
        self.requestID = requestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.sensitivitySettings = sensitivitySettings.normalized
        self.noiseSuppressionEnabled = noiseSuppressionEnabled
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
    nonisolated private static let cacheSchema = "taption.waveform.speech_region_cache.v3.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    nonisolated private static let detectorLabel = "WebRTC VAD (BSD)"
    nonisolated private static let detectorSource = "webrtc_vad_bsd"
    nonisolated private static let extractionPriority: TaskPriority = .utility

    nonisolated static func load(
        request: WaveformSpeechRegionLoadRequest
    ) -> Task<WaveformSpeechRegionLoadResult, Never> {
        load(request: request, extractor: { url in
            await AudioSpeechRegionExtractor.load(
                from: url,
                sensitivitySettings: request.sensitivitySettings,
                noiseSuppressionEnabled: request.noiseSuppressionEnabled,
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
            let start = Date()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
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
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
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
                    sensitivitySettings: request.sensitivitySettings,
                    noiseSuppressionEnabled: request.noiseSuppressionEnabled,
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
            let start = Date()
            if Task.isCancelled {
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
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
                sensitivitySettings: request.sensitivitySettings,
                noiseSuppressionEnabled: request.noiseSuppressionEnabled
            ) else {
                let extraction = await extractor(request.url)
                if Task.isCancelled {
                    return cancelledResult(
                        requestID: request.requestID,
                        durationHint: request.durationHint,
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
        startedAt: Date
    ) -> WaveformSpeechRegionLoadResult {
        WaveformSpeechRegionLoadResult(
            requestID: requestID,
            extraction: AudioSpeechRegionExtractionResult(
                speechRanges: [],
                duration: durationHint ?? 0,
                detectorLabel: detectorLabel,
                detectorSource: detectorSource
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
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled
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
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled
        )
    }

    private nonisolated static func cacheKey(
        for url: URL,
        durationHint: TimeInterval?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool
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
            sensitivitySettings: sensitivitySettings,
            noiseSuppressionEnabled: noiseSuppressionEnabled
        )
    }

    private nonisolated static func memoizedCacheKey(
        base: String,
        durationHint: TimeInterval?,
        sensitivitySettings: WaveformVADSensitivitySettings,
        noiseSuppressionEnabled: Bool
    ) -> String {
        let duration = Int(((durationHint ?? 0) * 1000).rounded())
        return [
            cacheSchema,
            base,
            detectorSource,
            detectorLabel,
            sensitivitySettings.cacheKeyComponent,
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

    private nonisolated static func elapsedMilliseconds(since start: Date) -> Int {
        max(0, Int(Date().timeIntervalSince(start) * 1000))
    }

    nonisolated static func resetSpeechRegionCachesForTesting(includeDisk: Bool = true) async {
        await purgeMemoryCaches()
        if includeDisk {
            WaveformSpeechRegionDiskCache.removeAll()
        }
    }

    nonisolated static func purgeMemoryCaches() async {
        await WaveformAsyncSpeechRegionMemoizer.shared.removeAll()
    }
}
