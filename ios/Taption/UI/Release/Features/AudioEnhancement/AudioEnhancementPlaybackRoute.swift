import AVFoundation
import Foundation

/// Builds the first real playback route for a validated enhancement asset.
/// The original video remains the composition's video track; only its audio
/// track is replaced by the lossless derivative. The route refuses timing
/// mismatches instead of trimming, padding or shifting either track.
nonisolated enum AudioEnhancementPlaybackComposition {
    static func make(
        originalAsset: AVAsset,
        enhancedAudioURL: URL
    ) -> AVAsset? {
        let enhancedAudioAsset = AVURLAsset(
            url: enhancedAudioURL,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        guard let videoTrack = originalAsset.tracks(withMediaType: .video).first,
              let originalAudioTrack = originalAsset.tracks(withMediaType: .audio).first,
              let enhancedAudioTrack = enhancedAudioAsset.tracks(withMediaType: .audio).first
        else {
            return nil
        }

        let videoRange = videoTrack.timeRange
        let originalAudioRange = originalAudioTrack.timeRange
        let enhancedAudioRange = enhancedAudioTrack.timeRange
        guard CMTimeCompare(videoRange.start, .zero) == 0,
              CMTimeCompare(originalAudioRange.start, .zero) == 0,
              CMTimeCompare(enhancedAudioRange.start, .zero) == 0,
              CMTimeCompare(
                  originalAudioRange.duration,
                  enhancedAudioRange.duration
              ) == 0,
              videoRange.duration.isNumeric,
              originalAudioRange.duration.isNumeric,
              videoRange.duration > .zero,
              originalAudioRange.duration > .zero else {
            return nil
        }

        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ),
        let compositionAudioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            return nil
        }

        do {
            try compositionVideoTrack.insertTimeRange(
                videoRange,
                of: videoTrack,
                at: .zero
            )
            try compositionAudioTrack.insertTimeRange(
                enhancedAudioRange,
                of: enhancedAudioTrack,
                at: .zero
            )
        } catch {
            return nil
        }
        compositionVideoTrack.preferredTransform = videoTrack.preferredTransform
        return composition
    }
}

@MainActor
extension ContentViewModel {
    /// Reopens an already-published project derivative for direct single-file
    /// playback. Proxy and NLE composition routes remain on their existing
    /// media owners until they can carry the same source identity contract.
    func resolveAudioEnhancementPlaybackAsset(
        originalURL: URL,
        originalAsset: AVAsset,
        directPlaybackAsset: AVAsset,
        compositionBuilder: @escaping (AVAsset, URL) -> AVAsset? =
            AudioEnhancementPlaybackComposition.make
    ) -> (asset: AVAsset, resolution: ActiveAudioSourceResolver.Resolution) {
        guard let projectURL = loadedAISSProjectURL,
              originalURL.isFileURL else {
            return (directPlaybackAsset, .original)
        }

        let resolver = ActiveAudioSourceResolver(projectURL: projectURL)
        let persistedMetadata: AudioEnhancementDerivativeMetadata? = {
            guard case .restored(let restored) = AudioEnhancementAssetStore.restoreMatchingSource(
                projectURL: projectURL,
                sourceMediaURL: originalURL
            ) else {
                return nil
            }
            return restored.manifest.derivativeMetadata
        }()
        let persistedEngine = persistedMetadata.map {
            AudioEnhancementRequestedEngineID(runtimeID: $0.engineID)
        } ?? .webRTCAudioProcessing
        let resolved = resolver.consumeResolvedURL(originalURL: originalURL) {
            enhancedURL -> (asset: AVAsset?, derivativeID: String) in
            guard enhancedURL.standardizedFileURL != originalURL.standardizedFileURL else {
                return (nil, "")
            }
            return (
                compositionBuilder(originalAsset, enhancedURL),
                enhancedURL.lastPathComponent
            )
        }

        switch resolved.resolution {
        case .original:
            audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
                engine: .webRTCAudioProcessing,
                selection: .original,
                derivativeID: nil
            )
            return (directPlaybackAsset, .original)
        case .enhanced:
            guard let enhanced = resolved.result,
                  let enhancedAsset = enhanced.asset else {
                audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
                logAudioEnhancementPlaybackRoute(
                    resolution: .unavailable(reason: "composition_unavailable"),
                    originalURL: originalURL
                )
                return (
                    directPlaybackAsset,
                    .unavailable(reason: "composition_unavailable")
                )
            }
            audioEnhancementSessionOwner.featureCoordinator.restorePersistedSelection(
                engine: persistedEngine,
                selection: .enhanced,
                derivativeID: enhanced.derivativeID,
                metadata: persistedMetadata
            )
            logAudioEnhancementPlaybackRoute(
                resolution: .enhanced,
                originalURL: originalURL
            )
            return (enhancedAsset, .enhanced)
        case .unavailable(let reason):
            audioEnhancementSessionOwner.featureCoordinator.clearPlaybackSelection()
            logAudioEnhancementPlaybackRoute(
                resolution: .unavailable(reason: reason),
                originalURL: originalURL
            )
            return (directPlaybackAsset, .unavailable(reason: reason))
        }
    }

    private func logAudioEnhancementPlaybackRoute(
        resolution: ActiveAudioSourceResolver.Resolution,
        originalURL: URL
    ) {
        let fields: [String: AutomationLogValue] = [
            "source": .string(AutomationLogger.pathTail(originalURL)),
            "resolution": .string(Self.audioEnhancementResolutionLabel(resolution)),
            "status": .string(
                resolution == .enhanced ? "enhanced" : "original"
            )
        ]
        logAutomation("audio_enhancement_playback_route", fields: fields)
    }

    private nonisolated static func audioEnhancementResolutionLabel(
        _ resolution: ActiveAudioSourceResolver.Resolution
    ) -> String {
        switch resolution {
        case .original:
            return "original"
        case .enhanced:
            return "enhanced"
        case .unavailable(let reason):
            return "unavailable:\(reason)"
        }
    }
}
