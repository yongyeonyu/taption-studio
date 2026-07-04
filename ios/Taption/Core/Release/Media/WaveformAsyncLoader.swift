import AVFoundation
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
        storage[key] = result
        touch(key)
        while accessOrder.count > Self.maxEntries {
            let removedKey = accessOrder.removeFirst()
            storage.removeValue(forKey: removedKey)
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

enum WaveformLoadState: Equatable, Sendable {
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

struct WaveformAsyncLoadRequest: Equatable, Sendable {
    let requestID: UUID
    let url: URL
    let sourceID: String
    let durationHint: TimeInterval?
    let fps: Double

    init(
        requestID: UUID,
        url: URL,
        sourceID: String,
        durationHint: TimeInterval? = nil,
        fps: Double
    ) {
        self.requestID = requestID
        self.url = url
        self.sourceID = sourceID
        self.durationHint = durationHint
        self.fps = fps
    }
}

struct WaveformAsyncAssetLoadRequest: @unchecked Sendable {
    let requestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let fps: Double

    init(
        requestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double
    ) {
        self.requestID = requestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.fps = fps
    }
}

nonisolated struct WaveformAsyncLoadResult: Equatable, Sendable {
    let requestID: UUID
    let waveform: WaveformPeakResult
    let cache: WaveformLowResolutionCache
    let elapsedMilliseconds: Int
    let isCancelled: Bool
}

nonisolated enum WaveformAsyncLoadProgressNotification {
    nonisolated static let name = Notification.Name("WaveformLoadProgress")
    nonisolated static let requestIDKey = "requestID"
    nonisolated static let waveformKey = "waveform"
    nonisolated static let cacheKey = "cache"
    nonisolated static let elapsedMillisecondsKey = "elapsedMilliseconds"
}

private actor WaveformSpeechRegionCombinedMemoizer {
    static let shared = WaveformSpeechRegionCombinedMemoizer()
    private static let maxEntries = 6

    struct SharedTask: Sendable {
        let key: String
        let extractionID: UUID
        let waiterID: UUID
        let task: Task<AudioWaveformSpeechExtractionResult, Never>
    }

    private struct InFlightExtraction {
        let id: UUID
        let task: Task<AudioWaveformSpeechExtractionResult, Never>
        var waiterIDs: Set<UUID>
    }

    private var storage: [String: AudioWaveformSpeechExtractionResult] = [:]
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]

    func result(for key: String) -> AudioWaveformSpeechExtractionResult? {
        guard let result = storage[key] else { return nil }
        touch(key)
        return result
    }

    func extractionTask(
        for key: String,
        create: @escaping @Sendable () async -> AudioWaveformSpeechExtractionResult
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
        _ result: AudioWaveformSpeechExtractionResult,
        for sharedTask: SharedTask
    ) {
        guard let existing = inFlight[sharedTask.key], existing.id == sharedTask.extractionID else {
            return
        }
        storage[sharedTask.key] = result
        touch(sharedTask.key)
        while accessOrder.count > Self.maxEntries {
            let removedKey = accessOrder.removeFirst()
            storage.removeValue(forKey: removedKey)
        }
        inFlight.removeValue(forKey: sharedTask.key)
    }

    private func touch(_ key: String) {
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
    }
}

struct WaveformSpeechRegionCombinedAssetLoadRequest: @unchecked Sendable {
    let waveformRequestID: UUID
    let speechRegionRequestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let fps: Double
    let sensitivitySettings: WaveformVADSensitivitySettings

    init(
        waveformRequestID: UUID,
        speechRegionRequestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double,
        sensitivitySettings: WaveformVADSensitivitySettings = .default
    ) {
        self.waveformRequestID = waveformRequestID
        self.speechRegionRequestID = speechRegionRequestID
        self.asset = asset
        self.sourceID = sourceID
        self.cacheKey = cacheKey
        self.durationHint = durationHint
        self.fps = fps
        self.sensitivitySettings = sensitivitySettings.normalized
    }
}

nonisolated struct WaveformSpeechRegionCombinedLoadResult: Equatable, Sendable {
    let waveform: WaveformAsyncLoadResult
    let speechRegion: WaveformSpeechRegionLoadResult
    let usedCombinedReader: Bool
    let cacheHit: Bool
}

enum WaveformSpeechRegionCombinedAsyncLoader {
    private nonisolated static let cacheSchema = "taption.waveform_speech_region_combined_cache.v1"
    private nonisolated static let detectorLabel = "WebRTC VAD (BSD)"
    private nonisolated static let detectorSource = "webrtc_vad_bsd"

    nonisolated static func load(
        request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) -> Task<WaveformSpeechRegionCombinedLoadResult, Never> {
        Task(priority: .userInitiated) {
            let start = Date()
            if Task.isCancelled {
                return cancelledResult(for: request, startedAt: start)
            }

            if let cached = await cachedExtraction(for: request) {
                return makeResult(
                    for: request,
                    extraction: cached,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true
                )
            }

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let extraction = await extract(for: request, startedAt: start)
                if Task.isCancelled {
                    return cancelledResult(for: request, startedAt: start)
                }
                return makeResult(
                    for: request,
                    extraction: extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: false
                )
            }

            let sharedTask = await WaveformSpeechRegionCombinedMemoizer.shared.extractionTask(for: cacheKey) {
                await extract(for: request, startedAt: start)
            }
            let extraction = await awaitSharedExtraction(sharedTask)
            if Task.isCancelled {
                await WaveformSpeechRegionCombinedMemoizer.shared.cancelWaiter(for: sharedTask)
                return cancelledResult(for: request, startedAt: start)
            }
            await WaveformSpeechRegionCombinedMemoizer.shared.storeCompletedResult(extraction, for: sharedTask)
            return makeResult(
                for: request,
                extraction: extraction,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheHit: false
            )
        }
    }

    private nonisolated static func extract(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: Date
    ) async -> AudioWaveformSpeechExtractionResult {
        await AudioWaveformSpeechExtractor.load(
            from: request.asset,
            sensitivitySettings: request.sensitivitySettings,
            waveformProgressHandler: waveformProgressPublisher(for: request, startedAt: startedAt),
            speechProgressHandler: speechProgressPublisher(for: request)
        )
    }

    private nonisolated static func makeResult(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        extraction: AudioWaveformSpeechExtractionResult,
        elapsedMilliseconds: Int,
        cacheHit: Bool
    ) -> WaveformSpeechRegionCombinedLoadResult {
        let waveform = WaveformAsyncLoader.makeResult(
            requestID: request.waveformRequestID,
            sourceID: request.sourceID,
            durationHint: request.durationHint,
            fps: request.fps,
            waveform: extraction.waveform,
            elapsedMilliseconds: elapsedMilliseconds
        )
        let speechRegion = WaveformSpeechRegionLoadResult(
            requestID: request.speechRegionRequestID,
            extraction: extraction.speech,
            elapsedMilliseconds: elapsedMilliseconds,
            isCancelled: false
        )
        return WaveformSpeechRegionCombinedLoadResult(
            waveform: waveform,
            speechRegion: speechRegion,
            usedCombinedReader: true,
            cacheHit: cacheHit
        )
    }

    private nonisolated static func cancelledResult(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: Date
    ) -> WaveformSpeechRegionCombinedLoadResult {
        let elapsed = elapsedMilliseconds(since: startedAt)
        let duration = request.durationHint ?? 0
        return WaveformSpeechRegionCombinedLoadResult(
            waveform: WaveformAsyncLoadResult(
                requestID: request.waveformRequestID,
                waveform: WaveformPeakResult(waveform: [], duration: duration),
                cache: .empty,
                elapsedMilliseconds: elapsed,
                isCancelled: true
            ),
            speechRegion: WaveformSpeechRegionLoadResult(
                requestID: request.speechRegionRequestID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: detectorLabel,
                    detectorSource: detectorSource
                ),
                elapsedMilliseconds: elapsed,
                isCancelled: true
            ),
            usedCombinedReader: true,
            cacheHit: false
        )
    }

    private nonisolated static func waveformProgressPublisher(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: Date
    ) -> @Sendable (WaveformPeakResult) -> Void {
        { waveform in
            let result = WaveformAsyncLoader.makeResult(
                requestID: request.waveformRequestID,
                sourceID: request.sourceID,
                durationHint: request.durationHint,
                fps: request.fps,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: startedAt)
            )
            NotificationCenter.default.post(
                name: WaveformAsyncLoadProgressNotification.name,
                object: nil,
                userInfo: [
                    WaveformAsyncLoadProgressNotification.requestIDKey: request.waveformRequestID,
                    WaveformAsyncLoadProgressNotification.waveformKey: result.waveform,
                    WaveformAsyncLoadProgressNotification.cacheKey: result.cache,
                    WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey: result.elapsedMilliseconds
                ]
            )
        }
    }

    private nonisolated static func speechProgressPublisher(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) -> @Sendable (Double) -> Void {
        { progress in
            NotificationCenter.default.post(
                name: Notification.Name("WaveformSpeechRegionLoadProgress"),
                object: nil,
                userInfo: [
                    "requestID": request.speechRegionRequestID,
                    "progress": progress
                ]
            )
        }
    }

    private nonisolated static func cachedExtraction(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) async -> AudioWaveformSpeechExtractionResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else { return nil }
        return await WaveformSpeechRegionCombinedMemoizer.shared.result(for: cacheKey)
    }

    private nonisolated static func resolvedCacheKey(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) -> String? {
        guard let base = request.cacheKey, !base.isEmpty else { return nil }
        let duration = Int(((request.durationHint ?? 0) * 1000).rounded())
        return [
            cacheSchema,
            base,
            detectorSource,
            detectorLabel,
            request.sensitivitySettings.cacheKeyComponent,
            String(duration)
        ].joined(separator: "|")
    }

    private nonisolated static func awaitSharedExtraction(
        _ sharedTask: WaveformSpeechRegionCombinedMemoizer.SharedTask
    ) async -> AudioWaveformSpeechExtractionResult {
        await withTaskCancellationHandler {
            await sharedTask.task.value
        } onCancel: {
            Task {
                await WaveformSpeechRegionCombinedMemoizer.shared.cancelWaiter(for: sharedTask)
            }
        }
    }

    private nonisolated static func elapsedMilliseconds(since start: Date) -> Int {
        max(0, Int(Date().timeIntervalSince(start) * 1000))
    }
}

