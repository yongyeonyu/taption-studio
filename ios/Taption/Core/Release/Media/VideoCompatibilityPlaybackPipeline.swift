import AVFoundation
import Foundation

enum VideoCompatibilityWaveformSource {
    case url(URL)
    case asset(AVAsset, sourceID: String, cacheKey: String?)
}

struct ResolvedVideoCompatibilityPlaybackAsset {
    let playbackAsset: AVAsset
    let metadataAsset: AVAsset
    let playbackSource: String
    let runtimeOverrides: ContentViewModel.LoadedMediaRuntimeOverrides?
    let waveformSource: VideoCompatibilityWaveformSource
}

enum VideoCompatibilityPlaybackPipelineError: Error, Equatable, LocalizedError {
    case hevcProxyUnavailable
    case hevcProxyExportFailed(String)

    var errorDescription: String? {
        switch self {
        case .hevcProxyUnavailable:
            return "AV1 compatibility playback is unavailable on this device."
        case .hevcProxyExportFailed(let reason):
            return "AV1 compatibility preparation failed: \(reason)"
        }
    }
}

enum VideoCompatibilityPlaybackPipeline {
    static func resolveFileURL(
        _ url: URL,
        sourceName: String
    ) async throws -> ResolvedVideoCompatibilityPlaybackAsset {
        let asset = previewAsset(for: url)
        let passthroughSource = VideoCompatibilityWaveformSource.url(url)
        return try await resolve(
            asset: asset,
            sourceName: sourceName,
            passthroughWaveformSource: passthroughSource,
            passthroughPlaybackSource: "file_direct",
            compatibilityPlaybackSource: "file_hevc_proxy"
        )
    }

    static func resolvePhotoLibraryAsset(
        _ video: PhotoLibraryVideoPlaybackAsset
    ) async throws -> ResolvedVideoCompatibilityPlaybackAsset {
        let passthroughSource = VideoCompatibilityWaveformSource.asset(
            video.asset,
            sourceID: video.displayName,
            cacheKey: "photo-library:\(video.localIdentifier)"
        )
        return try await resolve(
            asset: video.asset,
            sourceName: video.displayName,
            passthroughWaveformSource: passthroughSource,
            passthroughPlaybackSource: "photos_direct",
            compatibilityPlaybackSource: "photos_hevc_proxy"
        )
    }

    private static func resolve(
        asset: AVAsset,
        sourceName: String,
        passthroughWaveformSource: VideoCompatibilityWaveformSource,
        passthroughPlaybackSource: String,
        compatibilityPlaybackSource: String
    ) async throws -> ResolvedVideoCompatibilityPlaybackAsset {
        let metadata = await VideoFileMetadata.load(from: asset)
        let sourceProfile = BurnedSubtitleVideoEncodingPolicy.sourceProfile(from: metadata)
        guard sourceProfile.requiresCompatibilityProxy else {
            return ResolvedVideoCompatibilityPlaybackAsset(
                playbackAsset: asset,
                metadataAsset: asset,
                playbackSource: passthroughPlaybackSource,
                runtimeOverrides: nil,
                waveformSource: passthroughWaveformSource
            )
        }

        let proxyURL = try await makeHEVCProxy(
            from: asset,
            sourceProfile: sourceProfile,
            sourceName: sourceName
        )
        let proxyAsset = previewAsset(for: proxyURL)
        return ResolvedVideoCompatibilityPlaybackAsset(
            playbackAsset: proxyAsset,
            metadataAsset: asset,
            playbackSource: compatibilityPlaybackSource,
            runtimeOverrides: ContentViewModel.LoadedMediaRuntimeOverrides(
                exportSource: .fileURL(proxyURL),
                waveformSourceID: sourceName,
                waveformCacheKey: compatibilityWaveformCacheKey(for: proxyURL)
            ),
            waveformSource: .asset(
                proxyAsset,
                sourceID: sourceName,
                cacheKey: compatibilityWaveformCacheKey(for: proxyURL)
            )
        )
    }

    private static func makeHEVCProxy(
        from asset: AVAsset,
        sourceProfile: BurnedSubtitleVideoSourceProfile,
        sourceName: String
    ) async throws -> URL {
        let exportAsset = await AVAssetExportSessionFeasibility.makeExportComposition(from: asset) ?? asset
        let presetCandidates = BurnedSubtitleVideoEncodingPolicy.hevcPresetCandidates(
            renderWidth: max(2, sourceProfile.resolutionWidth),
            renderHeight: max(2, sourceProfile.resolutionHeight)
        )
        guard let exportSessionChoice = exportSessionChoice(
            asset: exportAsset,
            presetCandidates: presetCandidates
        ) else {
            throw VideoCompatibilityPlaybackPipelineError.hevcProxyUnavailable
        }

        let outputDirectory = try TaptionTemporaryWorkspace.makeScopedDirectory(
            in: TaptionTemporaryWorkspace.videoCompatibilityDirectory(),
            prefix: "av1-hevc-proxy"
        )
        let outputURL = outputDirectory.appendingPathComponent(
            "\(sanitizedStem(sourceName)).\(exportSessionChoice.fileExtension)"
        )
        try? FileManager.default.removeItem(at: outputURL)

        let session = exportSessionChoice.session
        session.shouldOptimizeForNetworkUse = false
        session.canPerformMultiplePassesOverSourceMediaData = false

        do {
            try await session.export(to: outputURL, as: exportSessionChoice.fileType)
        } catch {
            throw VideoCompatibilityPlaybackPipelineError.hevcProxyExportFailed(error.localizedDescription)
        }
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoCompatibilityPlaybackPipelineError.hevcProxyExportFailed("Proxy file was not created.")
        }

        return outputURL
    }

    private static func exportSessionChoice(
        asset: AVAsset,
        presetCandidates: [String]
    ) -> (session: AVAssetExportSession, fileType: AVFileType, fileExtension: String)? {
        let preferredFileTypes: [(AVFileType, String)] = [
            (.mp4, "mp4"),
            (.mov, "mov")
        ]

        for preset in presetCandidates {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            for (fileType, fileExtension) in preferredFileTypes where session.supportedFileTypes.contains(fileType) {
                return (session, fileType, fileExtension)
            }
        }
        return nil
    }

    private static func previewAsset(for url: URL) -> AVURLAsset {
        AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
    }

    private static func compatibilityWaveformCacheKey(for url: URL) -> String {
        "compatibility-proxy:\(url.lastPathComponent)"
    }

    private static func sanitizedStem(_ sourceName: String) -> String {
        let baseName = URL(fileURLWithPath: sourceName)
            .deletingPathExtension()
            .lastPathComponent
        let trimmed = baseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = trimmed.isEmpty ? "video" : trimmed
        let invalidCharacterSet = CharacterSet(charactersIn: "/:\\")
        return fallback
            .components(separatedBy: invalidCharacterSet)
            .joined(separator: "-")
    }
}
