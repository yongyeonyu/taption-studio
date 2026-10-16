import AVFoundation
import Foundation
import TaptionCoreEngine

nonisolated struct NLEMultisourceCompositionBuildProduct: @unchecked Sendable {
    let composition: AVMutableComposition
    let videoComposition: AVMutableVideoComposition?
    let audioMix: AVMutableAudioMix?
    let acceptedTransitions: [NLEClipTransition]
}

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
        case duplicateClipID(String)
        case staleRenderPlan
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

extension NLEMultisourceCompositionBuilder {
    /// Frame-sampled envelope selected by the shared effect catalog.
    /// AVFoundation ramps are continuous, while the editor contract is
    /// discrete: sample 0 is exactly 100/0 and sample N-1 is exactly 0/100.
    nonisolated static func transitionVideoWeights(
        kind: NLEClipTransition.Kind,
        frameOffset: Int,
        durationFrames: Int
    ) -> (left: Float, right: Float) {
        let frame = NLETransitionEffectDispatch.framePlan(
            effect: NLETransitionEffectDispatch.renderingDefinition(for: kind),
            audioMode: .none,
            frameOffset: frameOffset,
            durationFrames: durationFrames
        )
        return (
            Float(frame.leftVideoOpacity),
            Float(frame.rightVideoOpacity)
        )
    }

    nonisolated static func equalPowerVolumes(
        at fraction: Double
    ) -> (left: Float, right: Float) {
        // Keep this legacy helper available to focused builder tests while
        // routing the actual envelope calculation through the package-owned
        // frame dispatcher. Production ramps use the exact overlap frame
        // domain below; this dense domain only adapts the normalized helper.
        let clamped = min(1, max(0, fraction.isFinite ? fraction : 0))
        let durationFrames = 1_000_001
        let frameOffset = Int((clamped * Double(durationFrames - 1)).rounded())
        let frame = NLETransitionEffectDispatch.framePlan(
            effect: .dissolve,
            audioMode: .equalPower,
            frameOffset: frameOffset,
            durationFrames: durationFrames
        )
        return (
            Float(frame.leftAudioGain),
            Float(frame.rightAudioGain)
        )
    }

    /// A hard-cut transition keeps its semantic edit point but ramps across a
    /// four-millisecond window so unrelated non-zero samples cannot create an
    /// impulse click at the splice.
    nonisolated static func hardCutAudioDeClickRange(
        overlapStartFrame: Int,
        overlapEndFrame: Int,
        editPointFrame: Int,
        timelineFPS: Double
    ) -> CMTimeRange? {
        guard overlapEndFrame > overlapStartFrame else { return nil }
        let overlapStart = FrameClockSync.cmTime(
            for: overlapStartFrame,
            fps: timelineFPS
        )
        let overlapEnd = FrameClockSync.cmTime(
            for: overlapEndFrame,
            fps: timelineFPS
        )
        let editPoint = FrameClockSync.cmTime(
            for: editPointFrame,
            fps: timelineFPS
        )
        let halfWindow = CMTime(value: 96, timescale: 48_000)
        let requestedStart = CMTimeSubtract(editPoint, halfWindow)
        let requestedEnd = CMTimeAdd(editPoint, halfWindow)
        let start = requestedStart < overlapStart ? overlapStart : requestedStart
        let end = requestedEnd > overlapEnd ? overlapEnd : requestedEnd
        guard end > start else { return nil }
        return CMTimeRange(start: start, end: end)
    }

