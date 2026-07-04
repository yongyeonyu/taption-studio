import AVFoundation
import Foundation

nonisolated enum NLEMultisourceCompositionBuilder {
    enum BuildError: Error, Equatable, Sendable {
        case noBuildableClips
        case missingVideoTrack(String)
        case invalidSourceRange(String)
        case missingCompositionVideoTrack
    }

    private struct TimelineTrackKey: Hashable {
        let id: String
        let type: String
        let order: Int

        init(_ clip: AISSProjectMappedClip) {
            id = clip.timelineTrackID
            type = clip.timelineTrackType
            order = clip.timelineTrackOrder
        }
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
        var compositionVideoTracks: [TimelineTrackKey: AVMutableCompositionTrack] = [:]
        var compositionAudioTracks: [TimelineTrackKey: AVMutableCompositionTrack] = [:]
        var transformInitializedTrackKeys = Set<TimelineTrackKey>()

        for clip in videoClips {
            let trackKey = TimelineTrackKey(clip)
            let compositionVideoTrack = try compositionTrack(
                for: trackKey,
                mediaType: .video,
                in: composition,
                tracks: &compositionVideoTracks
            )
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
            if !transformInitializedTrackKeys.contains(trackKey) {
                compositionVideoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
                transformInitializedTrackKeys.insert(trackKey)
            }

            let sourceAudioTracks = try await asset.loadTracks(withMediaType: .audio)
            if let sourceAudioTrack = sourceAudioTracks.first {
                let targetAudioTrack: AVMutableCompositionTrack
                if let existing = compositionAudioTracks[trackKey] {
                    targetAudioTrack = existing
                } else if let created = composition.addMutableTrack(
                    withMediaType: .audio,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                ) {
                    compositionAudioTracks[trackKey] = created
                    targetAudioTrack = created
                } else {
                    continue
                }
                if let sourceAudioTrackRange = try? await sourceAudioTrack.load(.timeRange),
                   let audioSourceRange = clampedTimeRange(sourceRange, to: sourceAudioTrackRange) {
                    let audioTimelineStart = timelineStart + (audioSourceRange.start - sourceRange.start)
                    insertGapIfNeeded(on: targetAudioTrack, until: audioTimelineStart)
                    try? targetAudioTrack.insertTimeRange(audioSourceRange, of: sourceAudioTrack, at: audioTimelineStart)
                }
                insertGapIfNeeded(
                    on: targetAudioTrack,
                    until: FrameClockSync.cmTime(for: clip.timelineEndFrame, fps: timelineFPS)
                )
            }
        }

        return composition
    }

    private static func compositionTrack(
        for key: TimelineTrackKey,
        mediaType: AVMediaType,
        in composition: AVMutableComposition,
        tracks: inout [TimelineTrackKey: AVMutableCompositionTrack]
    ) throws -> AVMutableCompositionTrack {
        if let existing = tracks[key] {
            return existing
        }
        guard let created = composition.addMutableTrack(
            withMediaType: mediaType,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw BuildError.missingCompositionVideoTrack
        }
        tracks[key] = created
        return created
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

    private static func clampedTimeRange(
        _ range: CMTimeRange,
        to bounds: CMTimeRange
    ) -> CMTimeRange? {
        let start = maxTime(range.start, bounds.start)
        let end = minTime(range.end, bounds.end)
        guard end > start else { return nil }
        return CMTimeRange(start: start, end: end)
    }

    private static func maxTime(_ lhs: CMTime, _ rhs: CMTime) -> CMTime {
        lhs >= rhs ? lhs : rhs
    }

    private static func minTime(_ lhs: CMTime, _ rhs: CMTime) -> CMTime {
        lhs <= rhs ? lhs : rhs
    }
}
