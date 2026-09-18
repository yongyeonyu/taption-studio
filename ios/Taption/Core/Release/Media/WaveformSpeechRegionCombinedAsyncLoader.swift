import AVFoundation
import Foundation

actor WaveformSpeechRegionCombinedMemoizer {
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
    private var entryCosts: [String: Int] = [:]
    private var residentByteCount = 0
    private var accessOrder: [String] = []
    private var inFlight: [String: InFlightExtraction] = [:]

    func result(for key: String) -> AudioWaveformSpeechExtractionResult? {
        enforceByteLimit()
        guard let result = storage[key] else { return nil }
        touch(key)
        return result
    }

    func store(_ result: AudioWaveformSpeechExtractionResult, for key: String) {
        guard result.speech.failureDescription == nil else { return }
        let cost = Self.byteCount(result: result, key: key)
        let byteLimit = AdaptiveCacheByteAllocationPolicy.currentByteLimit(
            for: .waveformCombined
        )
        removeStoredValue(for: key)
        guard cost <= byteLimit else { return }
        storage[key] = result
        entryCosts[key] = cost
        residentByteCount += cost
        touch(key)
        enforceByteLimit(byteLimit: byteLimit)
    }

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

    @discardableResult
    func storeCompletedResult(
        _ result: AudioWaveformSpeechExtractionResult,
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
                for: .waveformCombined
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
        result: AudioWaveformSpeechExtractionResult,
        key: String
    ) -> Int {
        256 + key.utf8.count
            + result.waveform.waveform.count * MemoryLayout<Float>.stride
            + result.speech.speechRanges.count
                * MemoryLayout<WaveformSpeechRange>.stride
            + result.speech.detectorLabel.utf8.count
            + result.speech.detectorSource.utf8.count
            + result.speech.provenance.estimatedUTF8ByteCount
            + (result.speech.failureDescription?.utf8.count ?? 0)
    }
}

private struct WaveformCachedCombinedExtractionResult: Sendable {
    let extraction: AudioWaveformSpeechExtractionResult
    let source: String
}

