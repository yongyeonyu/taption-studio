import AVFoundation
import CryptoKit
import Foundation
import TaptionFileSupportKit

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
    static let schemaVersion = 2
    private static let metadataFilename = "metadata.json.gz"
    private static let legacyMetadataFilename = "metadata.json"
    private static let maximumMetadataByteCount: Int64 = 1 * 1_024 * 1_024
    static let defaultMaximumEntryCount = 3
    static let defaultMaximumByteCount =
        TaptionManagedCacheBudgetPolicy.previewProxyMaximumByteCount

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
        let root = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        return TaptionManagedCacheTransactionCoordinator.withPreviewProxyRoot(
            root: root
        ) {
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
            guard metadataExists(in: entry, fileManager: fileManager) else {
                return .miss(.missingEntry)
            }
            guard var metadata = readMetadata(
                in: entry,
                fileManager: fileManager
            ),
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
            let size = (
                (try? fileManager.attributesOfItem(atPath: outputURL.path)[.size]) as? NSNumber
            )?.int64Value ?? 0
            guard size > 0 else {
                try? fileManager.removeItem(at: entry)
                return .miss(.emptyOutput)
            }
            metadata.lastAccessedAtMicros = timestampMicros(now)
            try? write(metadata, in: entry, fileManager: fileManager)
            return .hit(outputURL)
        }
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
        cachesDirectoryURL: URL? = nil,
        stagingCopy: ((URL, URL) throws -> Void)? = nil
    ) throws -> URL {
        guard let signature = AV1EncodedMediaCache.sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else { throw CocoaError(.fileReadUnknown) }
        let generatedByteCount = (
            (try? fileManager.attributesOfItem(
                atPath: generatedURL.path
            )[.size]) as? NSNumber
        )?.int64Value ?? 0
        guard generatedByteCount > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let ext = generatedURL.pathExtension.isEmpty ? "mp4" : generatedURL.pathExtension
        let filename = sourceURL.deletingPathExtension().lastPathComponent + "_proxy_" + plan.label + "." + ext
        let timestamp = timestampMicros(now)
        let metadata = Metadata(
            schemaVersion: schemaVersion,
            sourceSignature: signature,
            maximumWidth: Int(plan.maximumResolution.width),
            maximumHeight: Int(plan.maximumResolution.height),
            outputFilename: filename,
            createdAtMicros: timestamp,
            lastAccessedAtMicros: timestamp
        )
        let metadataData = try encoded(metadata)
        guard maximumEntryCount > 0,
              maximumByteCount > 0,
              generatedByteCount <= maximumByteCount,
              Int64(metadataData.count) <= maximumByteCount - generatedByteCount else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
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
        let stagingRoot = TaptionManagedCacheWorkspace
            .previewProxyStagingDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        let stagingEntry = stagingRoot.appendingPathComponent(
            UUID().uuidString,
            isDirectory: true
        )
        let generation = TaptionManagedCacheTransactionCoordinator
            .beginPreviewProxyStore(root: root)
        TaptionManagedCacheTransactionCoordinator
            .beginPreviewProxyStaging(stagingEntry)
        defer {
            TaptionManagedCacheTransactionCoordinator
                .endPreviewProxyStaging(stagingEntry)
            try? fileManager.removeItem(at: stagingEntry)
        }
        try fileManager.createDirectory(
            at: stagingRoot,
            withIntermediateDirectories: true
        )
        try fileManager.createDirectory(
            at: stagingEntry,
            withIntermediateDirectories: true
        )
        let outputURL = entry.appendingPathComponent(filename)
        let stagingOutputURL = stagingEntry.appendingPathComponent(filename)
        if let stagingCopy {
            try stagingCopy(generatedURL, stagingOutputURL)
        } else {
            try fileManager.copyItem(at: generatedURL, to: stagingOutputURL)
        }
        try TaptionGzip.writeVersionedCompressedAtomically(
            metadataData,
            to: stagingEntry.appendingPathComponent(metadataFilename),
            maximumInputByteCount: maximumMetadataByteCount
        )
        let publishedURL = try TaptionManagedCacheTransactionCoordinator
            .publishPreviewProxy(
                root: root,
                generation: generation
            ) {
            try fileManager.createDirectory(
                at: root,
                withIntermediateDirectories: true
            )
            try TaptionManagedCacheTransactionCoordinator.withActiveStorage(entry) {
                if fileManager.fileExists(atPath: entry.path) {
                    _ = try fileManager.replaceItemAt(
                        entry,
                        withItemAt: stagingEntry,
                        backupItemName: nil,
                        options: .usingNewMetadataOnly
                    )
                } else {
                    try fileManager.moveItem(at: stagingEntry, to: entry)
                }
            }
            trim(
                preserving: entry,
                maximumEntryCount: maximumEntryCount,
                maximumByteCount: maximumByteCount,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            return outputURL
        }
        guard let publishedURL else { throw CancellationError() }
        _ = TaptionManagedCacheWorkspace.enforceAggregateBudget(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        return publishedURL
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
            options: []
        ) else { return }
        let candidates = entries.compactMap { entry -> EvictionCandidate? in
            if entry.lastPathComponent.hasPrefix(".staging-") {
                try? fileManager.removeItem(at: entry)
                return nil
            }
            guard isManagedEntryDirectory(entry),
                  let metadata = readMetadata(
                    in: entry,
                    fileManager: fileManager
                  ),
                  metadata.schemaVersion == schemaVersion,
                  ((try? entry.appendingPathComponent(metadata.outputFilename)
                      .resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0 else {
                if entry != preserving,
                   isManagedEntryDirectory(entry) {
                    try? fileManager.removeItem(at: entry)
                }
                return nil
            }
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

    private static func isManagedEntryDirectory(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.count == 24
            && name.unicodeScalars.allSatisfy {
                (48...57).contains($0.value) || (97...102).contains($0.value)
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

    private static func metadataExists(
        in directory: URL,
        fileManager: FileManager
    ) -> Bool {
        fileManager.fileExists(
            atPath: directory.appendingPathComponent(metadataFilename).path
        ) || fileManager.fileExists(
            atPath: directory.appendingPathComponent(legacyMetadataFilename).path
        )
    }

    private static func readMetadata(
        in directory: URL,
        fileManager: FileManager
    ) -> Metadata? {
        let compressedURL = directory.appendingPathComponent(metadataFilename)
        if fileManager.fileExists(atPath: compressedURL.path) {
            if let stored = try? TaptionManagedCacheTransactionCoordinator
                    .withActiveStorage(compressedURL, {
                        try Data(contentsOf: compressedURL)
                    }),
               Int64(stored.count) <= maximumMetadataByteCount * 2 + 1_024,
               let data = TaptionGzip.decodeCompatible(
                    stored,
                    maximumOutputByteCount: Int(maximumMetadataByteCount),
                    allowsRaw: false
               ),
               let metadata = try? JSONDecoder().decode(Metadata.self, from: data) {
                return metadata
            }
        }

        let legacyURL = directory.appendingPathComponent(legacyMetadataFilename)
        guard let stored = try? TaptionManagedCacheTransactionCoordinator
                .withActiveStorage(legacyURL, {
                    try Data(contentsOf: legacyURL)
                }),
              Int64(stored.count) <= maximumMetadataByteCount * 2 + 1_024,
              let data = TaptionGzip.decodeCompatible(
                stored,
                maximumOutputByteCount: Int(maximumMetadataByteCount)
              ),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data) else {
            return nil
        }
        if (try? write(metadata, in: directory, fileManager: fileManager)) != nil {
            try? fileManager.removeItem(at: legacyURL)
        }
        return metadata
    }

    private static func write(
        _ metadata: Metadata,
        in directory: URL,
        fileManager: FileManager
    ) throws {
        let data = try encoded(metadata)
        let url = directory.appendingPathComponent(metadataFilename)
        try TaptionManagedCacheTransactionCoordinator.withActiveStorage(url) {
            _ = try TaptionGzip.writeVersionedCompressedAtomically(
                data,
                to: url,
                maximumInputByteCount: maximumMetadataByteCount
            )
        }
        guard let stored = try? Data(contentsOf: url),
              TaptionGzip.decodeCompatible(
                stored,
                maximumOutputByteCount: Int(maximumMetadataByteCount),
                allowsRaw: false
              ) == data else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func encoded(_ metadata: Metadata) throws -> Data {
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        return try encoder.encode(metadata)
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
