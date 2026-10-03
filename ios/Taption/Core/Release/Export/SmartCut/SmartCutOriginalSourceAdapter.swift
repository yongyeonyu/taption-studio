import AVFoundation
import Foundation

/// Converts a collection's proxy frame ranges to its verified original asset.
/// Unpaired ordinary projects keep their existing export semantics.
nonisolated enum SmartCutOriginalSourceAdapter {
    static func replacingProxyAssets(clips: [AISSProjectMappedClip], assets: [AVAsset?],
                                      binding: BatchCaptionCollectionStore.OriginalBinding) async throws -> [AVAsset?] {
        guard clips.count == assets.count else { throw SmartCutVideoExportError.missingVideoTrack }
        for clip in clips {
            if let url = clip.sourceURL, ["lrf", "lrv"].contains(url.pathExtension.lowercased()),
               url.resolvingSymlinksInPath().standardizedFileURL
                != binding.proxyURL.resolvingSymlinksInPath().standardizedFileURL {
                throw SmartCutVideoExportError.incompatibleSources("collection_proxy_original_not_linked")
            }
        }
        let originalURL = try binding.original.resolve()
        let proxyURL = binding.proxyURL
        let original = CameraProxyVideoAsset.make(url: originalURL)
        let proxy = CameraProxyVideoAsset.make(url: proxyURL)
        let originalInfo = await VideoFileMetadata.loadCore(from: original).metadata
        let proxyInfo = await VideoFileMetadata.loadCore(from: proxy).metadata
        do {
        _ = try BatchCaptionQueueOriginalMediaResolver.resolve(
            proxy: .init(url: proxyURL, duration: proxyInfo.duration, fps: proxyInfo.fps,
                width: Int(proxyInfo.resolution.width), height: Int(proxyInfo.resolution.height)),
            candidates: [.init(url: originalURL, duration: originalInfo.duration, fps: originalInfo.fps,
                width: Int(originalInfo.resolution.width), height: Int(originalInfo.resolution.height))])
        var result = assets
        for (index, clip) in clips.enumerated() {
            guard clip.sourceURL?.resolvingSymlinksInPath().standardizedFileURL
                == proxyURL.resolvingSymlinksInPath().standardizedFileURL else { continue }
            _ = try BatchCaptionQueueOriginalMediaResolver.mapSourceFrames(start: clip.sourceStartFrame,
                end: clip.sourceEndFrame, proxyFPS: clip.fps, originalFPS: originalInfo.fps)
            guard FrameClockSync.time(for: clip.sourceEndFrame, fps: clip.fps)
                    <= originalInfo.duration + 1 / originalInfo.fps else {
                throw SmartCutVideoExportError.incompatibleSources("original_cut_out_of_bounds")
            }
            result[index] = original
        }
        return result
        } catch let error as BatchCaptionQueueOriginalMediaResolver.Rejection {
            throw SmartCutVideoExportError.incompatibleSources("proxy_original:" + String(describing: error))
        }
    }
}
