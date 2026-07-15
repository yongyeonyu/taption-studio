import AVFoundation
import CryptoKit
import Foundation

nonisolated struct VideoPreviewProxyPlan: Equatable, Sendable {
    let maximumResolution: CGSize
    let exportPresetName: String

    var label: String {
        "\(Int(maximumResolution.width))x\(Int(maximumResolution.height))"
    }
}

nonisolated enum VideoPreviewProxyPolicy {
    @MainActor static var maximumResolution: CGSize {
        let environment = ProcessInfo.processInfo.environment
        if let width = Int(environment["AISS_PREVIEW_PROXY_MAX_WIDTH"] ?? ""), width > 0 {
            let height = Int(environment["AISS_PREVIEW_PROXY_MAX_HEIGHT"] ?? "")
                ?? Int((Double(width) * 9.0 / 16.0).rounded())
            return CGSize(width: width, height: max(1, height))
        }
        return DeviceResourceManager.currentProfile().preferredPreviewMaximumResolution
    }

    static var isEnabled: Bool {
        guard let raw = ProcessInfo.processInfo.environment["AISS_PREVIEW_PROXY_ENABLED"] else {
            return true
        }
        return !["0", "false", "no", "off"].contains(raw.lowercased())
    }

    static func plan(
        sourceResolution: CGSize,
        maximumResolution: CGSize
    ) -> VideoPreviewProxyPlan? {
        guard isEnabled,
              sourceResolution.width > 0,
              sourceResolution.height > 0,
              maximumResolution.width > 0,
              maximumResolution.height > 0 else { return nil }
        let sourceLong = max(sourceResolution.width, sourceResolution.height)
        let targetLong = max(maximumResolution.width, maximumResolution.height)
        guard sourceLong > targetLong * 1.05 else { return nil }
        if targetLong <= 960 {
            return VideoPreviewProxyPlan(
                maximumResolution: CGSize(width: 960, height: 540),
                exportPresetName: AVAssetExportPreset960x540
            )
        }
        return VideoPreviewProxyPlan(
            maximumResolution: CGSize(width: 1280, height: 720),
            exportPresetName: AVAssetExportPreset1280x720
        )
    }
}

