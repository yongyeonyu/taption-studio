import AVFoundation
import Foundation

// AV1 playback must stay on the original asset; export policy handles HEVC output separately.
enum VideoPlaybackWaveformSource {
    case url(URL)
    case asset(AVAsset, sourceID: String, cacheKey: String?)
}

struct ResolvedVideoPlaybackAsset {
    let playbackAsset: AVAsset
    let metadataAsset: AVAsset
    let playbackSource: String
    let runtimeOverrides: ContentViewModel.LoadedMediaRuntimeOverrides?
    let waveformSource: VideoPlaybackWaveformSource
}
