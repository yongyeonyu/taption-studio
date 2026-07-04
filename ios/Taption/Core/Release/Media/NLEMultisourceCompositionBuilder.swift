import AVFoundation
import Foundation

nonisolated enum NLEMultisourceCompositionBuilder {
    enum BuildError: Error, Equatable, Sendable {
        case noBuildableClips
        case missingVideoTrack(String)
        case invalidSourceRange(String)
        case missingCompositionVideoTrack
    }

    nonisolated static func build(
        clips: [AISSProjectMappedClip],
        assetForClip: (AISSProjectMappedClip) async throws -> AVAsset,
        timelineFPS: Double
    ) async throws -> AVMutableComposition {
        let timelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
                    if lhs.timelineStartFrame == rhs.timelineStartFrame {
                        return lhs.order < rhs.order
                    }
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.timelineTrackOrder < rhs.timelineTrackOrder
            }
        guard !videoClips.isEmpty else {
            throw BuildError.noBuildableClips
        }

        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw BuildError.missingCompositionVideoTrack
        }
        var didSetPreferredTransform = false

        var compositionAudioTrack: AVMutableCompositionTrack?
        for clip in videoClips {
            let asset = try await assetForClip(clip)
            let sourceVideoTracks = try await asset.loadTracks(withMediaType: .video)
            guard let sourceVideoTrack = sourceVideoTracks.first else {
                throw BuildError.missingVideoTrack(clip.id)
            }

            let sourceRange = sourceTimeRange(for: clip)
            guard sourceRange.duration > .zero else {
                throw BuildError.invalidSourceRange(clip.id)
            }
            let timelineStart = FrameClockSync.cmTime(for: clip.timelineStartFrame, fps: timelineFPS)

            insertGapIfNeeded(on: compositionVideoTrack, until: timelineStart)
            try compositionVideoTrack.insertTimeRange(sourceRange, of: sourceVideoTrack, at: timelineStart)
            if !didSetPreferredTransform {
                compositionVideoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
                didSetPreferredTransform = true
            }

            let sourceAudioTracks = try await asset.loadTracks(withMediaType: .audio)
            if let sourceAudioTrack = sourceAudioTracks.first {
                let targetAudioTrack: AVMutableCompositionTrack
                if let existing = compositionAudioTrack {
                    targetAudioTrack = existing
                } else if let created = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                ) {
                    compositionAudioTrack = created
                    targetAudioTrack = created
                } else {
                    continue
                }
                insertGapIfNeeded(on: targetAudioTrack, until: timelineStart)
                try? targetAudioTrack.insertTimeRange(sourceRange, of: sourceAudioTrack, at: timelineStart)
            }
        }

        return composition
    }

    private static func sourceTimeRange(for clip: AISSProjectMappedClip) -> CMTimeRange {
        let sourceFPS = FrameClockSync.normalizeFPS(clip.fps)
        let sourceStart = FrameClockSync.cmTime(for: clip.sourceStartFrame, fps: sourceFPS)
        let sourceDuration = FrameClockSync.cmTime(for: max(0, clip.sourceFrameCount), fps: sourceFPS)
        return CMTimeRange(start: sourceStart, duration: sourceDuration)
    }

    private static func insertGapIfNeeded(
        on track: AVMutableCompositionTrack,
        until start: CMTime
    ) {
        let currentEnd = track.timeRange.end
        guard start > currentEnd else { return }
        track.insertEmptyTimeRange(CMTimeRange(start: currentEnd, end: start))
    }
}