nonisolated enum WaveformSpeechRegionCombinedDiskCache {
    private static let files = WaveformDiskCacheDirectory(
        folderName: "TaptionWaveformSpeechRegionCombinedCache",
        fileExtension: "tpwvad",
        maximumStoredFiles: 12,
        maximumStoredBytes: 64 * 1024 * 1024
    )
    // v2 switches the on-disk payload from JSON to the compact little-endian binary framing
    // used by WaveformPeakDiskCache; bumping the schema invalidates any lingering v1 JSON files.
    private static let schema = "taption.waveform_speech_region_combined_disk_cache.v5.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private static let magic = Data("TPWVAD01".utf8)
    /// Persistence bound shared with the peak disk cache. The display bound used
    /// to sit here, where it was worse than a refusal: `sanitizedPeaks` truncated
    /// a longer waveform to 96,000 points and stored it against the full declared
    /// duration, so a restored long source would have described the wrong times.
    private static let maximumPeakCount = WaveformPeakPersistenceCapPolicy.maximumPersistedPeakCount
    private static let maximumRangeCount = 100_000

    private struct Header: Codable {
        let schema: String
        let key: String
        let waveformDuration: TimeInterval
        let speechDuration: TimeInterval
        let detectorLabel: String
        let detectorSource: String
        let provenance: SpeechAnalysisProvenance
        let peakCount: Int
        let rangeCount: Int
    }

    static func load(for key: String) -> AudioWaveformSpeechExtractionResult? {
        guard let url = files.fileURL(for: key),
              let storedPayload = try? files.payload(
                  for: key,
                  maximumExpandedByteCount: files.maximumStoredBytes
              ) else {
            return nil
        }
        let data = storedPayload.data
        guard data.count <= files.maximumStoredBytes,
              data.count >= magic.count + MemoryLayout<UInt32>.size,
              data.prefix(magic.count) == magic else {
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
              header.key == key,
              header.waveformDuration.isFinite,
              header.waveformDuration > 0,
              header.speechDuration.isFinite,
              header.speechDuration > 0,
              !header.detectorLabel.isEmpty,
              !header.detectorSource.isEmpty,
              header.provenance.schema == SpeechAnalysisProvenance.currentSchema,
              header.peakCount > 0,
              header.peakCount <= maximumPeakCount,
              header.rangeCount > 0,
              header.rangeCount <= maximumRangeCount,
              data.count >= offset
                  + header.peakCount * MemoryLayout<UInt32>.size
                  + header.rangeCount * 2 * MemoryLayout<UInt64>.size
        else {
            return nil
        }

        var rawPeaks: [Float] = []
        rawPeaks.reserveCapacity(header.peakCount)
        for index in 0..<header.peakCount {
            let peakOffset = offset + index * MemoryLayout<UInt32>.size
            guard let rawValue = WaveformCacheByteCodec.readUInt32(from: data, offset: peakOffset) else {
                return nil
            }
            rawPeaks.append(Float(bitPattern: rawValue))
        }
        offset += header.peakCount * MemoryLayout<UInt32>.size

        var rawRanges: [WaveformSpeechRange] = []
        rawRanges.reserveCapacity(header.rangeCount)
        for index in 0..<header.rangeCount {
            let rangeOffset = offset + index * 2 * MemoryLayout<UInt64>.size
            guard let startBits = WaveformCacheByteCodec.readUInt64(from: data, offset: rangeOffset),
                  let endBits = WaveformCacheByteCodec.readUInt64(from: data, offset: rangeOffset + MemoryLayout<UInt64>.size)
            else {
                return nil
            }
            rawRanges.append(
                WaveformSpeechRange(
                    start: Double(bitPattern: startBits),
                    end: Double(bitPattern: endBits)
                )
            )
        }

        let peaks = sanitizedPeaks(rawPeaks)
        let ranges = sanitizedRanges(rawRanges, duration: header.speechDuration)
        guard !peaks.isEmpty, !ranges.isEmpty else {
            return nil
        }

        files.migrateLegacyPayloadIfNeeded(
            storedPayload,
            for: key,
            maximumExpandedByteCount: files.maximumStoredBytes
        )
        files.touch(url)
        return AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(waveform: peaks, duration: header.waveformDuration),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: ranges,
                duration: header.speechDuration,
                detectorLabel: header.detectorLabel,
                detectorSource: header.detectorSource,
                provenance: header.provenance
            )
        )
    }

    static func store(_ result: AudioWaveformSpeechExtractionResult, for key: String) {
        guard result.waveform.duration.isFinite,
              result.waveform.duration > 0,
              result.speech.duration.isFinite,
              result.speech.duration > 0,
              let url = files.fileURL(for: key),
              let directory = files.directoryURL
        else {
            return
        }

        // Refuse (loudly) rather than truncate: a shortened peak array paired
        // with the full declared duration is wrong data, not a smaller cache.
        guard !WaveformPeakPersistenceCapPolicy.exceedsCap(
            peakCount: result.waveform.waveform.count,
            cap: maximumPeakCount
        ) else {
            AutomationLogger.shared.log(
                WaveformPeakPersistenceCapPolicy.rejectionEvent,
                fields: WaveformPeakPersistenceCapPolicy.rejectionFields(
                    cache: "waveform_speech_region_combined_disk_cache",
                    peakCount: result.waveform.waveform.count,
                    duration: result.waveform.duration,
                    cap: maximumPeakCount
                )
            )
            return
        }

        let peaks = sanitizedPeaks(result.waveform.waveform)
        let ranges = sanitizedRanges(result.speech.speechRanges, duration: result.speech.duration)
        guard !peaks.isEmpty,
              peaks.count <= maximumPeakCount,
              !ranges.isEmpty,
              ranges.count <= maximumRangeCount
        else {
            return
        }

        let header = Header(
            schema: schema,
            key: key,
            waveformDuration: result.waveform.duration,
            speechDuration: result.speech.duration,
            detectorLabel: result.speech.detectorLabel,
            detectorSource: result.speech.detectorSource,
            provenance: result.speech.provenance,
            peakCount: peaks.count,
            rangeCount: ranges.count
        )
        guard let headerData = try? JSONEncoder().encode(header) else {
            return
        }

        var data = Data()
        data.reserveCapacity(
            magic.count
                + MemoryLayout<UInt32>.size
                + headerData.count
                + peaks.count * MemoryLayout<UInt32>.size
                + ranges.count * 2 * MemoryLayout<UInt64>.size
        )
        data.append(magic)
        WaveformCacheByteCodec.appendUInt32(UInt32(headerData.count), to: &data)
        data.append(headerData)
        for peak in peaks {
            WaveformCacheByteCodec.appendUInt32(peak.bitPattern, to: &data)
        }
        for range in ranges {
            WaveformCacheByteCodec.appendUInt64(range.start.bitPattern, to: &data)
            WaveformCacheByteCodec.appendUInt64(range.end.bitPattern, to: &data)
        }
        guard data.count <= files.maximumStoredBytes else {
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
            // Same contract as the single-source loader: a failed cache write
            // must not change the outcome, but it used to be invisible.
            Self.logCacheWriteFailure(url: url, error: error)
        }
    }

    /// The cache key is deliberately not logged: it embeds the media asset
    /// identifier, which is user content.
    private nonisolated static func logCacheWriteFailure(url: URL, error: Error) {
        AutomationLogger.shared.log(
            "waveform_speech_region_combined_cache_write_failed",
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

    /// Copies the validated cache entry for `key` to `destinationURL` so it can
    /// be persisted as a project asset. Returns false when no valid entry exists.
    static func exportFile(for key: String, to destinationURL: URL) -> Bool {
        guard load(for: key) != nil,
              let payload = try? files.payload(
                  for: key,
                  maximumExpandedByteCount: files.maximumStoredBytes
              ) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try payload.data.write(to: destinationURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Seeds the cache from an exported project asset when no entry exists for
    /// `key` yet. The seeded file must pass the normal magic/schema/key
    /// validation via `load(for:)` or it is removed again. The header stores the
    /// exact key it was cached under, so the caller must pass that same key
    /// (the project asset sidecar) — a settings change produces a different
    /// resolved key and correctly falls through to a fresh analysis.
    @discardableResult
    static func importFileIfAbsent(from sourceURL: URL, for key: String) -> Bool {
        if load(for: key) != nil { return true }
        guard let url = files.fileURL(for: key),
              let directory = files.directoryURL,
              FileManager.default.fileExists(atPath: sourceURL.path) else {
            return false
        }
        do {
            let stored = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
            let payload: Data
            if stored.count >= 2,
               stored[stored.startIndex] == 0x1f,
               stored[stored.startIndex + 1] == 0x8b {
                guard let decoded = TaptionGzip.decompressed(
                    stored,
                    maximumOutputByteCount: files.maximumStoredBytes
                ) else { return false }
                payload = decoded
            } else {
                guard stored.count <= files.maximumStoredBytes else { return false }
                payload = stored
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            _ = try files.writeCompressedPayload(
                payload,
                to: url,
                maximumExpandedByteCount: files.maximumStoredBytes
            )
        } catch {
            return false
        }
        guard load(for: key) != nil else {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        files.prune(in: directory)
        return true
    }

    #if DEBUG
    static func payloadForTesting(for key: String) -> Data? {
        guard let payload = try? files.payload(
            for: key,
            maximumExpandedByteCount: files.maximumStoredBytes
        ) else { return nil }
        return payload.data
    }

    static func storedPayloadIsCompressedForTesting(for key: String) -> Bool {
        guard let url = files.fileURL(for: key),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.count >= 2 else { return false }
        return TaptionGzip.compatibleStorageFormat(of: data) != .raw
    }

    static func replacePayloadForTesting(_ data: Data, for key: String) throws {
        guard let directory = files.directoryURL, let url = files.fileURL(for: key) else {
            throw CocoaError(.fileNoSuchFile)
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    static func removePayloadForTesting(for key: String) {
        guard let url = files.fileURL(for: key) else { return }
        try? FileManager.default.removeItem(at: url)
    }
    #endif

    private static func sanitizedPeaks(_ peaks: [Float]) -> [Float] {
        peaks.prefix(maximumPeakCount).map { peak in
            guard peak.isFinite else { return Float(0) }
            return max(Float(0), min(Float(1), abs(peak)))
        }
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

struct WaveformSpeechRegionCombinedAssetLoadRequest: @unchecked Sendable {
    let waveformRequestID: UUID
    let speechRegionRequestID: UUID
    let asset: AVAsset
    let sourceID: String
    let cacheKey: String?
    let durationHint: TimeInterval?
    let fps: Double
    let sensitivitySettings: WaveformVADSensitivitySettings
    let noiseSuppressionEnabled: Bool
    let fusionStrategy: AudioSpeechRegionFusionStrategy

    init(
        waveformRequestID: UUID,
        speechRegionRequestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false,
        fusionStrategy: AudioSpeechRegionFusionStrategy = .productionDefault
    ) {
        self.waveformRequestID = waveformRequestID
        self.speechRegionRequestID = speechRegionRequestID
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

nonisolated struct WaveformSpeechRegionCombinedLoadResult: Equatable, Sendable {
    let waveform: WaveformAsyncLoadResult
    let speechRegion: WaveformSpeechRegionLoadResult
    let usedCombinedReader: Bool
    let cacheHit: Bool
    let cacheSource: String

    init(
        waveform: WaveformAsyncLoadResult,
        speechRegion: WaveformSpeechRegionLoadResult,
        usedCombinedReader: Bool,
        cacheHit: Bool,
        cacheSource: String = "combined_extracted"
    ) {
        self.waveform = waveform
        self.speechRegion = speechRegion
        self.usedCombinedReader = usedCombinedReader
        self.cacheHit = cacheHit
        self.cacheSource = cacheSource
    }
}

enum WaveformSpeechRegionCombinedAsyncLoader {
    private nonisolated static let cacheSchema = "taption.waveform_speech_region_combined_cache.v5.\(AudioVideoAbsoluteFrameMapper.cacheSchemaComponent)"
    private nonisolated static let detectorLabel = "WebRTC VAD (BSD)"
    private nonisolated static let detectorSource = "webrtc_vad_bsd"

    nonisolated static func load(
        request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) -> Task<WaveformSpeechRegionCombinedLoadResult, Never> {
        Task(priority: .userInitiated) {
            let start = DiagnosticsClock.now()
            if Task.isCancelled {
                return cancelledResult(for: request, startedAt: start)
            }

            if let cached = await cachedExtraction(for: request) {
                return makeResult(
                    for: request,
                    extraction: cached.extraction,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source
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
            let stored = await WaveformSpeechRegionCombinedMemoizer.shared.storeCompletedResult(
                extraction,
                for: sharedTask
            )
            if stored {
                WaveformSpeechRegionCombinedDiskCache.store(extraction, for: sharedTask.key)
            }
            return makeResult(
                for: request,
                extraction: extraction,
                elapsedMilliseconds: elapsedMilliseconds(since: start),
                cacheHit: false,
                cacheSource: "combined_extracted"
            )
        }
    }

    private nonisolated static func extract(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: CFTimeInterval
    ) async -> AudioWaveformSpeechExtractionResult {
        await AudioWaveformSpeechExtractor.load(
            from: request.asset,
            framesPerSecondHint: request.fps,
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            fusionStrategy: request.fusionStrategy,
            waveformProgressHandler: waveformProgressPublisher(for: request, startedAt: startedAt),
            waveformProgressFractionHandler: WaveformAsyncLoader.progressFractionPublisher(
                requestID: request.waveformRequestID
            ),
            speechProgressHandler: speechProgressPublisher(for: request)
        )
    }

    private nonisolated static func makeResult(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        extraction: AudioWaveformSpeechExtractionResult,
        elapsedMilliseconds: Int,
        cacheHit: Bool,
        cacheSource: String = "combined_extracted"
    ) -> WaveformSpeechRegionCombinedLoadResult {
        let waveform = WaveformAsyncLoader.makeResult(
            requestID: request.waveformRequestID,
            sourceID: request.sourceID,
            durationHint: request.durationHint,
            fps: request.fps,
            waveform: extraction.waveform,
            elapsedMilliseconds: elapsedMilliseconds,
            cacheHit: cacheHit,
            cacheSource: cacheSource
        )
        let speechRegion = WaveformSpeechRegionLoadResult(
            requestID: request.speechRegionRequestID,
            extraction: extraction.speech,
            elapsedMilliseconds: elapsedMilliseconds,
            isCancelled: false,
            cacheHit: cacheHit,
            cacheSource: cacheSource
        )
        return WaveformSpeechRegionCombinedLoadResult(
            waveform: waveform,
            speechRegion: speechRegion,
            usedCombinedReader: true,
            cacheHit: cacheHit,
            cacheSource: cacheSource
        )
    }

    private nonisolated static func cancelledResult(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: CFTimeInterval
    ) -> WaveformSpeechRegionCombinedLoadResult {
        let elapsed = elapsedMilliseconds(since: startedAt)
        let duration = request.durationHint ?? 0
        return WaveformSpeechRegionCombinedLoadResult(
            waveform: WaveformAsyncLoadResult(
                requestID: request.waveformRequestID,
                waveform: WaveformPeakResult(waveform: [], duration: duration),
                cache: .empty,
                elapsedMilliseconds: elapsed,
                isCancelled: true,
                cacheHit: false,
                cacheSource: "cancelled"
            ),
            speechRegion: WaveformSpeechRegionLoadResult(
                requestID: request.speechRegionRequestID,
                extraction: AudioSpeechRegionExtractionResult(
                    speechRanges: [],
                    duration: duration,
                    detectorLabel: AudioSpeechRegionExtractor.detectorLabel(
                        noiseSuppressionEnabled: request.noiseSuppressionEnabled
                    ),
                    detectorSource: AudioSpeechRegionExtractor.detectorSource(
                        noiseSuppressionEnabled: request.noiseSuppressionEnabled
                    ),
                    provenance: AudioSpeechRegionExtractor.provenance(
                        sensitivitySettings: request.sensitivitySettings,
                        noiseSuppressionEnabled: request.noiseSuppressionEnabled,
                        fusionStrategy: request.fusionStrategy,
                        sourceFPS: request.fps
                    )
                ),
                elapsedMilliseconds: elapsed,
                isCancelled: true
            ),
            usedCombinedReader: true,
            cacheHit: false,
            cacheSource: "cancelled"
        )
    }

    private nonisolated static func waveformProgressPublisher(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: CFTimeInterval
    ) -> @Sendable (WaveformPeakResult) -> Void {
        { waveform in
            let requestID = request.waveformRequestID
            let durationHint = request.durationHint
            let fps = request.fps
            let sourceID = request.sourceID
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
    ) async -> WaveformCachedCombinedExtractionResult? {
        guard let cacheKey = resolvedCacheKey(for: request) else { return nil }
        if let cached = await WaveformSpeechRegionCombinedMemoizer.shared.result(for: cacheKey) {
            return WaveformCachedCombinedExtractionResult(extraction: cached, source: "combined_memory")
        }
        guard let persisted = WaveformSpeechRegionCombinedDiskCache.load(for: cacheKey) else {
            return nil
        }
        await WaveformSpeechRegionCombinedMemoizer.shared.store(
            persisted,
            for: cacheKey
        )
        return WaveformCachedCombinedExtractionResult(extraction: persisted, source: "combined_disk")
    }

    /// Internal (not private) so the project VAD asset store can persist the
    /// exact key a result was cached under alongside the exported cache file.
    nonisolated static func resolvedCacheKey(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest
    ) -> String? {
        guard let base = request.cacheKey, !base.isEmpty else { return nil }
        let duration = Int(((request.durationHint ?? 0) * 1000).rounded())
        let analysisProvenance = AudioSpeechRegionExtractor.provenance(
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            fusionStrategy: request.fusionStrategy,
            sourceFPS: request.fps
        )
        return [
            cacheSchema,
            base,
            detectorSource,
            detectorLabel,
            request.sensitivitySettings.cacheKeyComponent,
            analysisProvenance.cacheKeyComponent,
            request.noiseSuppressionEnabled ? "apm_ns_on" : "apm_ns_off",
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

    private nonisolated static func elapsedMilliseconds(since start: CFTimeInterval) -> Int {
        DiagnosticsClock.elapsedMillisecondsInt(since: start)
    }
}