    /// Transition-aware A/B build. The existing `build` API remains the exact
    /// hard-cut compatibility path used by older callers and package contracts.
    nonisolated static func buildProduct(
        clips: [AISSProjectMappedClip],
        fillerClips: [TaptionTimelineFillerClip] = [],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        assetForClip: (AISSProjectMappedClip) async throws -> AVAsset,
        timelineFPS: Double,
        minimumTimelineFrames: Int = 0,
        renderPlan suppliedRenderPlan: NLEMultisourceTransitionRenderPlan? = nil,
        isSuperseded: () -> Bool = { Task.isCancelled }
    ) async throws -> NLEMultisourceCompositionBuildProduct {
        let fillerState = TaptionTimelineFillerState(clips: fillerClips)
        let canonicalFillerTotalFrames = fillerState.totalFrames
        let effectiveMinimumTimelineFrames = max(
            minimumTimelineFrames,
            canonicalFillerTotalFrames
        )
        let hardCutTotalFrames = clips
            .filter { $0.kind == .video }
            .map(\.timelineEndFrame)
            .max() ?? 0
        if transitions.isEmpty,
           fillerClips.isEmpty,
           effectiveMinimumTimelineFrames <= hardCutTotalFrames {
            let composition = try await build(
                clips: clips,
                assetForClip: assetForClip,
                timelineFPS: timelineFPS,
                isSuperseded: isSuperseded
            )
            return NLEMultisourceCompositionBuildProduct(
                composition: composition,
                videoComposition: nil,
                audioMix: nil,
                acceptedTransitions: []
            )
        }

        let renderPlan: NLEMultisourceTransitionRenderPlan
        if let suppliedRenderPlan {
            guard suppliedRenderPlan.matchesInputs(
                clips: clips,
                timelineFillerState: fillerState,
                transitions: transitions,
                transitionDetails: transitionDetails,
                timelineFPS: timelineFPS,
                minimumTimelineFrames: effectiveMinimumTimelineFrames
            ) else {
                throw BuildError.staleRenderPlan
            }
            renderPlan = suppliedRenderPlan
        } else {
            renderPlan = NLEMultisourceTransitionRenderPlanner.makePlan(
                clips: clips,
                timelineFillerState: fillerState,
                transitions: transitions,
                transitionDetails: transitionDetails,
                timelineFPS: timelineFPS,
                minimumTimelineFrames: effectiveMinimumTimelineFrames
            )
        }
        let fps = renderPlan.timelineFPS
        let ordered = renderPlan.orderedClips
        guard !ordered.isEmpty else { throw BuildError.noBuildableClips }
        if let duplicateID = Dictionary(grouping: ordered, by: \.id)
            .first(where: { $0.value.count > 1 })?.key {
            throw BuildError.duplicateClipID(duplicateID)
        }
        let projection = renderPlan.projection
        if projection.acceptedTransitions.isEmpty,
           fillerClips.isEmpty,
           effectiveMinimumTimelineFrames <= projection.totalFrames {
            let composition = try await build(
                clips: clips,
                assetForClip: assetForClip,
                timelineFPS: fps,
                isSuperseded: isSuperseded
            )
            return NLEMultisourceCompositionBuildProduct(
                composition: composition,
                videoComposition: nil,
                audioMix: nil,
                acceptedTransitions: []
            )
        }
        if isSuperseded() { throw BuildError.superseded }

        let composition = AVMutableComposition()
        guard let videoA = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ), let videoB = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw BuildError.missingCompositionVideoTrack
        }
        let videoTracks = [videoA, videoB]
        var audioTracks: [AVMutableCompositionTrack?] = [nil, nil]
        var blackFrameSeed: (asset: AVAsset, track: AVAssetTrack, range: CMTimeRange)?
        let projectedByID = Dictionary(
            uniqueKeysWithValues: projection.clips.map { ($0.clip.id, $0) }
        )
        let plannedPlacementByID = renderPlan.placementByClipID
        var placed: [String: NLETransitionPlacedClip] = [:]
        let fillerCanvasSize = fillerState.clips.first.map {
            CGSize(width: $0.canvasWidth, height: $0.canvasHeight)
        }
        var renderSize = fillerCanvasSize ?? .zero
        var colorProperties: NLETransitionColorProperties?
        var colorPropertiesByClipID: [String: NLETransitionColorProperties] = [:]

        for clip in ordered {
            if isSuperseded() { throw BuildError.superseded }
            guard let projected = projectedByID[clip.id],
                  let plannedPlacement = plannedPlacementByID[clip.id] else {
                continue
            }
            let lane = plannedPlacement.lane
            let asset = try await assetForClip(clip)
            guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first else {
                throw BuildError.missingVideoTrack(clip.id)
            }
            if let candidate = await NLETransitionColorProperties.load(
                from: sourceVideoTrack
            ) {
                colorPropertiesByClipID[clip.id] = candidate
                if colorProperties == nil
                    || candidate.isHDR && colorProperties?.isHDR == false {
                    colorProperties = candidate
                }
            }
            let sourceRange = sourceTimeRange(for: clip)
            guard sourceRange.duration > .zero else {
                throw BuildError.invalidSourceRange(clip.id)
            }
            if blackFrameSeed == nil {
                let oneSourceFrame = FrameClockSync.cmTime(
                    for: 1,
                    fps: FrameClockSync.normalizeFPS(clip.fps)
                )
                blackFrameSeed = (
                    asset,
                    sourceVideoTrack,
                    CMTimeRange(
                        start: sourceRange.start,
                        duration: CMTimeMinimum(oneSourceFrame, sourceRange.duration)
                    )
                )
            }
            let timelineRange = CMTimeRange(
                start: FrameClockSync.cmTime(for: projected.timelineStartFrame, fps: fps),
                end: FrameClockSync.cmTime(for: projected.timelineEndFrame, fps: fps)
            )
            guard let mappedRange = mappedTimelineRange(
                sourceRange: sourceRange,
                insertedSourceRange: sourceRange,
                timelineRange: timelineRange
            ) else {
                throw BuildError.invalidSourceRange(clip.id)
            }
            try videoTracks[lane].insertTimeRange(
                sourceRange,
                of: sourceVideoTrack,
                at: mappedRange.start
            )
            videoTracks[lane].scaleTimeRange(
                CMTimeRange(start: mappedRange.start, duration: sourceRange.duration),
                toDuration: mappedRange.duration
            )

            let transform = try await sourceVideoTrack.load(.preferredTransform)
            let naturalSize = try await sourceVideoTrack.load(.naturalSize)
            let transformedBounds = CGRect(origin: .zero, size: naturalSize)
                .applying(transform)
                .standardized
            if fillerCanvasSize == nil {
                renderSize.width = max(renderSize.width, transformedBounds.width)
                renderSize.height = max(renderSize.height, transformedBounds.height)
            }

            var hasAudio = false
            if let sourceAudioTrack = try await asset.loadTracks(withMediaType: .audio).first {
                if audioTracks[lane] == nil {
                    audioTracks[lane] = composition.addMutableTrack(
                        withMediaType: .audio,
                        preferredTrackID: kCMPersistentTrackID_Invalid
                    )
                }
                if let targetAudioTrack = audioTracks[lane],
                   let sourceAudioTrackRange = try? await sourceAudioTrack.load(.timeRange),
                   let mapping = audioTimelineMapping(
                    requestedSourceRange: sourceRange,
                    sourceMediaDuration: FrameClockSync.cmTime(
                        for: clip.sourceMediaFrameCount,
                        fps: FrameClockSync.normalizeFPS(clip.fps)
                    ),
                    audioTrackRange: sourceAudioTrackRange,
                    timelineRange: timelineRange
                   ) {
                    do {
                        try targetAudioTrack.insertTimeRange(
                            mapping.sourceRange,
                            of: sourceAudioTrack,
                            at: mapping.timelineRange.start
                        )
                        targetAudioTrack.scaleTimeRange(
                            CMTimeRange(
                                start: mapping.timelineRange.start,
                                duration: mapping.sourceRange.duration
                            ),
                            toDuration: mapping.timelineRange.duration
                        )
                        hasAudio = true
                    } catch {
                        hasAudio = false
                    }
                }
            }
            placed[clip.id] = NLETransitionPlacedClip(
                clip: clip,
                projectedStartFrame: projected.timelineStartFrame,
                projectedEndFrame: projected.timelineEndFrame,
                lane: lane,
                transform: transform,
                hasAudio: hasAudio
            )
        }

        let outputTotalFrames = renderPlan.outputTotalFrames
        var blackClockFrameRanges: [Range<Int>] = []
        if let firstFrame = projection.clips.map(\.timelineStartFrame).min(),
           firstFrame > 0 {
            blackClockFrameRanges.append(0..<firstFrame)
        }
        if outputTotalFrames > projection.totalFrames {
            blackClockFrameRanges.append(projection.totalFrames..<outputTotalFrames)
        }
        if !blackClockFrameRanges.isEmpty {
            guard let blackFrameSeed,
                  let blackClockTrack = composition.addMutableTrack(
                    withMediaType: .video,
                    preferredTrackID: kCMPersistentTrackID_Invalid
                  ) else {
                throw BuildError.missingCompositionVideoTrack
            }
            for frames in blackClockFrameRanges {
                let range = frameRange(frames, fps: fps)
                try blackClockTrack.insertTimeRange(
                    blackFrameSeed.range,
                    of: blackFrameSeed.track,
                    at: range.start
                )
                blackClockTrack.scaleTimeRange(
                    CMTimeRange(
                        start: range.start,
                        duration: blackFrameSeed.range.duration
                    ),
                    toDuration: range.duration
                )
            }
        }
        let videoComposition = NLETransitionAVFoundationMaterializer.videoComposition(
            composition: composition,
            videoTracks: videoTracks,
            placed: placed,
            projection: projection,
            effectByPair: renderPlan.effectByPair,
            outputTotalFrames: outputTotalFrames,
            timelineFPS: fps,
            renderSize: renderSize,
            colorProperties: colorProperties,
            colorPropertiesByClipID: colorPropertiesByClipID
        )
        let audioMix = NLETransitionAVFoundationMaterializer.audioMix(
            audioTracks: audioTracks,
            placed: placed,
            overlaps: projection.overlaps,
            effectByPair: renderPlan.effectByPair,
            timelineFPS: fps
        )
        return NLEMultisourceCompositionBuildProduct(
            composition: composition,
            videoComposition: videoComposition,
            audioMix: audioMix,
            acceptedTransitions: projection.acceptedTransitions
        )
    }
}

