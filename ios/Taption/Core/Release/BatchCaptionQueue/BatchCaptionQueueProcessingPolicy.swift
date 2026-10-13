import Foundation
import AVFoundation

/// Queue admission and checkpoint reuse only; the recognition engine keeps
/// its existing model, VAD thresholds and canonical subtitle publication.
nonisolated enum BatchCaptionQueueProcessingPolicy {
    enum NoSpeechReason: String, Codable, Sendable {
        case noAudioTrack = "no_audio_track"
        case emptyVAD = "vad_no_speech"
    }

    static func hasNoAudioTrack(in asset: AVAsset) async throws -> Bool {
        try Task.checkCancellation()
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        try Task.checkCancellation()
        return tracks.isEmpty
    }

    static func noSpeechReason(
        hasNoAudioTrack: Bool,
        completedStages: Set<AutoCaptionMenuRunStage>,
        vadState: WaveformSpeechRegionLoadState,
        hasVerifiedEmptyVADCheckpoint: Bool = false
    ) -> NoSpeechReason? {
        if hasNoAudioTrack { return .noAudioTrack }
        guard completedStages.contains(.vad) else { return nil }
        if hasVerifiedEmptyVADCheckpoint { return .emptyVAD }
        guard case .empty = vadState else { return nil }
        return .emptyVAD
    }

    static func canReuseUnchangedNoSpeechCheckpoint(
        item: BatchCaptionQueueItem, stage: AutoCaptionMenuRunStage
    ) -> Bool {
        item.hasProjectSnapshot && item.projectProofs != nil && item.noSpeechReason != nil && stage != .vad
    }
}
