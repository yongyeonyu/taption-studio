import AVFoundation
import Foundation

extension ContentViewModel {
    func registerNLERuntimeMedia(
        asset: AVAsset?,
        sourceURL: URL?,
        for clipID: String
    ) {
        if let asset {
            nleRuntimeAssetByClipID[clipID] = asset
        }
        registerNLERuntimeSourceLease(sourceURL: sourceURL, for: clipID)
    }

    func reconcileNLERuntimeAssets(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) {
        var nextAssets: [String: AVAsset] = [:]
        nextAssets.reserveCapacity(updatedClips.count)
        var nextSourceKeys: [String: String] = [:]
        nextSourceKeys.reserveCapacity(updatedClips.count)
        // Clips cut from one file resolve to the same asset, as the
        // previous-clip reuse below already shares; open each file once.
        var fileBackedAssetBySourceURL: [URL: AVAsset?] = [:]
        for clip in updatedClips {
            if let asset = nleRuntimeAssetByClipID[clip.id] {
                nextAssets[clip.id] = asset
            }
            if let sourceKey = nleClipSourceKeyByID[clip.id] {
                nextSourceKeys[clip.id] = sourceKey
            }
            if nextAssets[clip.id] == nil || nextSourceKeys[clip.id] == nil {
                if let sourceClip = previousClips.first(where: { isSameRuntimeMedia($0, clip) }) {
                    if nextAssets[clip.id] == nil,
                       let sourceAsset = nleRuntimeAssetByClipID[sourceClip.id] {
                        nextAssets[clip.id] = sourceAsset
                    }
                    if nextSourceKeys[clip.id] == nil,
                       let sourceKey = nleClipSourceKeyByID[sourceClip.id] {
                        nextSourceKeys[clip.id] = sourceKey
                    }
                }
            }
            if nextSourceKeys[clip.id] == nil {
                registerNLERuntimeSourceLease(sourceURL: clip.sourceURL, for: clip.id)
                if let sourceKey = nleClipSourceKeyByID[clip.id] {
                    nextSourceKeys[clip.id] = sourceKey
                }
            }
            if nextAssets[clip.id] == nil,
               let fileBackedAsset = fileBackedRuntimeAsset(
                   for: clip,
                   memo: &fileBackedAssetBySourceURL
               ) {
                nextAssets[clip.id] = fileBackedAsset
            }
        }
        nleRuntimeAssetByClipID = nextAssets
        nleClipSourceKeyByID = nextSourceKeys
        pruneUnusedNLERuntimeSourceLeases()
    }

    func fileBackedRuntimeAsset(for clip: AISSProjectMappedClip) -> AVAsset? {
        guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else {
            return nil
        }
        return CameraProxyVideoAsset.make(url: sourceURL)
    }

    private func fileBackedRuntimeAsset(
        for clip: AISSProjectMappedClip,
        memo: inout [URL: AVAsset?]
    ) -> AVAsset? {
        guard let sourceURL = clip.sourceURL else { return nil }
        if let cached = memo[sourceURL] { return cached }
        let asset = fileBackedRuntimeAsset(for: clip)
        memo[sourceURL] = asset
        return asset
    }

    func resolvedFileBackedRuntimeURL(for clip: AISSProjectMappedClip) -> URL? {
        guard let sourceURL = clip.sourceURL,
              sourceURL.isFileURL else {
            return nil
        }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        if let resolvedURL = nleResolvedSourceURLByKey[sourceKey],
           FileManager.default.fileExists(atPath: resolvedURL.path) {
            return resolvedURL
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            if FileManager.default.fileExists(atPath: resolvedAccess.url.path) {
                return resolvedAccess.url
            }
        }
        let fallbackURL = sourceURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: fallbackURL.path) else {
            return nil
        }
        nleResolvedSourceURLByKey[sourceKey] = fallbackURL
        return fallbackURL
    }

    func isSameRuntimeMedia(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if let lhsURL = lhs.sourceURL, let rhsURL = rhs.sourceURL {
            return Self.nleRuntimeSourceKey(for: lhsURL) == Self.nleRuntimeSourceKey(for: rhsURL)
        }
        return lhs.sourceURL == nil &&
            rhs.sourceURL == nil &&
            !lhs.sourceInstanceID.isEmpty &&
            lhs.sourceInstanceID == rhs.sourceInstanceID &&
            lhs.kind == rhs.kind &&
            lhs.displayName == rhs.displayName
    }

    nonisolated static func nleRuntimeSourceKey(for url: URL) -> String {
        if url.isFileURL {
            return NLESourceAccessStore.sourceKey(for: url)
        }
        return url.absoluteString
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    func registerNLERuntimeSourceLease(sourceURL: URL?, for clipID: String) {
        guard let sourceURL else { return }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        nleClipSourceKeyByID[clipID] = sourceKey
        guard sourceURL.isFileURL else { return }
        if FileManager.default.fileExists(atPath: sourceURL.path) {
            _ = nleSourceAccessStore.recordSource(url: sourceURL, sourceKey: sourceKey)
        }
        if let activeURL = nleSecurityScopedSourceURLByKey[sourceKey] {
            nleResolvedSourceURLByKey[sourceKey] = activeURL
            return
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            return
        }
        nleResolvedSourceURLByKey[sourceKey] = sourceURL.standardizedFileURL
        guard nleSecurityScopedSourceURLByKey[sourceKey] == nil else { return }
        if sourceURL.startAccessingSecurityScopedResource() {
            nleSecurityScopedSourceURLByKey[sourceKey] = sourceURL
        }
    }

    func pruneUnusedNLERuntimeSourceLeases() {
        let activeSourceKeys = Set(nleClipSourceKeyByID.values)
        let staleSourceKeys = nleSecurityScopedSourceURLByKey.keys.filter { !activeSourceKeys.contains($0) }
        for sourceKey in staleSourceKeys {
            guard let sourceURL = nleSecurityScopedSourceURLByKey[sourceKey] else { continue }
            sourceURL.stopAccessingSecurityScopedResource()
            nleSecurityScopedSourceURLByKey[sourceKey] = nil
        }
        nleResolvedSourceURLByKey = nleResolvedSourceURLByKey.filter { activeSourceKeys.contains($0.key) }
    }

    func clearNLERuntimeMediaRegistry() {
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = nil
        nleSeekOptimizedPreviewGenerationTask?.cancel()
        nleSeekOptimizedPreviewGenerationTask = nil
        nleSeekOptimizedPreviewRuntimeState = .empty
        nleSeekOptimizedPreviewAssetByClipID = [:]
        cancelNLEClipTrimLivePreview(reason: "runtime_registry_cleared")
        nleRuntimeAssetByClipID = [:]
        nleClipSourceKeyByID = [:]
        nleSecurityScopedSourceURLByKey.values.forEach { $0.stopAccessingSecurityScopedResource() }
        nleSecurityScopedSourceURLByKey = [:]
        nleResolvedSourceURLByKey = [:]
    }
}
