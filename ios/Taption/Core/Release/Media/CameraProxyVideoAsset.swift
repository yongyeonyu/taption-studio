import AVFoundation
import Foundation

nonisolated enum CameraProxyVideoAsset {
    static func make(url: URL, options: [String: Any]? = nil) -> AVURLAsset {
        AVURLAsset(url: url, options: resolvedOptions(url: url, options: options))
    }

    static func resolvedOptions(url: URL, options: [String: Any]? = nil) -> [String: Any]? {
        guard url.isFileURL,
              ["lrf", "lrv"].contains(url.pathExtension.lowercased()),
              MediaContainerSniffer.container(at: url) == "mp4" else {
            return options
        }

        var resolved = options ?? [:]
        resolved[AVURLAssetOverrideMIMETypeKey] = "video/mp4"
        return resolved
    }
}
