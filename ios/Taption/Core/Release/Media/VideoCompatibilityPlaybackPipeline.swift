import AVFoundation
import Foundation

// Current AV1 editor compatibility uses a generated HEVC asset; direct original-AV1 playback is a separate future gate.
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
