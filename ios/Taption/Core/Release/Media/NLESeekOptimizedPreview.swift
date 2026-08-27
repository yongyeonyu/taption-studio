import AVFoundation
import CoreGraphics
import CryptoKit
import Foundation

nonisolated struct NLESeekOptimizedPreviewPlan: Equatable, Sendable {
    let renderSize: CGSize
    let keyFrameInterval: Int
    let averageBitRate: Int

    var label: String {
        "\(Int(renderSize.width))x\(Int(renderSize.height))-gop\(keyFrameInterval)"
    }
}

nonisolated enum NLESeekOptimizedPreviewPolicy {
    static let maximumLongEdge: CGFloat = 960
    static let keyFrameIntervalSeconds = 0.2
    static let minimumAverageBitRate = 2_000_000
    static let maximumAverageBitRate = 5_000_000

    static func plan(
        sourceSize: CGSize,
        fps: Double
    ) -> NLESeekOptimizedPreviewPlan? {
        let sourceWidth = abs(sourceSize.width)
        let sourceHeight = abs(sourceSize.height)
        guard sourceWidth >= 2, sourceHeight >= 2 else { return nil }
        let scale = min(
            1,
            maximumLongEdge / max(sourceWidth, sourceHeight)
        )
        let renderSize = CGSize(
            width: evenDimension(sourceWidth * scale),
            height: evenDimension(sourceHeight * scale)
        )
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let keyFrameInterval = max(
            1,
            Int((normalizedFPS * keyFrameIntervalSeconds).rounded())
        )
        let pixelRate = renderSize.width * renderSize.height * normalizedFPS
        let averageBitRate = min(
            maximumAverageBitRate,
            max(minimumAverageBitRate, Int((pixelRate * 0.12).rounded()))
        )
        return NLESeekOptimizedPreviewPlan(
            renderSize: renderSize,
            keyFrameInterval: keyFrameInterval,
            averageBitRate: averageBitRate
        )
    }

    static func videoOutputSettings(
        plan: NLESeekOptimizedPreviewPlan,
        fps: Double
    ) -> [String: Any] {
        [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(plan.renderSize.width),
            AVVideoHeightKey: Int(plan.renderSize.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: plan.averageBitRate,
                AVVideoMaxKeyFrameIntervalKey: plan.keyFrameInterval,
                AVVideoMaxKeyFrameIntervalDurationKey:
                    keyFrameIntervalSeconds,
                AVVideoExpectedSourceFrameRateKey:
                    Int(FrameClockSync.normalizeFPS(fps).rounded()),
                AVVideoAllowFrameReorderingKey: false,
                AVVideoProfileLevelKey:
                    AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
    }

    private static func evenDimension(_ value: CGFloat) -> CGFloat {
        let rounded = max(2, Int(value.rounded()))
        return CGFloat(rounded.isMultiple(of: 2) ? rounded : rounded - 1)
    }
}

nonisolated enum NLESeekOptimizedPreviewSourceIdentity {
    static func fileCacheKey(
        baseKey: String,
        sourceURL: URL,
        sourceDuration: TimeInterval,
        fileManager: FileManager = .default
    ) -> String? {
        guard let signature = AV1EncodedMediaCache.sourceSignature(
            sourceURL: sourceURL,
            sourceDuration: sourceDuration,
            fileManager: fileManager
        ) else {
            return nil
        }
        return [
            baseKey,
            "bytes=\(signature.fileSize)",
            "mtime_us=\(signature.modificationTimeMicros)",
            "duration_us=\(signature.durationMicros)"
        ].joined(separator: "|")
    }
}

nonisolated enum NLESeekOptimizedPreviewCache {
    static let schemaVersion = 2
    static let maximumEntryCount = 4
    static let maximumByteCount =
        TaptionManagedCacheBudgetPolicy.nleSeekPreviewMaximumByteCount

    enum MissReason: String, Equatable, Sendable {
        case missingEntry = "missing_entry"
        case unreadableMetadata = "unreadable_metadata"
        case staleSource = "stale_source"
        case missingOutput = "missing_output"
        case emptyOutput = "empty_output"
        case corruptOutput = "corrupt_output"
    }

    enum LookupResult: Equatable, Sendable {
        case hit(URL)
        case miss(MissReason)
    }

    private struct Metadata: Codable {
        let schemaVersion: Int
        let sourceKey: String
        let sourceFPSMilliframe: Int
        let sourceTotalFrames: Int
        let planLabel: String
        let outputFilename: String
        let outputByteCount: Int64
    }

    private static let metadataFilename = "metadata.json.gz"
    private static let legacyMetadataFilename = "metadata.json"
    private static let maximumMetadataByteCount: Int64 = 1 * 1_024 * 1_024

    static func lookup(
        sourceKey: String,
        sourceFPS: Double,
        sourceTotalFrames: Int,
        plan: NLESeekOptimizedPreviewPlan,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL? {
        guard case .hit(let url) = lookupResult(
            sourceKey: sourceKey,
            sourceFPS: sourceFPS,
            sourceTotalFrames: sourceTotalFrames,
            plan: plan,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ) else {
            return nil
        }
        return url
    }

    static func lookupResult(
        sourceKey: String,
        sourceFPS: Double,
        sourceTotalFrames: Int,
        plan: NLESeekOptimizedPreviewPlan,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> LookupResult {
        let sharedRoot = TaptionManagedCacheWorkspace
            .previewProxyCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        return TaptionManagedCacheTransactionCoordinator.withPreviewProxyRoot(
            root: sharedRoot
        ) {
            let directory = entryDirectory(
                sourceKey: sourceKey,
                plan: plan,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            guard metadataExists(in: directory, fileManager: fileManager) else {
                try? fileManager.removeItem(at: directory)
                return .miss(.missingEntry)
            }
            guard let metadata = readMetadata(
                in: directory,
                fileManager: fileManager
            ) else {
                try? fileManager.removeItem(at: directory)
                return .miss(.unreadableMetadata)
            }
            guard metadata.schemaVersion == schemaVersion,
                  metadata.sourceKey == sourceKey,
                  metadata.sourceFPSMilliframe == fpsMilliframe(sourceFPS),
                  metadata.sourceTotalFrames == sourceTotalFrames,
                  metadata.planLabel == plan.label,
                  metadata.outputFilename
                    == "nle-seek-preview-\(plan.label).mp4" else {
                try? fileManager.removeItem(at: directory)
                return .miss(.staleSource)
            }
            let outputURL = directory.appendingPathComponent(
                metadata.outputFilename
            )
            guard fileManager.fileExists(atPath: outputURL.path) else {
                try? fileManager.removeItem(at: directory)
                return .miss(.missingOutput)
            }
            let byteCount = (
                (try? fileManager.attributesOfItem(
                    atPath: outputURL.path
                )[.size]) as? NSNumber
            )?.int64Value ?? 0
            guard byteCount > 0 else {
                try? fileManager.removeItem(at: directory)
                return .miss(.emptyOutput)
            }
            guard byteCount == metadata.outputByteCount else {
                try? fileManager.removeItem(at: directory)
                return .miss(.corruptOutput)
            }
            try? fileManager.setAttributes(
                [.modificationDate: Date()],
                ofItemAtPath: directory.path
            )
            return .hit(outputURL)
        }
    }

    @discardableResult
    static func store(
        generatedURL: URL,
        sourceKey: String,
        sourceFPS: Double,
        sourceTotalFrames: Int,
        plan: NLESeekOptimizedPreviewPlan,
        maximumEntryCount: Int =
            NLESeekOptimizedPreviewCache.maximumEntryCount,
        maximumByteCount: Int64 =
            NLESeekOptimizedPreviewCache.maximumByteCount,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        stagingCopy: ((URL, URL) throws -> Void)? = nil
    ) throws -> URL {
        let generatedByteCount = (
            (try? fileManager.attributesOfItem(
                atPath: generatedURL.path
            )[.size]) as? NSNumber
        )?.int64Value ?? 0
        guard generatedByteCount > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let outputFilename = "nle-seek-preview-\(plan.label).mp4"
        let metadata = Metadata(
            schemaVersion: schemaVersion,
            sourceKey: sourceKey,
            sourceFPSMilliframe: fpsMilliframe(sourceFPS),
            sourceTotalFrames: sourceTotalFrames,
            planLabel: plan.label,
            outputFilename: outputFilename,
            outputByteCount: generatedByteCount
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let metadataData = try encoder.encode(metadata)
        guard maximumByteCount > 0,
              generatedByteCount <= maximumByteCount,
              Int64(metadataData.count) <= maximumByteCount - generatedByteCount else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        let root = rootDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let entry = entryDirectory(
            sourceKey: sourceKey,
            plan: plan,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let sharedRoot = TaptionManagedCacheWorkspace
            .previewProxyCacheDirectory(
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
            .beginPreviewProxyStore(root: sharedRoot)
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
        let outputURL = entry.appendingPathComponent(outputFilename)
        let stagingOutputURL = stagingEntry.appendingPathComponent(
            outputFilename
        )
        if let stagingCopy {
            try stagingCopy(generatedURL, stagingOutputURL)
        } else {
            try fileManager.copyItem(
                at: generatedURL,
                to: stagingOutputURL
            )
        }
        try TaptionGzip.writeVersionedCompressedAtomically(
            metadataData,
            to: stagingEntry.appendingPathComponent(metadataFilename),
            maximumInputByteCount: maximumMetadataByteCount
        )
        let publishedURL = try TaptionManagedCacheTransactionCoordinator
            .publishPreviewProxy(
                root: sharedRoot,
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
                root: root,
                maximumEntryCount: max(1, maximumEntryCount),
                maximumByteCount: maximumByteCount,
                fileManager: fileManager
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

    private static func rootDirectory(
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) -> URL {
        TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).appendingPathComponent("nle-seek", isDirectory: true)
    }

    private static func entryDirectory(
        sourceKey: String,
        plan: NLESeekOptimizedPreviewPlan,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) -> URL {
        let key = "\(sourceKey)|\(plan.label)"
        let digest = SHA256.hash(data: Data(key.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return rootDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).appendingPathComponent(
            String(digest.prefix(24)),
            isDirectory: true
        )
    }

    private static func trim(
        preserving entry: URL,
        root: URL,
        maximumEntryCount: Int,
        maximumByteCount: Int64,
        fileManager: FileManager
    ) {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else { return }
        let candidates = entries.compactMap { candidate -> (
            url: URL,
            modifiedAt: Date,
            byteCount: Int64
        )? in
            if candidate.lastPathComponent.hasPrefix(".staging-") {
                try? fileManager.removeItem(at: candidate)
                return nil
            }
            guard isManagedEntryDirectory(candidate) else { return nil }
            guard let metadata = readMetadata(
                    in: candidate,
                    fileManager: fileManager
                  ),
                  metadata.schemaVersion == schemaVersion,
                  metadata.outputByteCount > 0 else {
                if candidate != entry {
                    try? fileManager.removeItem(at: candidate)
                }
                return nil
            }
            let outputURL = candidate.appendingPathComponent(metadata.outputFilename)
            let actualByteCount = (
                (try? fileManager.attributesOfItem(
                    atPath: outputURL.path
                )[.size]) as? NSNumber
            )?.int64Value ?? 0
            guard actualByteCount == metadata.outputByteCount else {
                if candidate != entry {
                    try? fileManager.removeItem(at: candidate)
                }
                return nil
            }
            return (
                url: candidate,
                modifiedAt: (
                    try? candidate.resourceValues(
                        forKeys: [.contentModificationDateKey]
                    ).contentModificationDate
                ) ?? .distantPast,
                byteCount: directoryByteCount(
                    candidate,
                    fileManager: fileManager
                )
            )
        }.sorted { $0.modifiedAt < $1.modifiedAt }
        var entryCount = candidates.count
        var byteCount = candidates.reduce(Int64(0)) {
            $0 + $1.byteCount
        }
        for candidate in candidates where candidate.url != entry {
            guard entryCount > maximumEntryCount
                    || byteCount > maximumByteCount else {
                break
            }
            guard (try? fileManager.removeItem(at: candidate.url)) != nil else {
                continue
            }
            entryCount -= 1
            byteCount -= candidate.byteCount
        }
    }

    private static func isManagedEntryDirectory(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name.count == 24
            && name.unicodeScalars.allSatisfy {
                (48...57).contains($0.value) || (97...102).contains($0.value)
            }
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
        if (try? writeMetadata(metadata, in: directory)) != nil {
            try? fileManager.removeItem(at: legacyURL)
        }
        return metadata
    }

    private static func writeMetadata(
        _ metadata: Metadata,
        in directory: URL
    ) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(metadata)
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

    private static func directoryByteCount(
        _ directory: URL,
        fileManager: FileManager
    ) -> Int64 {
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        var total: Int64 = 0
        while let url = enumerator?.nextObject() as? URL {
            let values = try? url.resourceValues(
                forKeys: [.isRegularFileKey, .fileSizeKey]
            )
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }

    private static func fpsMilliframe(_ fps: Double) -> Int {
        Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
    }
}

nonisolated enum NLESeekOptimizedPreviewTemporaryOutput {
    static func withFile<T: Sendable>(
        directoryURL: URL,
        fileManager: FileManager = .default,
        operation: (URL) async throws -> T
    ) async throws -> T {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        let temporaryURL = directoryURL
            .appendingPathComponent(
                "nle-seek-preview-\(UUID().uuidString)"
            )
            .appendingPathExtension("mp4")
        defer { try? fileManager.removeItem(at: temporaryURL) }
        return try await operation(temporaryURL)
    }
}

nonisolated struct NLESeekOptimizedPreviewArtifact: Sendable {
    let url: URL
    let videoSampleCount: Int
    let audioSampleCount: Int
    let elapsedMilliseconds: Int
    let byteCount: Int
}

nonisolated enum NLESeekOptimizedPreviewVideoComposition {
    static func aspectFitTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform,
        renderSize: CGSize
    ) -> CGAffineTransform? {
        let transformedRect = CGRect(origin: .zero, size: naturalSize)
            .applying(preferredTransform)
            .standardized
        guard transformedRect.minX.isFinite,
              transformedRect.minY.isFinite,
              transformedRect.width.isFinite,
              transformedRect.height.isFinite,
              transformedRect.width > 0,
              transformedRect.height > 0,
              renderSize.width.isFinite,
              renderSize.height.isFinite,
              renderSize.width > 0,
              renderSize.height > 0 else {
            return nil
        }
        let scale = min(
            renderSize.width / transformedRect.width,
            renderSize.height / transformedRect.height
        )
        guard scale.isFinite, scale > 0 else { return nil }
        let scaledSize = CGSize(
            width: transformedRect.width * scale,
            height: transformedRect.height * scale
        )
        return preferredTransform
            .concatenating(
                CGAffineTransform(
                    translationX: -transformedRect.minX,
                    y: -transformedRect.minY
                )
            )
            .concatenating(
                CGAffineTransform(scaleX: scale, y: scale)
            )
            .concatenating(
                CGAffineTransform(
                    translationX:
                        (renderSize.width - scaledSize.width) / 2,
                    y:
                        (renderSize.height - scaledSize.height) / 2
                )
            )
    }

    static func make(
        asset: AVAsset,
        videoTrack: AVAssetTrack,
        sourceFPS: Double,
        plan: NLESeekOptimizedPreviewPlan
    ) async throws -> AVMutableVideoComposition {
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(
            .preferredTransform
        )
        let duration = try await asset.load(.duration)
        guard duration.isValid,
              duration.isNumeric,
              duration > .zero,
              let transform = aspectFitTransform(
                  naturalSize: naturalSize,
                  preferredTransform: preferredTransform,
                  renderSize: plan.renderSize
              ) else {
            throw NLESeekOptimizedPreviewService.error(
                code: 10,
                message: "NLE preview video geometry is invalid."
            )
        }

        let composition = AVMutableVideoComposition()
        composition.renderSize = plan.renderSize
        composition.frameDuration = FrameClockSync.cmTime(
            for: 1,
            fps: sourceFPS
        )
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(
            start: .zero,
            duration: duration
        )
        instruction.backgroundColor = CGColor(gray: 0, alpha: 1)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(
            assetTrack: videoTrack
        )
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        composition.instructions = [instruction]
        return composition
    }
}

nonisolated enum NLESeekOptimizedPreviewService {
    static func generateArtifactAndStore(
        asset: AVAsset,
        sourceKey: String,
        sourceFPS: Double,
        sourceTotalFrames: Int,
        plan: NLESeekOptimizedPreviewPlan,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil
    ) async throws -> NLESeekOptimizedPreviewArtifact {
        let directory = temporaryDirectoryURL
            ?? TaptionTemporaryWorkspace.videoCompatibilityDirectory()
        let startedAt = ProcessInfo.processInfo.systemUptime
        return try await NLESeekOptimizedPreviewTemporaryOutput.withFile(
            directoryURL: directory,
            fileManager: fileManager
        ) { temporaryURL in
            let counts = try await encode(
                asset: asset,
                outputURL: temporaryURL,
                sourceFPS: sourceFPS,
                plan: plan
            )
            try Task.checkCancellation()
            let cachedURL = try NLESeekOptimizedPreviewCache.store(
                generatedURL: temporaryURL,
                sourceKey: sourceKey,
                sourceFPS: sourceFPS,
                sourceTotalFrames: sourceTotalFrames,
                plan: plan,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            let byteCount = (
                (try? fileManager.attributesOfItem(
                    atPath: cachedURL.path
                )[.size]) as? NSNumber
            )?.intValue ?? 0
            return NLESeekOptimizedPreviewArtifact(
                url: cachedURL,
                videoSampleCount: counts.video,
                audioSampleCount: counts.audio,
                elapsedMilliseconds: max(
                    0,
                    Int(
                        (
                            ProcessInfo.processInfo.systemUptime - startedAt
                        ) * 1_000
                    )
                ),
                byteCount: byteCount
            )
        }
    }

    private static func encode(
        asset: AVAsset,
        outputURL: URL,
        sourceFPS: Double,
        plan: NLESeekOptimizedPreviewPlan
    ) async throws -> (video: Int, audio: Int) {
        try Task.checkCancellation()
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            throw error(code: 1, message: "NLE preview has no video track.")
        }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let videoComposition = try await
            NLESeekOptimizedPreviewVideoComposition.make(
                asset: asset,
                videoTrack: videoTrack,
                sourceFPS: sourceFPS,
                plan: plan
            )

        let reader = try AVAssetReader(asset: asset)
        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: [videoTrack],
            videoSettings: [
                kCVPixelBufferPixelFormatTypeKey as String:
                    kCVPixelFormatType_32BGRA
            ]
        )
        videoOutput.videoComposition = videoComposition
        videoOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOutput) else {
            throw error(
                code: 3,
                message: "NLE preview video reader is unavailable."
            )
        }
        reader.add(videoOutput)

        var audioOutput: AVAssetReaderAudioMixOutput?
        if !audioTracks.isEmpty {
            let output = AVAssetReaderAudioMixOutput(
                audioTracks: audioTracks,
                audioSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ]
            )
            output.alwaysCopiesSampleData = false
            if reader.canAdd(output) {
                reader.add(output)
                audioOutput = output
            }
        }

        try? FileManager.default.removeItem(at: outputURL)
        let writer = try AVAssetWriter(
            outputURL: outputURL,
            fileType: .mp4
        )
        let videoInput = AVAssetWriterInput(
            mediaType: .video,
            outputSettings:
                NLESeekOptimizedPreviewPolicy.videoOutputSettings(
                    plan: plan,
                    fps: sourceFPS
                )
        )
        videoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput) else {
            throw error(
                code: 4,
                message: "NLE preview video writer is unavailable."
            )
        }
        writer.add(videoInput)

        var audioInput: AVAssetWriterInput?
        if audioOutput != nil {
            let input = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 160_000
                ]
            )
            input.expectsMediaDataInRealTime = false
            if writer.canAdd(input) {
                writer.add(input)
                audioInput = input
            } else {
                audioOutput = nil
            }
        }

        guard writer.startWriting(), reader.startReading() else {
            throw writer.error
                ?? reader.error
                ?? error(code: 5, message: "NLE preview encode did not start.")
        }
        writer.startSession(atSourceTime: .zero)
        let counts: (Int, Int)
        do {
            let videoPump = NLESeekOptimizedPreviewSamplePump(
                output: videoOutput,
                input: videoInput
            )
            let audioPump = {
                guard let audioOutput, let audioInput else {
                    return nil as NLESeekOptimizedPreviewSamplePump?
                }
                return NLESeekOptimizedPreviewSamplePump(
                    output: audioOutput,
                    input: audioInput
                )
            }()
            async let videoSampleCount = videoPump.writeSamples()
            async let audioSampleCount = audioPump?.writeSamples() ?? 0
            counts = try await (videoSampleCount, audioSampleCount)
            guard counts.0 > 0 else {
                throw error(
                    code: 6,
                    message: "NLE preview encoded no video frames."
                )
            }
        } catch {
            reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        guard reader.status != .failed else {
            writer.cancelWriting()
            throw reader.error
                ?? error(code: 7, message: "NLE preview reader failed.")
        }
        await withCheckedContinuation {
            (continuation: CheckedContinuation<Void, Never>) in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            throw writer.error
                ?? error(code: 8, message: "NLE preview writer failed.")
        }
        return (counts.0, counts.1)
    }

    fileprivate static func error(code: Int, message: String) -> NSError {
        NSError(
            domain: "NLESeekOptimizedPreview",
            code: code,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }
}

/// Each pump exclusively owns one reader output and one writer input while
/// audio and video are drained concurrently. AVFoundation does not mark these
/// reference types as Sendable, so the ownership boundary is explicit here.
private nonisolated final class NLESeekOptimizedPreviewSamplePump:
    @unchecked Sendable
{
    private let output: AVAssetReaderOutput
    private let input: AVAssetWriterInput

    init(
        output: AVAssetReaderOutput,
        input: AVAssetWriterInput
    ) {
        self.output = output
        self.input = input
    }

    func writeSamples() async throws -> Int {
        var sampleCount = 0
        while true {
            if Task.isCancelled {
                throw CancellationError()
            }
            if BackgroundAnalysisInteractionGate.shared.isInteractionActive
                || sampleCount.isMultiple(of: 8) {
                try await BackgroundAnalysisCheckpointPolicy.checkpoint()
            }
            guard input.isReadyForMoreMediaData else {
                try await Task.sleep(nanoseconds: 2_000_000)
                continue
            }
            guard let sample = output.copyNextSampleBuffer() else { break }
            guard input.append(sample) else {
                throw NLESeekOptimizedPreviewService.error(
                    code: 9,
                    message: "NLE preview sample append failed."
                )
            }
            sampleCount += 1
        }
        input.markAsFinished()
        return sampleCount
    }
}
