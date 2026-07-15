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

private struct WaveformCachedPeakResult: Sendable {
    let waveform: WaveformPeakResult
    let source: String
}

private nonisolated enum WaveformPeakDiskCache {
    private static let folderName = "TaptionWaveformPeakCache"
    private static let schema = "taption.waveform.peak_cache.v1"
    private static let magic = Data("TPWFPEAK1".utf8)
    private static let fileExtension = "tpwf"
    private static let maximumPeakCount = WaveformPeaks.maxDisplayPoints
    private static let maximumStoredFiles = 24
    private static let maximumStoredBytes = 96 * 1024 * 1024

    private struct Header: Codable {
        let schema: String
        let key: String
        let duration: TimeInterval
        let peakCount: Int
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
        return WaveformPeakResult(waveform: peaks, duration: header.duration)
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
            peakCount: persistedPeaks.count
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

nonisolated struct WaveformAsyncAssetLoadRequest: @unchecked Sendable {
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
    let cacheHit: Bool
    let cacheSource: String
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

    func store(_ result: AudioWaveformSpeechExtractionResult, for key: String) {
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
}

private struct WaveformCachedCombinedExtractionResult: Sendable {
    let extraction: AudioWaveformSpeechExtractionResult
    let source: String
}

private nonisolated enum WaveformSpeechRegionCombinedDiskCache {
    private static let folderName = "TaptionWaveformSpeechRegionCombinedCache"
    // v2 switches the on-disk payload from JSON to the compact little-endian binary framing
    // used by WaveformPeakDiskCache; bumping the schema invalidates any lingering v1 JSON files.
    private static let schema = "taption.waveform_speech_region_combined_disk_cache.v2"
    private static let magic = Data("TPWVAD01".utf8)
    private static let fileExtension = "tpwvad"
    private static let maximumPeakCount = WaveformPeaks.maxDisplayPoints
    private static let maximumRangeCount = 100_000
    private static let maximumStoredFiles = 12
    private static let maximumStoredBytes = 64 * 1024 * 1024

    private struct Header: Codable {
        let schema: String
        let key: String
        let waveformDuration: TimeInterval
        let speechDuration: TimeInterval
        let detectorLabel: String
        let detectorSource: String
        let peakCount: Int
        let rangeCount: Int
    }

    static func load(for key: String) -> AudioWaveformSpeechExtractionResult? {
        guard let url = fileURL(for: key),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.count <= maximumStoredBytes,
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
              header.waveformDuration.isFinite,
              header.waveformDuration > 0,
              header.speechDuration.isFinite,
              header.speechDuration > 0,
              !header.detectorLabel.isEmpty,
              !header.detectorSource.isEmpty,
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
            guard let rawValue = readUInt32(from: data, offset: peakOffset) else {
                return nil
            }
            rawPeaks.append(Float(bitPattern: rawValue))
        }
        offset += header.peakCount * MemoryLayout<UInt32>.size

        var rawRanges: [WaveformSpeechRange] = []
        rawRanges.reserveCapacity(header.rangeCount)
        for index in 0..<header.rangeCount {
            let rangeOffset = offset + index * 2 * MemoryLayout<UInt64>.size
            guard let startBits = readUInt64(from: data, offset: rangeOffset),
                  let endBits = readUInt64(from: data, offset: rangeOffset + MemoryLayout<UInt64>.size)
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

        touch(url)
        return AudioWaveformSpeechExtractionResult(
            waveform: WaveformPeakResult(waveform: peaks, duration: header.waveformDuration),
            speech: AudioSpeechRegionExtractionResult(
                speechRanges: ranges,
                duration: header.speechDuration,
                detectorLabel: header.detectorLabel,
                detectorSource: header.detectorSource
            )
        )
    }

    static func store(_ result: AudioWaveformSpeechExtractionResult, for key: String) {
        guard result.waveform.duration.isFinite,
              result.waveform.duration > 0,
              result.speech.duration.isFinite,
              result.speech.duration > 0,
              let url = fileURL(for: key),
              let directory = cacheDirectory()
        else {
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
        appendUInt32(UInt32(headerData.count), to: &data)
        data.append(headerData)
        for peak in peaks {
            appendUInt32(peak.bitPattern, to: &data)
        }
        for range in ranges {
            appendUInt64(range.start.bitPattern, to: &data)
            appendUInt64(range.end.bitPattern, to: &data)
        }
        guard data.count <= maximumStoredBytes else {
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

    private static func appendUInt32(_ value: UInt32, to data: inout Data) {
        var littleEndian = value.littleEndian
        withUnsafeBytes(of: &littleEndian) { buffer in
            data.append(buffer.bindMemory(to: UInt8.self))
        }
    }

    private static func appendUInt64(_ value: UInt64, to data: inout Data) {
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

    private static func readUInt64(from data: Data, offset: Int) -> UInt64? {
        guard offset >= 0, data.count >= offset + MemoryLayout<UInt64>.size else {
            return nil
        }
        var rawValue: UInt64 = 0
        _ = withUnsafeMutableBytes(of: &rawValue) { buffer in
            data.copyBytes(to: buffer, from: offset..<(offset + MemoryLayout<UInt64>.size))
        }
        return UInt64(littleEndian: rawValue)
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

    init(
        waveformRequestID: UUID,
        speechRegionRequestID: UUID,
        asset: AVAsset,
        sourceID: String,
        cacheKey: String? = nil,
        durationHint: TimeInterval? = nil,
        fps: Double,
        sensitivitySettings: WaveformVADSensitivitySettings = .default,
        noiseSuppressionEnabled: Bool = false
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
    private nonisolated static let cacheSchema = "taption.waveform_speech_region_combined_cache.v2"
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
        startedAt: Date
    ) async -> AudioWaveformSpeechExtractionResult {
        await AudioWaveformSpeechExtractor.load(
            from: request.asset,
            sensitivitySettings: request.sensitivitySettings,
            noiseSuppressionEnabled: request.noiseSuppressionEnabled,
            waveformProgressHandler: waveformProgressPublisher(for: request, startedAt: startedAt),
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
                isCancelled: true,
                cacheHit: false,
                cacheSource: "cancelled"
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
            cacheHit: false,
            cacheSource: "cancelled"
        )
    }

    private nonisolated static func waveformProgressPublisher(
        for request: WaveformSpeechRegionCombinedAssetLoadRequest,
        startedAt: Date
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
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source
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
                return makeResult(
                    for: request,
                    waveform: cached.waveform,
                    elapsedMilliseconds: elapsedMilliseconds(since: start),
                    cacheHit: true,
                    cacheSource: cached.source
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

    nonisolated static func resetWaveformPeakCachesForTesting(includeDisk: Bool = true) async {
        await purgeMemoryCaches()
        if includeDisk {
            WaveformPeakDiskCache.removeAll()
        }
    }

    nonisolated static func purgeMemoryCaches() async {
        await WaveformAsyncPeakMemoizer.shared.removeAll()
        await WaveformSpeechRegionCombinedMemoizer.shared.removeAll()
    }
}
