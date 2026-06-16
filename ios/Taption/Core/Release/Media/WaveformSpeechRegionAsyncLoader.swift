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
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]

    #if DEBUG
    func clear() {
        inFlight.values.forEach { $0.task.cancel() }
        storage.removeAll()
        accessOrder.removeAll()
        inFlight.removeAll()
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

    func storeCompletedResult(
        _ result: AudioSpeechRegionExtractionResult,
        for sharedTask: SharedTask
    ) {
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

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.sensitivitySettings = sensitivitySettings.normalized
    }
}

struct WaveformSpeechRegionAssetLoadRequest: @unchecked Sendable {
    let requestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let sensitivitySettings: WaveformVADSensitivitySettings

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        sensitivitySettings: WaveformVADSensitivitySettings = .default
    ) {
        self.requestID = requestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.sensitivitySettings = sensitivitySettings.normalized
    }
}

nonisolated struct WaveformSpeechRegionLoadResult: Equatable, Sendable {
    let requestID: UUID
    let extraction: AudioSpeechRegionExtractionResult
    let elapsedMilliseconds: Int
    let isCancelled: Bool
}

enum WaveformSpeechRegionAsyncLoader {
    nonisolated private static let cacheSchema = "taption.waveform.speech_region_cache.v1"
    nonisolated private static let detectorLabel = "WebRTC VAD (BSD)"
    nonisolated private static let detectorSource = "webrtc_vad_bsd"

    nonisolated static func load(
        request: WaveformSpeechRegionLoadRequest
    ) -> Task<WaveformSpeechRegionLoadResult, Never> {
        load(request: request, extractor: { url in
            await AudioSpeechRegionExtractor.load(
                from: url,
                sensitivitySettings: request.sensitivitySettings,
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
        Task.detached(priority: .userInitiated) {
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
                    extraction: cached,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false
                )
            }

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let extraction = await AudioSpeechRegionExtractor.load(
                    from: request.asset,
                    sensitivitySettings: request.sensitivitySettings,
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
            await WaveformAsyncSpeechRegionMemoizer.shared.storeCompletedResult(
                extraction,
                for: sharedTask
            )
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
        Task.detached(priority: .userInitiated) {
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
                    extraction: cached,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    isCancelled: false
                )
            }

            guard let cacheKey = cacheKey(
                for: request.url,
                durationHint: request.durationHint,
                sensitivitySettings: request.sensitivitySettings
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
            await WaveformAsyncSpeechRegionMemoizer.shared.storeCompletedResult(
                extraction,
                for: sharedTask
            )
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
            isCancelled: true
        )
    }

    private nonisolated static func cachedSpeechRegions(
        for request: WaveformSpeechRegionLoadRequest
    ) async -> AudioSpeechRegionExtractionResult? {
        guard let cacheKey = cacheKey(
            for: request.url,
            durationHint: request.durationHint,
            sensitivitySettings: request.sensitivitySettings
        ) else {
            return nil
        }
        return await WaveformAsyncSpeechRegionMemoizer.shared.result(for: cacheKey)
    }

    private nonisolated static func cachedSpeechRegions(
        for request: WaveformSpeechRegionAssetLoadRequest
    ) async -> AudioSpeechRegionExtractionResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return nil
        }
        return await WaveformAsyncSpeechRegionMemoizer.shared.result(for: cacheKey)
    }

    private nonisolated static func storeCachedSpeechRegions(
        _ extraction: AudioSpeechRegionExtractionResult,
        for request: WaveformSpeechRegionLoadRequest
    ) async {
        guard let cacheKey = cacheKey(
            for: request.url,
            durationHint: request.durationHint,
            sensitivitySettings: request.sensitivitySettings
        ) else {
            return
        }
        await WaveformAsyncSpeechRegionMemoizer.shared.store(extraction, for: cacheKey)
    }

    private nonisolated static func storeCachedSpeechRegions(
        _ extraction: AudioSpeechRegionExtractionResult,
        for request: WaveformSpeechRegionAssetLoadRequest
    ) async {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return
        }
        await WaveformAsyncSpeechRegionMemoizer.shared.store(extraction, for: cacheKey)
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
            sensitivitySettings: request.sensitivitySettings
        )
    }

    private nonisolated static func cacheKey(
        for url: URL,
        durationHint: TimeInterval?,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> String? {
        let fileURL = url.standardizedFileURL
        guard fileURL.isFileURL else {
            return nil
        }
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        let base = [
            "file",
            fileURL.path,
            String(fileSize),
            String(modifiedAt)
        ].joined(separator: "|")
        return memoizedCacheKey(
            base: base,
            durationHint: durationHint,
            sensitivitySettings: sensitivitySettings
        )
    }

    private nonisolated static func memoizedCacheKey(
        base: String,
        durationHint: TimeInterval?,
        sensitivitySettings: WaveformVADSensitivitySettings
    ) -> String {
        let duration = Int(((durationHint ?? 0) * 1000).rounded())
        return [
            cacheSchema,
            base,
            detectorSource,
            detectorLabel,
            sensitivitySettings.cacheKeyComponent,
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
}