enum WaveformAsyncLoader {
    nonisolated static func load(request: WaveformAsyncLoadRequest) -> Task<WaveformAsyncLoadResult, Never> {
        load(request: request, extractor: { url, progressHandler in
            await AudioWaveformExtractor.load(from: url, progressHandler: progressHandler)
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
                return makeResult(
                    requestID: request.requestID,
                    sourceID: request.sourceID,
                    durationHint: request.durationHint,
                    fps: request.fps,
                    waveform: cached,
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
                )
            }

            guard let cacheKey = resolvedCacheKey(for: request) else {
                let waveform = await AudioWaveformExtractor.load(
                    from: request.asset,
                    progressHandler: progressPublisher(
                        requestID: request.requestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        startedAt: start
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
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
                )
            }

            let sharedTask = await WaveformAsyncPeakMemoizer.shared.extractionTask(for: cacheKey) {
                await AudioWaveformExtractor.load(
                    from: request.asset,
                    progressHandler: progressPublisher(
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
                return cancelledResult(
                    requestID: request.requestID,
                    durationHint: request.durationHint,
                    startedAt: start
                )
            }
            await WaveformAsyncPeakMemoizer.shared.storeCompletedResult(waveform, for: sharedTask)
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
                return makeResult(
                    for: request,
                    waveform: cached,
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
                )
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
                    elapsedMilliseconds: elapsedMilliseconds(since: start)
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
            await WaveformAsyncPeakMemoizer.shared.storeCompletedResult(waveform, for: sharedTask)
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
            let result = makeResult(
                requestID: requestID,
                sourceID: sourceID,
                durationHint: durationHint,
                fps: fps,
                waveform: waveform,
                elapsedMilliseconds: elapsedMilliseconds(since: startedAt)
            )
            NotificationCenter.default.post(
                name: WaveformAsyncLoadProgressNotification.name,
                object: nil,
                userInfo: [
                    WaveformAsyncLoadProgressNotification.requestIDKey: requestID,
                    WaveformAsyncLoadProgressNotification.waveformKey: result.waveform,
                    WaveformAsyncLoadProgressNotification.cacheKey: result.cache,
                    WaveformAsyncLoadProgressNotification.elapsedMillisecondsKey: result.elapsedMilliseconds
                ]
            )
        }
    }

    nonisolated static func makeResult(
        for request: WaveformAsyncLoadRequest,
        waveform: WaveformPeakResult,
        elapsedMilliseconds: Int
    ) -> WaveformAsyncLoadResult {
        makeResult(
            requestID: request.requestID,
            sourceID: request.sourceID,
            durationHint: request.durationHint,
            fps: request.fps,
            waveform: waveform,
            elapsedMilliseconds: elapsedMilliseconds
        )
    }

    nonisolated static func makeResult(
        requestID: UUID,
        sourceID: String,
        durationHint: TimeInterval?,
        fps: Double,
        waveform: WaveformPeakResult,
        elapsedMilliseconds: Int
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
            isCancelled: false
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
            isCancelled: true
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
    ) async -> WaveformPeakResult? {
        guard let cacheKey = cacheKey(for: request.url) else {
            return nil
        }
        return await WaveformAsyncPeakMemoizer.shared.result(for: cacheKey)
    }

    private nonisolated static func cachedWaveform(
        for request: WaveformAsyncAssetLoadRequest
    ) async -> WaveformPeakResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else {
            return nil
        }
        return await WaveformAsyncPeakMemoizer.shared.result(for: cacheKey)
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
        base
    }
}
