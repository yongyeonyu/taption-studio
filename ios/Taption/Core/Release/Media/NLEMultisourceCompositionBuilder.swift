import AVFoundation
import Foundation

nonisolated enum NLEMultisourceCompositionBuilder {
    static func mappedTimelineRange(
        sourceRange: CMTimeRange,
        insertedSourceRange: CMTimeRange,
        timelineRange: CMTimeRange
    ) -> CMTimeRange? {
        let overlap = CMTimeRangeGetIntersection(
            sourceRange,
            otherRange: insertedSourceRange
        )
        guard sourceRange.duration > .zero,
              timelineRange.duration > .zero,
              overlap.isValid,
              overlap.duration > .zero else {
            return nil
        }

        let sourceDuration = FrameTimeQuantizer.seconds(from: sourceRange.duration)
        guard sourceDuration.isFinite, sourceDuration > 0 else {
            return nil
        }

        let leadingRatio = FrameTimeQuantizer.seconds(
            from: CMTimeSubtract(overlap.start, sourceRange.start)
        ) / sourceDuration
        let durationRatio = FrameTimeQuantizer.seconds(from: overlap.duration) / sourceDuration
        let mappedStart = CMTimeAdd(
            timelineRange.start,
            CMTimeMultiplyByFloat64(timelineRange.duration, multiplier: leadingRatio)
        )
        let mappedDuration = CMTimeMultiplyByFloat64(
            timelineRange.duration,
            multiplier: durationRatio
        )
        return CMTimeRange(start: mappedStart, duration: mappedDuration)
    }

    struct AudioRun: Equatable, Sendable {
        let firstClipID: String
        let lastClipID: String
        let clipCount: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let sourceFPS: Double
    }

    struct AudioTimelineMapping: Sendable {
        let sourceRange: CMTimeRange
        let timelineRange: CMTimeRange
        let normalizesClockSkew: Bool
    }

    /// Adjacent cuts from one source are still separate document clips, but
    /// they do not need to become separate AVComposition video segments when
    /// neither side changes source time or playback rate. Keeping the player
    /// track continuous avoids forcing the decoder through an artificial
    /// segment boundary while scrubbing near an ordinary cut.
    struct VideoRun: Equatable, Sendable {
        let firstClipID: String
        let lastClipID: String
        let clipIDs: [String]
        let clipCount: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let sourceFPS: Double
    }

    static func audioTimelineMapping(
        requestedSourceRange: CMTimeRange,
        sourceMediaDuration: CMTime,
        audioTrackRange: CMTimeRange,
        timelineRange: CMTimeRange
    ) -> AudioTimelineMapping? {
        guard requestedSourceRange.duration > .zero,
              sourceMediaDuration > .zero,
              audioTrackRange.duration > .zero,
              timelineRange.duration > .zero,
              let clampedSourceRange = clampedTimeRange(
                requestedSourceRange,
                to: audioTrackRange
              ) else {
            return nil
        }

        let mediaDurationSeconds = FrameTimeQuantizer.seconds(from: sourceMediaDuration)
        let audioDurationSeconds = FrameTimeQuantizer.seconds(from: audioTrackRange.duration)
        guard mediaDurationSeconds.isFinite,
              mediaDurationSeconds > 0,
              audioDurationSeconds.isFinite,
              audioDurationSeconds > 0 else {
            return nil
        }

        let absoluteSkew = abs(mediaDurationSeconds - audioDurationSeconds)
        let relativeSkew = absoluteSkew / mediaDurationSeconds
        let maximumAbsoluteClockSkew = max(
            0.05,
            min(2.5, mediaDurationSeconds * 0.002)
        )
        let normalizesClockSkew =
            relativeSkew <= 0.002
            && absoluteSkew <= maximumAbsoluteClockSkew

        if normalizesClockSkew {
            let requestedStartFraction = max(
                0,
                min(
                    1,
                    FrameTimeQuantizer.seconds(from: requestedSourceRange.start)
                        / mediaDurationSeconds
                )
            )
            let requestedEndFraction = max(
                requestedStartFraction,
                min(
                    1,
                    FrameTimeQuantizer.seconds(from: requestedSourceRange.end)
                        / mediaDurationSeconds
                )
            )
            let mappedAudioStart = CMTimeAdd(
                audioTrackRange.start,
                CMTimeMultiplyByFloat64(
                    audioTrackRange.duration,
                    multiplier: requestedStartFraction
                )
            )
            let mappedAudioEnd = CMTimeAdd(
                audioTrackRange.start,
                CMTimeMultiplyByFloat64(
                    audioTrackRange.duration,
                    multiplier: requestedEndFraction
                )
            )
            return AudioTimelineMapping(
                sourceRange: CMTimeRange(start: mappedAudioStart, end: mappedAudioEnd),
                timelineRange: timelineRange,
                normalizesClockSkew: true
            )
        }

        guard let mappedTimelineRange = mappedTimelineRange(
            sourceRange: requestedSourceRange,
            insertedSourceRange: clampedSourceRange,
            timelineRange: timelineRange
        ) else {
            return nil
        }
        return AudioTimelineMapping(
            sourceRange: clampedSourceRange,
            timelineRange: mappedTimelineRange,
            normalizesClockSkew: false
        )
    }

    static func audioRuns(
        for clips: [AISSProjectMappedClip]
    ) -> [AudioRun] {
        let orderedClips = clips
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
        var runs: [AudioRun] = []
        var previousClip: AISSProjectMappedClip?

        for clip in orderedClips {
            if let previousClip,
               canCoalesceAudio(previousClip, clip),
               let previousRun = runs.last {
                runs[runs.count - 1] = AudioRun(
                    firstClipID: previousRun.firstClipID,
                    lastClipID: clip.id,
                    clipCount: previousRun.clipCount + 1,
                    timelineStartFrame: previousRun.timelineStartFrame,
                    timelineEndFrame: clip.timelineEndFrame,
                    sourceStartFrame: previousRun.sourceStartFrame,
                    sourceEndFrame: clip.sourceEndFrame,
                    sourceMediaFrameCount: previousRun.sourceMediaFrameCount,
                    sourceFPS: previousRun.sourceFPS
                )
            } else {
                runs.append(
                    AudioRun(
                        firstClipID: clip.id,
                        lastClipID: clip.id,
                        clipCount: 1,
                        timelineStartFrame: clip.timelineStartFrame,
                        timelineEndFrame: clip.timelineEndFrame,
                        sourceStartFrame: clip.sourceStartFrame,
                        sourceEndFrame: clip.sourceEndFrame,
                        sourceMediaFrameCount: clip.sourceMediaFrameCount,
                        sourceFPS: FrameClockSync.normalizeFPS(clip.fps)
                    )
                )
            }
            previousClip = clip
        }
        return runs
    }

    static func videoRuns(
        for clips: [AISSProjectMappedClip]
    ) -> [VideoRun] {
        let orderedClips = clips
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
        var runs: [VideoRun] = []
        var previousClip: AISSProjectMappedClip?

        for clip in orderedClips {
            if let previousClip,
               canCoalesceMedia(previousClip, clip),
               hasMatchingPlaybackRate(previousClip, clip),
               let previousRun = runs.last {
                runs[runs.count - 1] = VideoRun(
                    firstClipID: previousRun.firstClipID,
                    lastClipID: clip.id,
                    clipIDs: previousRun.clipIDs + [clip.id],
                    clipCount: previousRun.clipCount + 1,
                    timelineStartFrame: previousRun.timelineStartFrame,
                    timelineEndFrame: clip.timelineEndFrame,
                    sourceStartFrame: previousRun.sourceStartFrame,
                    sourceEndFrame: clip.sourceEndFrame,
                    sourceMediaFrameCount: previousRun.sourceMediaFrameCount,
                    sourceFPS: previousRun.sourceFPS
                )
            } else {
                runs.append(
                    VideoRun(
                        firstClipID: clip.id,
                        lastClipID: clip.id,
                        clipIDs: [clip.id],
                        clipCount: 1,
                        timelineStartFrame: clip.timelineStartFrame,
                        timelineEndFrame: clip.timelineEndFrame,
                        sourceStartFrame: clip.sourceStartFrame,
                        sourceEndFrame: clip.sourceEndFrame,
                        sourceMediaFrameCount: clip.sourceMediaFrameCount,
                        sourceFPS: FrameClockSync.normalizeFPS(clip.fps)
                    )
                )
            }
            previousClip = clip
        }
        return runs
    }

    private static func canCoalesceAudio(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        canCoalesceMedia(lhs, rhs)
    }

    private static func canCoalesceMedia(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        guard lhs.timelineTrackID == rhs.timelineTrackID,
              lhs.timelineTrackType == rhs.timelineTrackType,
              lhs.timelineTrackOrder == rhs.timelineTrackOrder,
              lhs.timelineEndFrame == rhs.timelineStartFrame,
              lhs.sourceEndFrame == rhs.sourceStartFrame,
              abs(
                FrameClockSync.normalizeFPS(lhs.fps)
                    - FrameClockSync.normalizeFPS(rhs.fps)
              ) < 0.000_001 else {
            return false
        }

        if let lhsURL = lhs.sourceURL, let rhsURL = rhs.sourceURL {
            return lhsURL.standardizedFileURL == rhsURL.standardizedFileURL
        }
        return !lhs.sourceInstanceID.isEmpty
            && lhs.sourceInstanceID == rhs.sourceInstanceID
    }

    private static func hasMatchingPlaybackRate(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        let lhsTimelineFrameCount = lhs.timelineEndFrame - lhs.timelineStartFrame
        let rhsTimelineFrameCount = rhs.timelineEndFrame - rhs.timelineStartFrame
        guard lhs.sourceFrameCount > 0,
              rhs.sourceFrameCount > 0,
              lhsTimelineFrameCount > 0,
              rhsTimelineFrameCount > 0 else {
            return false
        }
        return Int64(lhs.sourceFrameCount) * Int64(rhsTimelineFrameCount)
            == Int64(rhs.sourceFrameCount) * Int64(lhsTimelineFrameCount)
    }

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
        let audioRunByFirstClipID = Dictionary(
            uniqueKeysWithValues: audioRuns(for: videoClips).map { ($0.firstClipID, $0) }
        )
        let resolvedVideoRuns = videoRuns(for: videoClips)
        let videoRunByFirstClipID = Dictionary(
            uniqueKeysWithValues: resolvedVideoRuns.map { ($0.firstClipID, $0) }
        )
        let videoRunContinuationClipIDs = Set(
            resolvedVideoRuns.flatMap { $0.clipIDs.dropFirst() }
        )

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
            if videoRunContinuationClipIDs.contains(clip.id) {
                continue
            }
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

            let videoRun = videoRunByFirstClipID[clip.id]
            let sourceRange = videoRun.map(sourceTimeRange(for:)) ?? sourceTimeRange(for: clip)
            guard sourceRange.duration > .zero else {
                throw BuildError.invalidSourceRange(clip.id)
            }
            let timelineStart = FrameClockSync.cmTime(
                for: videoRun?.timelineStartFrame ?? clip.timelineStartFrame,
                fps: timelineFPS
            )
            let timelineEnd = FrameClockSync.cmTime(
                for: videoRun?.timelineEndFrame ?? clip.timelineEndFrame,
                fps: timelineFPS
            )
            let timelineRange = CMTimeRange(start: timelineStart, end: timelineEnd)
            guard let videoTimelineRange = mappedTimelineRange(
                sourceRange: sourceRange,
                insertedSourceRange: sourceRange,
                timelineRange: timelineRange
            ) else {
                throw BuildError.invalidSourceRange(clip.id)
            }

            insertGapIfNeeded(on: compositionVideoTrack, until: videoTimelineRange.start)
            try compositionVideoTrack.insertTimeRange(
                sourceRange,
                of: sourceVideoTrack,
                at: videoTimelineRange.start
            )
            compositionVideoTrack.scaleTimeRange(
                CMTimeRange(start: videoTimelineRange.start, duration: sourceRange.duration),
                toDuration: videoTimelineRange.duration
            )
            if !transformInitializedTrackKeys.contains(trackKey) {
                compositionVideoTrack.preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
                transformInitializedTrackKeys.insert(trackKey)
            }

            if let audioRun = audioRunByFirstClipID[clip.id],
               let sourceAudioTrack = try await asset.loadTracks(withMediaType: .audio).first {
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
                let requestedAudioSourceRange = CMTimeRange(
                    start: FrameClockSync.cmTime(
                        for: audioRun.sourceStartFrame,
                        fps: audioRun.sourceFPS
                    ),
                    end: FrameClockSync.cmTime(
                        for: audioRun.sourceEndFrame,
                        fps: audioRun.sourceFPS
                    )
                )
                let requestedAudioTimelineRange = CMTimeRange(
                    start: FrameClockSync.cmTime(
                        for: audioRun.timelineStartFrame,
                        fps: timelineFPS
                    ),
                    end: FrameClockSync.cmTime(
                        for: audioRun.timelineEndFrame,
                        fps: timelineFPS
                    )
                )
                if let sourceAudioTrackRange = try? await sourceAudioTrack.load(.timeRange),
                   let audioMapping = audioTimelineMapping(
                    requestedSourceRange: requestedAudioSourceRange,
                    sourceMediaDuration: FrameClockSync.cmTime(
                        for: audioRun.sourceMediaFrameCount,
                        fps: audioRun.sourceFPS
                    ),
                    audioTrackRange: sourceAudioTrackRange,
                    timelineRange: requestedAudioTimelineRange
                   ) {
                    insertGapIfNeeded(
                        on: targetAudioTrack,
                        until: audioMapping.timelineRange.start
                    )
                    do {
                        try targetAudioTrack.insertTimeRange(
                            audioMapping.sourceRange,
                            of: sourceAudioTrack,
                            at: audioMapping.timelineRange.start
                        )
                        targetAudioTrack.scaleTimeRange(
                            CMTimeRange(
                                start: audioMapping.timelineRange.start,
                                duration: audioMapping.sourceRange.duration
                            ),
                            toDuration: audioMapping.timelineRange.duration
                        )
                    } catch {
                        // Preserve the existing best-effort audio policy.
                    }
                }
                insertGapIfNeeded(
                    on: targetAudioTrack,
                    until: requestedAudioTimelineRange.end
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

    private static func sourceTimeRange(for run: VideoRun) -> CMTimeRange {
        let sourceStart = FrameClockSync.cmTime(
            for: run.sourceStartFrame,
            fps: run.sourceFPS
        )
        let sourceDuration = FrameClockSync.cmTime(
            for: max(0, run.sourceEndFrame - run.sourceStartFrame),
            fps: run.sourceFPS
        )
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