nonisolated enum VideoPreviewProxyCache {
    static let schemaVersion = 1
    static let defaultMaximumEntryCount = 3
    static let defaultMaximumByteCount: Int64 = 2 * 1_024 * 1_024 * 1_024

    enum MissReason: String, Equatable, Sendable {
        case missingSourceMetadata = "missing_source_metadata"
        case missingEntry = "missing_entry"
        case unreadableMetadata = "unreadable_metadata"
        case staleSource = "stale_source"
        case missingOutput = "missing_output"
        case emptyOutput = "empty_output"
    }

    enum LookupResult: Equatable, Sendable {
        case hit(URL)
        case miss(MissReason)
    }

    private struct Metadata: Codable, Sendable {
        let schemaVersion: Int
        let sourceSignature: AV1EncodedMediaCache.SourceSignature
        let maximumWidth: Int
        let maximumHeight: Int
        let outputFilename: String
        let createdAtMicros: Int64
        var lastAccessedAtMicros: Int64
    }

    private struct EvictionCandidate {
        let directoryURL: URL
        let lastAccessedAtMicros: Int64
        let byteCount: Int64
    }

    static func lookup(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        plan: VideoPreviewProxyPlan,
        now: Date = Date(),
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> LookupResult {
        guard let signature = AV1EncodedMediaCache.sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else { return .miss(.missingSourceMetadata) }
        let entry = entryDirectory(
            sourceURL: sourceURL,
            plan: plan,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let metadataURL = entry.appendingPathComponent("metadata.json")
        guard fileManager.fileExists(atPath: metadataURL.path) else { return .miss(.missingEntry) }
        guard let data = try? Data(contentsOf: metadataURL),
              var metadata = try? JSONDecoder().decode(Metadata.self, from: data),
              metadata.schemaVersion == schemaVersion else {
            return .miss(.unreadableMetadata)
        }
        let targetMatches = metadata.maximumWidth == Int(plan.maximumResolution.width)
            && metadata.maximumHeight == Int(plan.maximumResolution.height)
        guard metadata.sourceSignature == signature, targetMatches else {
            try? fileManager.removeItem(at: entry)
            return .miss(.staleSource)
        }
        let outputURL = entry.appendingPathComponent(metadata.outputFilename)
        guard fileManager.fileExists(atPath: outputURL.path) else {
            try? fileManager.removeItem(at: entry)
            return .miss(.missingOutput)
        }
        let size = ((try? fileManager.attributesOfItem(atPath: outputURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard size > 0 else {
            try? fileManager.removeItem(at: entry)
            return .miss(.emptyOutput)
        }
        metadata.lastAccessedAtMicros = timestampMicros(now)
        try? write(metadata, to: metadataURL)
        return .hit(outputURL)
    }

    @discardableResult
    static func store(
        generatedURL: URL,
        sourceURL: URL,
        sourceDuration: TimeInterval,
        plan: VideoPreviewProxyPlan,
        now: Date = Date(),
        maximumEntryCount: Int = defaultMaximumEntryCount,
        maximumByteCount: Int64 = defaultMaximumByteCount,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) throws -> URL {
        guard let signature = AV1EncodedMediaCache.sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else { throw CocoaError(.fileReadUnknown) }
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let entry = entryDirectory(
            sourceURL: sourceURL,
            plan: plan,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        if fileManager.fileExists(atPath: entry.path) { try fileManager.removeItem(at: entry) }
        try fileManager.createDirectory(at: entry, withIntermediateDirectories: true)
        let ext = generatedURL.pathExtension.isEmpty ? "mp4" : generatedURL.pathExtension
        let filename = sourceURL.deletingPathExtension().lastPathComponent + "_proxy_" + plan.label + "." + ext
        let outputURL = entry.appendingPathComponent(filename)
        do {
            try fileManager.copyItem(at: generatedURL, to: outputURL)
            let timestamp = timestampMicros(now)
            try write(
                Metadata(
                    schemaVersion: schemaVersion,
                    sourceSignature: signature,
                    maximumWidth: Int(plan.maximumResolution.width),
                    maximumHeight: Int(plan.maximumResolution.height),
                    outputFilename: filename,
                    createdAtMicros: timestamp,
                    lastAccessedAtMicros: timestamp
                ),
                to: entry.appendingPathComponent("metadata.json")
            )
            trim(
                preserving: entry,
                maximumEntryCount: maximumEntryCount,
                maximumByteCount: maximumByteCount,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            return outputURL
        } catch {
            try? fileManager.removeItem(at: entry)
            throw error
        }
    }

    private static func entryDirectory(
        sourceURL: URL,
        plan: VideoPreviewProxyPlan,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) -> URL {
        let key = sourceURL.standardizedFileURL.path + "|" + plan.label
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).appendingPathComponent(String(digest.prefix(24)), isDirectory: true)
    }

    private static func trim(
        preserving: URL,
        maximumEntryCount: Int,
        maximumByteCount: Int64,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) {
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        guard let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let candidates = entries.compactMap { entry -> EvictionCandidate? in
            guard let data = try? Data(contentsOf: entry.appendingPathComponent("metadata.json")),
                  let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else { return nil }
            return EvictionCandidate(
                directoryURL: entry,
                lastAccessedAtMicros: metadata.lastAccessedAtMicros,
                byteCount: directoryByteCount(entry, fileManager: fileManager)
            )
        }.sorted { $0.lastAccessedAtMicros < $1.lastAccessedAtMicros }
        var totalBytes = candidates.reduce(Int64(0)) { $0 + $1.byteCount }
        var totalEntries = candidates.count
        for candidate in candidates where candidate.directoryURL != preserving {
            guard totalEntries > max(1, maximumEntryCount)
                    || totalBytes > max(1, maximumByteCount) else { break }
            guard (try? fileManager.removeItem(at: candidate.directoryURL)) != nil else { continue }
            totalEntries -= 1
            totalBytes -= candidate.byteCount
        }
    }

    private static func directoryByteCount(_ directory: URL, fileManager: FileManager) -> Int64 {
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        var total: Int64 = 0
        while let url = enumerator?.nextObject() as? URL {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }

    private static func write(_ metadata: Metadata, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(metadata).write(to: url, options: .atomic)
    }

    private static func timestampMicros(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
    }
}

nonisolated enum VideoPreviewProxyService {
    static func generateAndStore(
        sourceURL: URL,
        sourceDuration: TimeInterval,
        plan: VideoPreviewProxyPlan,
        fileManager: FileManager = .default
    ) async throws -> URL {
        let directory = TaptionTemporaryWorkspace.videoCompatibilityDirectory(fileManager: fileManager)
        try TaptionTemporaryWorkspace.ensureDirectory(directory, fileManager: fileManager)
        let temporaryURL = directory
            .appendingPathComponent("preview-proxy-\(UUID().uuidString)")
            .appendingPathExtension("mp4")
        try? fileManager.removeItem(at: temporaryURL)
        let asset = AVURLAsset(url: sourceURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: plan.exportPresetName) else {
            throw NSError(
                domain: "VideoPreviewProxy",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Preview proxy export preset is unavailable."]
            )
        }
        let outputType: AVFileType = session.supportedFileTypes.contains(.mp4) ? .mp4 : .mov
        let resolvedTemporaryURL = outputType == .mp4
            ? temporaryURL
            : temporaryURL.deletingPathExtension().appendingPathExtension("mov")
        defer { try? fileManager.removeItem(at: resolvedTemporaryURL) }
        let cancellationHandle = VideoPreviewProxyExportCancellationHandle(session)
        try await withTaskCancellationHandler {
            try await session.export(to: resolvedTemporaryURL, as: outputType)
        } onCancel: {
            cancellationHandle.cancel()
        }
        guard fileManager.fileExists(atPath: resolvedTemporaryURL.path) else {
            throw NSError(
                domain: "VideoPreviewProxy",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Preview proxy output was not created."]
            )
        }
        return try VideoPreviewProxyCache.store(
            generatedURL: resolvedTemporaryURL,
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            plan: plan,
            fileManager: fileManager
        )
    }
}

/// `AVAssetExportSession` is not declared `Sendable`, but cancellation is a
/// documented thread-safe operation. Keep the unchecked boundary narrow and
/// expose only that operation to the `@Sendable` cancellation handler.
private nonisolated final class VideoPreviewProxyExportCancellationHandle: @unchecked Sendable {
    private let session: AVAssetExportSession

    init(_ session: AVAssetExportSession) {
        self.session = session
    }

    func cancel() {
        session.cancelExport()
    }
}
