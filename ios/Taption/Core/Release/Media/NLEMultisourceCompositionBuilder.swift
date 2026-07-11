import AVFoundation
import Foundation

nonisolated enum NLEMultisourceCompositionBuilder {
    enum BuildError: Error, Equatable, Sendable {
        case noBuildableClips
        case missingVideoTrack(String)
        case invalidSourceRange(String)
        case missingCompositionVideoTrack
        /// A newer rebuild generation superseded this one (or the timeline was
        /// cleared) before the expensive composition work finished, so its
        /// result would be discarded. The build bails out early with this error
        /// instead of completing throwaway work. Only ever thrown for a rebuild
        /// the caller has already cancelled; the surviving generation never
        /// hits it.
        case superseded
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

    /// Pure statement of the coalescing invariant that makes the early
    /// bail-out safe: a rebuild that started for `startedGeneration` only needs
    /// to perform (expensive) composition work when it is still the latest
    /// requested generation. Every superseded generation's composition is
    /// discarded by the caller, so a burst of N rapid rebuild requests (e.g. N
    /// clip splits) can collapse to a single real build — the latest — without
    /// changing the final composition. Exposed for tests; the running build
    /// drives the same decision through `isSuperseded` (Task cancellation).
    static func shouldBuild(startedGeneration: Int, latestRequestedGeneration: Int) -> Bool {
        startedGeneration >= latestRequestedGeneration
    }

    /// Builds the multisource composition.
    ///
    /// - Parameter isSuperseded: Cheap predicate polled before the composition
    ///   is allocated and before each clip's asset load + track insertion. When
    ///   it returns `true` the build throws `BuildError.superseded` instead of
    ///   finishing work whose result will be thrown away. It defaults to
    ///   `Task.isCancelled`, which the composition scheduler already drives by
    ///   cancelling a rebuild's task the moment a newer generation starts, so
    ///   the optimization is active with no change at the call site.
    nonisolated static func build(
        clips: [AISSProjectMappedClip],
        assetForClip: (AISSProjectMappedClip) async throws -> AVAsset,
        timelineFPS: Double,
        isSuperseded: () -> Bool = { Task.isCancelled }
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

        // Output-preserving early bail-out (coalescing by cancellation). If a
        // newer rebuild generation already superseded this one, skip before
        // allocating the composition or touching any asset — the result would
        // be discarded anyway. The surviving (latest) generation is never
        // superseded here, so it proceeds and builds the identical composition.
        if isSuperseded() {
            throw BuildError.superseded
        }

        let composition = AVMutableComposition()
        var compositionVideoTracks: [TimelineTrackKey: AVMutableCompositionTrack] = [:]
        var compositionAudioTracks: [TimelineTrackKey: AVMutableCompositionTrack] = [:]
        var transformInitializedTrackKeys = Set<TimelineTrackKey>()

        for clip in videoClips {
            // Bail before this clip's expensive asset load + track insertion if
            // a newer generation has already superseded us mid-build. On a long
            // timeline this stops the remaining per-clip work immediately.
            if isSuperseded() {
                throw BuildError.superseded
            }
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