private struct NLETransitionPlacedClip {
    let clip: AISSProjectMappedClip
    let projectedStartFrame: Int
    let projectedEndFrame: Int
    let lane: Int
    let transform: CGAffineTransform
    let hasAudio: Bool
}

private struct NLETransitionColorProperties {
    let primaries: String
    let yCbCrMatrix: String
    let transferFunction: String
    let isHDR: Bool

    var renderColorSpace: CGColorSpace? {
        if transferFunction == (kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String) {
            return CGColorSpace(name: CGColorSpace.itur_2100_HLG)
        }
        if transferFunction == (kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ as String) {
            return CGColorSpace(name: CGColorSpace.itur_2100_PQ)
        }
        if primaries == (kCMFormatDescriptionColorPrimaries_P3_D65 as String) {
            return CGColorSpace(name: CGColorSpace.displayP3)
        }
        if primaries == (kCMFormatDescriptionColorPrimaries_ITU_R_2020 as String) {
            return CGColorSpace(name: CGColorSpace.itur_2020)
        }
        if primaries == (kCMFormatDescriptionColorPrimaries_ITU_R_709_2 as String) {
            return CGColorSpace(name: CGColorSpace.itur_709)
        }
        return nil
    }

    static func load(from track: AVAssetTrack) async -> Self? {
        guard let description = try? await track.load(.formatDescriptions).first,
              let extensions = CMFormatDescriptionGetExtensions(description)
                as NSDictionary?,
              let primaries = extensions[
                  kCMFormatDescriptionExtension_ColorPrimaries
              ] as? String,
              let yCbCrMatrix = extensions[
                  kCMFormatDescriptionExtension_YCbCrMatrix
              ] as? String,
              let transferFunction = extensions[
                  kCMFormatDescriptionExtension_TransferFunction
              ] as? String else {
            return nil
        }
        let normalizedTransfer = transferFunction.lowercased()
        return Self(
            primaries: primaries,
            yCbCrMatrix: yCbCrMatrix,
            transferFunction: transferFunction,
            isHDR: normalizedTransfer.contains("2100")
                || normalizedTransfer.contains("2084")
                || normalizedTransfer.contains("hlg")
                || normalizedTransfer.contains("pq")
        )
    }

    func apply(to composition: AVMutableVideoComposition) {
        composition.colorPrimaries = primaries
        composition.colorYCbCrMatrix = yCbCrMatrix
        composition.colorTransferFunction = transferFunction
    }
}

private nonisolated enum NLETransitionAVFoundationMaterializer {
    nonisolated static func videoComposition(
        composition: AVMutableComposition,
        videoTracks: [AVMutableCompositionTrack],
        placed: [String: NLETransitionPlacedClip],
        projection: NLEClipTransitionProjection,
        effectByPair: [NLEClipTransitionPair: NLEMultisourceTransitionRenderPlan.EffectPlan],
        outputTotalFrames: Int,
        timelineFPS: Double,
        renderSize: CGSize,
        colorProperties: NLETransitionColorProperties?,
        colorPropertiesByClipID: [String: NLETransitionColorProperties]
    ) -> AVMutableVideoComposition {
        if !projection.overlaps.isEmpty {
            return customVideoComposition(
                videoTracks: videoTracks,
                placed: placed,
                projection: projection,
                effectByPair: effectByPair,
                outputTotalFrames: outputTotalFrames,
                timelineFPS: timelineFPS,
                renderSize: renderSize,
                colorProperties: colorProperties,
                colorPropertiesByClipID: colorPropertiesByClipID
            )
        }
        let result = AVMutableVideoComposition()
        result.frameDuration = FrameClockSync.cmTime(for: 1, fps: timelineFPS)
        result.renderSize = CGSize(
            width: max(2, renderSize.width.rounded()),
            height: max(2, renderSize.height.rounded())
        )
        colorProperties?.apply(to: result)
        let overlapByPair = Dictionary(
            uniqueKeysWithValues: projection.overlaps.map { ($0.transition.pair, $0) }
        )
        var instructions: [AVVideoCompositionInstructionProtocol] = []

        if let firstFrame = projection.clips.map(\.timelineStartFrame).min(),
           firstFrame > 0 {
            let blackHead = AVMutableVideoCompositionInstruction()
            blackHead.timeRange = frameRange(0..<firstFrame, fps: timelineFPS)
            blackHead.backgroundColor = CGColor(gray: 0, alpha: 1)
            blackHead.layerInstructions = []
            instructions.append(blackHead)
        }

        for projected in projection.clips {
            guard let current = placed[projected.clip.id] else { continue }
            let incoming = projection.acceptedTransitions.first {
                $0.rightClipID == projected.clip.id
            }.flatMap { overlapByPair[$0.pair] }
            let outgoing = projection.acceptedTransitions.first {
                $0.leftClipID == projected.clip.id
            }.flatMap { overlapByPair[$0.pair] }
            let soloStart = incoming?.timelineEndFrame ?? current.projectedStartFrame
            let soloEnd = outgoing?.timelineStartFrame ?? current.projectedEndFrame
            if soloEnd > soloStart {
                let instruction = AVMutableVideoCompositionInstruction()
                instruction.timeRange = frameRange(soloStart..<soloEnd, fps: timelineFPS)
                let layer = AVMutableVideoCompositionLayerInstruction(
                    assetTrack: videoTracks[current.lane]
                )
                layer.setTransform(current.transform, at: instruction.timeRange.start)
                layer.setOpacity(1, at: instruction.timeRange.start)
                instruction.layerInstructions = [layer]
                instructions.append(instruction)
            }
        }

        for overlap in projection.overlaps {
            guard let left = placed[overlap.transition.leftClipID],
                  let right = placed[overlap.transition.rightClipID] else { continue }
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = frameRange(
                overlap.timelineStartFrame..<overlap.timelineEndFrame,
                fps: timelineFPS
            )
            let leftLayer = AVMutableVideoCompositionLayerInstruction(
                assetTrack: videoTracks[left.lane]
            )
            leftLayer.setTransform(left.transform, at: instruction.timeRange.start)
            let rightLayer = AVMutableVideoCompositionLayerInstruction(
                assetTrack: videoTracks[right.lane]
            )
            rightLayer.setTransform(right.transform, at: instruction.timeRange.start)
            let duration = max(1, overlap.durationFrames)
            if duration == 1 {
                let midpoint = transitionVideoWeights(
                    kind: overlap.transition.kind,
                    frameOffset: 0,
                    durationFrames: duration
                )
                leftLayer.setOpacity(midpoint.left, at: instruction.timeRange.start)
                rightLayer.setOpacity(midpoint.right, at: instruction.timeRange.start)
            } else {
                let first = transitionVideoWeights(
                    kind: overlap.transition.kind,
                    frameOffset: 0,
                    durationFrames: duration
                )
                let last = transitionVideoWeights(
                    kind: overlap.transition.kind,
                    frameOffset: duration - 1,
                    durationFrames: duration
                )
                let sampledRange = frameRange(
                    overlap.timelineStartFrame..<(overlap.timelineEndFrame - 1),
                    fps: timelineFPS
                )
                leftLayer.setOpacityRamp(
                    fromStartOpacity: first.left,
                    toEndOpacity: last.left,
                    timeRange: sampledRange
                )
                rightLayer.setOpacityRamp(
                    fromStartOpacity: first.right,
                    toEndOpacity: last.right,
                    timeRange: sampledRange
                )
                let lastFrameTime = sampledRange.end
                leftLayer.setOpacity(last.left, at: lastFrameTime)
                rightLayer.setOpacity(last.right, at: lastFrameTime)
            }
            instruction.layerInstructions = [rightLayer, leftLayer]
            instructions.append(instruction)
        }
        if outputTotalFrames > projection.totalFrames {
            let blackTail = AVMutableVideoCompositionInstruction()
            blackTail.timeRange = frameRange(
                projection.totalFrames..<outputTotalFrames,
                fps: timelineFPS
            )
            blackTail.backgroundColor = CGColor(gray: 0, alpha: 1)
            blackTail.layerInstructions = []
            instructions.append(blackTail)
        }
        result.instructions = instructions.sorted { $0.timeRange.start < $1.timeRange.start }
        return result
    }

    private nonisolated static func customVideoComposition(
        videoTracks: [AVMutableCompositionTrack],
        placed: [String: NLETransitionPlacedClip],
        projection: NLEClipTransitionProjection,
        effectByPair: [NLEClipTransitionPair: NLEMultisourceTransitionRenderPlan.EffectPlan],
        outputTotalFrames: Int,
        timelineFPS: Double,
        renderSize: CGSize,
        colorProperties: NLETransitionColorProperties?,
        colorPropertiesByClipID: [String: NLETransitionColorProperties]
    ) -> AVMutableVideoComposition {
        let result = AVMutableVideoComposition()
        result.frameDuration = FrameClockSync.cmTime(for: 1, fps: timelineFPS)
        result.renderSize = CGSize(
            width: max(2, renderSize.width.rounded()),
            height: max(2, renderSize.height.rounded())
        )
        colorProperties?.apply(to: result)
        result.customVideoCompositorClass = NLETransitionVideoCompositor.self
        let renderColorSpace = colorProperties?.renderColorSpace
        let overlapByPair = Dictionary(
            uniqueKeysWithValues: projection.overlaps.map {
                ($0.transition.pair, $0)
            }
        )
        var instructions: [AVVideoCompositionInstructionProtocol] = []
        if let firstFrame = projection.clips.map(\.timelineStartFrame).min(),
           firstFrame > 0 {
            instructions.append(
                NLETransitionVideoCompositionInstruction(
                    timeRange: frameRange(0..<firstFrame, fps: timelineFPS),
                    operation: .black,
                    renderColorSpace: renderColorSpace
                )
            )
        }
        for projected in projection.clips {
            guard let current = placed[projected.clip.id] else { continue }
            let incoming = projection.acceptedTransitions.first {
                $0.rightClipID == projected.clip.id
            }.flatMap { overlapByPair[$0.pair] }
            let outgoing = projection.acceptedTransitions.first {
                $0.leftClipID == projected.clip.id
            }.flatMap { overlapByPair[$0.pair] }
            let soloStart = incoming?.timelineEndFrame
                ?? current.projectedStartFrame
            let soloEnd = outgoing?.timelineStartFrame
                ?? current.projectedEndFrame
            guard soloEnd > soloStart else { continue }
            instructions.append(
                NLETransitionVideoCompositionInstruction(
                    timeRange: frameRange(
                        soloStart..<soloEnd,
                        fps: timelineFPS
                    ),
                    operation: .source(
                        trackID: videoTracks[current.lane].trackID,
                        transform: current.transform
                    ),
                    renderColorSpace: renderColorSpace,
                    inputColorSpaceByTrackID: colorPropertiesByClipID[
                        projected.clip.id
                    ]?.renderColorSpace.map {
                        [videoTracks[current.lane].trackID: $0]
                    } ?? [:]
                )
            )
        }
        for overlap in projection.overlaps {
            guard let left = placed[overlap.transition.leftClipID],
                  let right = placed[overlap.transition.rightClipID] else {
                continue
            }
            instructions.append(
                NLETransitionVideoCompositionInstruction(
                    timeRange: frameRange(
                        overlap.timelineStartFrame..<overlap.timelineEndFrame,
                        fps: timelineFPS
                    ),
                    operation: .transition(
                        leftTrackID: videoTracks[left.lane].trackID,
                        leftTransform: left.transform,
                        rightTrackID: videoTracks[right.lane].trackID,
                        rightTransform: right.transform,
                        effect: effectByPair[overlap.transition.pair],
                        framesBeforeEditPoint: overlap.editPointFrame
                            - overlap.timelineStartFrame,
                        durationFrames: overlap.durationFrames,
                        timelineFPS: timelineFPS
                    ),
                    renderColorSpace: renderColorSpace,
                    inputColorSpaceByTrackID: Dictionary(
                        uniqueKeysWithValues: [
                            (videoTracks[left.lane].trackID,
                             colorPropertiesByClipID[left.clip.id]?.renderColorSpace),
                            (videoTracks[right.lane].trackID,
                             colorPropertiesByClipID[right.clip.id]?.renderColorSpace)
                        ].compactMap { entry in
                            let (trackID, colorSpace) = entry
                            return colorSpace.map { (trackID, $0) }
                        }
                    )
                )
            )
        }
        if outputTotalFrames > projection.totalFrames {
            instructions.append(
                NLETransitionVideoCompositionInstruction(
                    timeRange: frameRange(
                        projection.totalFrames..<outputTotalFrames,
                        fps: timelineFPS
                    ),
                    operation: .black,
                    renderColorSpace: renderColorSpace
                )
            )
        }
        result.instructions = instructions.sorted {
            $0.timeRange.start < $1.timeRange.start
        }
        return result
    }

    nonisolated static func audioMix(
        audioTracks: [AVMutableCompositionTrack?],
        placed: [String: NLETransitionPlacedClip],
        overlaps: [NLEClipTransitionOverlap],
        effectByPair: [NLEClipTransitionPair: NLEMultisourceTransitionRenderPlan.EffectPlan],
        timelineFPS: Double
    ) -> AVMutableAudioMix? {
        // A single composition track with no A/B overlap needs no gain
        // automation. Returning nil lets the export renderer retain its
        // compressed packets. Multiple populated lanes still require a mix so
        // alternating clips cannot silently lose the non-primary lane.
        let populatedAudioTrackCount = audioTracks.compactMap { $0 }.count
        if overlaps.isEmpty, populatedAudioTrackCount <= 1 {
            return nil
        }
        var parametersByLane: [Int: AVMutableAudioMixInputParameters] = [:]
        for lane in audioTracks.indices {
            guard let track = audioTracks[lane] else { continue }
            parametersByLane[lane] = AVMutableAudioMixInputParameters(track: track)
        }
        guard !parametersByLane.isEmpty else { return nil }

        // Reused A/B tracks must return to unity at each newly inserted clip.
        for item in placed.values where item.hasAudio {
            parametersByLane[item.lane]?.setVolume(
                1,
                at: FrameClockSync.cmTime(for: item.projectedStartFrame, fps: timelineFPS)
            )
        }
        for overlap in overlaps {
            guard let left = placed[overlap.transition.leftClipID],
                  let right = placed[overlap.transition.rightClipID] else { continue }
            let leftParameters = left.hasAudio ? parametersByLane[left.lane] : nil
            let rightParameters = right.hasAudio ? parametersByLane[right.lane] : nil
            guard leftParameters != nil || rightParameters != nil else { continue }
            if effectByPair[overlap.transition.pair]?.descriptor
                .supportsEqualPowerAudio == true,
               overlap.transition.audioMode == .equalPower {
                let duration = max(1, overlap.durationFrames)
                let effect = NLETransitionEffectDispatch.renderingDefinition(
                    for: .dissolve
                )
                if duration == 1 {
                    let midpoint = NLETransitionEffectDispatch.framePlan(
                        effect: effect,
                        audioMode: .equalPower,
                        frameOffset: 0,
                        durationFrames: duration
                    )
                    let start = FrameClockSync.cmTime(
                        for: overlap.timelineStartFrame,
                        fps: timelineFPS
                    )
                    leftParameters?.setVolume(Float(midpoint.leftAudioGain), at: start)
                    rightParameters?.setVolume(Float(midpoint.rightAudioGain), at: start)
                    continue
                }
                for offset in 0..<(duration - 1) {
                    let nextOffset = offset + 1
                    let range = frameRange(
                        (overlap.timelineStartFrame + offset)..<(overlap.timelineStartFrame + nextOffset),
                        fps: timelineFPS
                    )
                    let startVolumes = NLETransitionEffectDispatch.framePlan(
                        effect: effect,
                        audioMode: .equalPower,
                        frameOffset: offset,
                        durationFrames: duration
                    )
                    let endVolumes = NLETransitionEffectDispatch.framePlan(
                        effect: effect,
                        audioMode: .equalPower,
                        frameOffset: nextOffset,
                        durationFrames: duration
                    )
                    leftParameters?.setVolumeRamp(
                        fromStartVolume: Float(startVolumes.leftAudioGain),
                        toEndVolume: Float(endVolumes.leftAudioGain),
                        timeRange: range
                    )
                    rightParameters?.setVolumeRamp(
                        fromStartVolume: Float(startVolumes.rightAudioGain),
                        toEndVolume: Float(endVolumes.rightAudioGain),
                        timeRange: range
                    )
                }
                let lastFrameTime = FrameClockSync.cmTime(
                    for: overlap.timelineEndFrame - 1,
                    fps: timelineFPS
                )
                let last = NLETransitionEffectDispatch.framePlan(
                    effect: effect,
                    audioMode: .equalPower,
                    frameOffset: duration - 1,
                    durationFrames: duration
                )
                leftParameters?.setVolume(Float(last.leftAudioGain), at: lastFrameTime)
                rightParameters?.setVolume(Float(last.rightAudioGain), at: lastFrameTime)
            } else {
                let start = FrameClockSync.cmTime(
                    for: overlap.timelineStartFrame,
                    fps: timelineFPS
                )
                let editPoint = FrameClockSync.cmTime(
                    for: overlap.editPointFrame,
                    fps: timelineFPS
                )
                leftParameters?.setVolume(1, at: start)
                rightParameters?.setVolume(0, at: start)
                if let deClickRange = NLEMultisourceCompositionBuilder
                    .hardCutAudioDeClickRange(
                        overlapStartFrame: overlap.timelineStartFrame,
                        overlapEndFrame: overlap.timelineEndFrame,
                        editPointFrame: overlap.editPointFrame,
                        timelineFPS: timelineFPS
                    ) {
                    leftParameters?.setVolumeRamp(
                        fromStartVolume: 1,
                        toEndVolume: 0,
                        timeRange: deClickRange
                    )
                    rightParameters?.setVolumeRamp(
                        fromStartVolume: 0,
                        toEndVolume: 1,
                        timeRange: deClickRange
                    )
                    leftParameters?.setVolume(0, at: deClickRange.end)
                    rightParameters?.setVolume(1, at: deClickRange.end)
                } else {
                    leftParameters?.setVolume(0, at: editPoint)
                    rightParameters?.setVolume(1, at: editPoint)
                }
            }
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = parametersByLane.keys.sorted().compactMap { parametersByLane[$0] }
        return mix
    }

    private nonisolated static func transitionVideoWeights(
        kind: NLEClipTransition.Kind,
        frameOffset: Int,
        durationFrames: Int
    ) -> (left: Float, right: Float) {
        NLEMultisourceCompositionBuilder.transitionVideoWeights(
            kind: kind,
            frameOffset: frameOffset,
            durationFrames: durationFrames
        )
    }

    private nonisolated static func equalPowerVolumes(
        at fraction: Double
    ) -> (left: Float, right: Float) {
        NLEMultisourceCompositionBuilder.equalPowerVolumes(at: fraction)
    }

    nonisolated static func frameRange(
        _ frames: Range<Int>,
        fps: Double
    ) -> CMTimeRange {
        CMTimeRange(
            start: FrameClockSync.cmTime(for: frames.lowerBound, fps: fps),
            end: FrameClockSync.cmTime(for: frames.upperBound, fps: fps)
        )
    }

}

extension NLEMultisourceCompositionBuilder {
    nonisolated static func frameRange(
        _ frames: Range<Int>,
        fps: Double
    ) -> CMTimeRange {
        NLETransitionAVFoundationMaterializer.frameRange(frames, fps: fps)
    }
}
