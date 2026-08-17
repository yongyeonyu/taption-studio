import AVFoundation
import Foundation
import TaptionCoreEngine

private struct NLEClipTransitionSubtitleMutationResult {
    let subtitles: [SubtitleSegment]
    let adjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment]
    let operation: String
    let adjustmentFrames: Int
}

private struct NLEClipTransitionSubtitleReprojectionResult {
    let subtitles: [SubtitleSegment]
    let adjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment]
}

extension ContentViewModel {
    func timelineMagneticCutBoundaryCandidates(
        transitions explicitTransitions: [NLEClipTransition]? = nil
    ) -> TimelineCutBoundaryCandidateStore {
        NLEClipTransitionSnapCandidateProjection.store(
            base: timelineCutBoundaryCandidates,
            clips: nleTimelineClips,
            transitions: explicitTransitions
                ?? nleClipTransitionPreviewTransitions
                ?? nleClipTransitions
        )
    }

    func cancelNLEClipTransitionDraftForTopologyMutation() {
        if let presentation = nleClipTransitionEditPresentation {
            logAutomation(
                "nle_clip_transition_edit_cancelled",
                fields: [
                    "left_clip_id": .string(presentation.pair.leftClipID),
                    "right_clip_id": .string(presentation.pair.rightClipID),
                    "topology_revision": .int(nleTimelineClipsRevision),
                    "reason": .string("topology_mutation"),
                    "status": .string("cancelled")
                ]
            )
        }
        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitionResizePreviewTransitions = nil
        nleClipTransitionEditPresentation = nil
        nleClipTransitionEditSession = nil
        nleClipTransitionResizeSession = nil
        nleClipTransitionResizePair = nil
    }

    func beginNLEClipTransitionEdit(pair: NLEClipTransitionPair) {
        guard nleClipTransitionEditPresentation == nil else { return }
        let existing = nleClipTransitions.first { $0.pair == pair }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let defaultFrames = max(1, FrameClockSync.frame(for: 0.5, fps: fps))
        let requested = existing ?? NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            audioMode: .none,
            durationFrames: defaultFrames
        )
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: requested.replacing(durationFrames: Int.max),
            pair: pair,
            transitions: nleClipTransitions,
            clips: nleTimelineClips
        )
        guard mutation.maximumDurationFrames > 0 else { return }
        let durationFrames = min(
            mutation.maximumDurationFrames,
            max(1, existing?.durationFrames ?? defaultFrames)
        )
        nleClipTransitionEditSession = ClipTransitionEditSession(
            beforeTimeline: currentNLETimelineEditSnapshot(),
            beforeSubtitles: subtitles,
            originalPlayheadFrame: videoState.currentFrame
        )
        nleClipTransitionEditPresentation = ClipTransitionEditPresentation(
            pair: pair,
            effect: existing == nil ? .none : .dissolve,
            durationFrames: durationFrames,
            maximumDurationFrames: mutation.maximumDurationFrames,
            timelineFPS: fps,
            audioMode: existing?.audioMode ?? .none,
            leftHasAudio: false,
            rightHasAudio: false,
            audioAvailabilityResolved: false,
            preservesImportedExactDurationUntilEdited: existing != nil,
            isDurationLimitedByMedia:
                (existing?.durationFrames ?? defaultFrames)
                    > mutation.maximumDurationFrames
        )
        logAutomation(
            "nle_clip_transition_edit_started",
            fields: [
                "left_clip_id": .string(pair.leftClipID),
                "right_clip_id": .string(pair.rightClipID),
                "input_source": .string(
                    existing == nil ? "hard_cut_handle" : "special_button"
                ),
                "topology_revision": .int(nleTimelineClipsRevision),
                "transition_count": .int(nleClipTransitions.count),
                "status": .string("presented")
            ]
        )
        publishNLEClipTransitionDraftPreview()
        Task { [weak self] in
            await self?.resolveNLEClipTransitionAudioAvailability(pair: pair)
        }
    }

    func setNLEClipTransitionEffect(_ effect: ClipTransitionEffectSelection) {
        guard var presentation = nleClipTransitionEditPresentation else { return }
        presentation.effect = effect
        if effect == .none {
            presentation.audioMode = .none
        }
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview()
    }

    func setNLEClipTransitionDuration(seconds requestedSeconds: Double) {
        guard var presentation = nleClipTransitionEditPresentation,
              requestedSeconds.isFinite else { return }
        let normalizedSeconds: Double
        if requestedSeconds <= 2 {
            normalizedSeconds = (max(0.1, requestedSeconds) * 10).rounded() / 10
        } else {
            normalizedSeconds = max(3, requestedSeconds.rounded())
        }
        let requestedFrames = max(
            1,
            FrameClockSync.frame(
                for: normalizedSeconds,
                fps: presentation.timelineFPS
            )
        )
        presentation.durationFrames = min(
            presentation.maximumDurationFrames,
            requestedFrames
        )
        presentation.isDurationLimitedByMedia =
            requestedFrames > presentation.maximumDurationFrames
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview()
    }

    func setNLEClipTransitionAudioEnabled(_ enabled: Bool) {
        guard var presentation = nleClipTransitionEditPresentation else { return }
        presentation.audioMode = enabled && presentation.audioControlIsEnabled
            ? .equalPower
            : .none
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview()
    }

    func cancelNLEClipTransitionEdit() {
        guard let session = nleClipTransitionEditSession,
              let presentation = nleClipTransitionEditPresentation else {
            clearNLEClipTransitionEditSession()
            return
        }
        let stopFrame = nleClipTransitionEditPointFrame(
            pair: presentation.pair,
            transitions: session.beforeTimeline.nleClipTransitions
        ) ?? session.originalPlayheadFrame
        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitionEditPresentation = nil
        nleClipTransitionEditSession = nil
        playbackController.pause()
        setPlaybackActive(false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_cancel",
            focusFrame: stopFrame,
            preservesExistingSpeechRanges: true
        )
    }

    func applyNLEClipTransitionEdit() {
        guard let session = nleClipTransitionEditSession,
              let presentation = nleClipTransitionEditPresentation else { return }
        let requested: NLEClipTransition? = presentation.effect == .dissolve
            ? NLEClipTransition(
                leftClipID: presentation.pair.leftClipID,
                rightClipID: presentation.pair.rightClipID,
                audioMode: presentation.audioMode,
                durationFrames: presentation.durationFrames
            )
            : nil
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: requested,
            pair: presentation.pair,
            transitions: session.beforeTimeline.nleClipTransitions,
            clips: nleTimelineClips
        )
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: session.beforeTimeline.nleClipTransitions
        )
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions
        )
        let subtitleMutation = nleClipTransitionSubtitleMutation(
            source: session.beforeSubtitles,
            pair: presentation.pair,
            beforeTimeline: session.beforeTimeline,
            before: beforeProjection,
            after: afterProjection,
            fps: presentation.timelineFPS
        )

        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitions = mutation.transitions
        nleClipTransitionSubtitleAdjustmentByPair =
            subtitleMutation.adjustmentByPair
        if subtitles != subtitleMutation.subtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = subtitleMutation.subtitles
        }
        let stopFrame = nleClipTransitionEditPointFrame(
            pair: presentation.pair,
            transitions: mutation.transitions
        ) ?? session.originalPlayheadFrame
        registerNLETimelineEdit(
            before: session.beforeTimeline,
            beforeSubtitles: session.beforeSubtitles
        )
        logNLEClipTransitionMutation(
            source: "editor_apply",
            operation: subtitleMutation.operation,
            pair: presentation.pair,
            beforeProjection: beforeProjection,
            afterProjection: afterProjection,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            afterTransitions: mutation.transitions,
            beforeSubtitles: session.beforeSubtitles,
            afterSubtitles: subtitleMutation.subtitles,
            adjustmentFrames: subtitleMutation.adjustmentFrames,
            fps: presentation.timelineFPS
        )
        refreshNLETimelineUnsavedChanges()
        nleClipTransitionEditPresentation = nil
        nleClipTransitionEditSession = nil
        playbackController.pause()
        setPlaybackActive(false)
        refreshNLETimelinePresentation(
            focusFrame: stopFrame,
            sourceName: videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_apply",
            focusFrame: stopFrame,
            preservesExistingSpeechRanges: true
        )
        scheduleAutosaveBackupIfNeeded()
    }

    func removeNLEClipTransition(pair: NLEClipTransitionPair) {
        guard nleClipTransitions.contains(where: { $0.pair == pair }) else {
            return
        }
        let beforeTimeline = currentNLETimelineEditSnapshot()
        let beforeSubtitles = subtitles
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: beforeTimeline.nleClipTransitions
        )
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: nil,
            pair: pair,
            transitions: beforeTimeline.nleClipTransitions,
            clips: nleTimelineClips
        )
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions
        )
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let subtitleMutation = nleClipTransitionSubtitleMutation(
            source: beforeSubtitles,
            pair: pair,
            beforeTimeline: beforeTimeline,
            before: beforeProjection,
            after: afterProjection,
            fps: normalizedFPS
        )
        let stopFrame = beforeProjection.overlaps.first(where: {
            $0.transition.pair == pair
        })?.editPointFrame ?? videoState.currentFrame

        nleClipTransitions = mutation.transitions
        nleClipTransitionSubtitleAdjustmentByPair =
            subtitleMutation.adjustmentByPair
        if subtitles != subtitleMutation.subtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = subtitleMutation.subtitles
        }
        registerNLETimelineEdit(
            before: beforeTimeline,
            beforeSubtitles: beforeSubtitles
        )
        logNLEClipTransitionMutation(
            source: "eraser",
            operation: subtitleMutation.operation,
            pair: pair,
            beforeProjection: beforeProjection,
            afterProjection: afterProjection,
            beforeTransitions: beforeTimeline.nleClipTransitions,
            afterTransitions: mutation.transitions,
            beforeSubtitles: beforeSubtitles,
            afterSubtitles: subtitleMutation.subtitles,
            adjustmentFrames: subtitleMutation.adjustmentFrames,
            fps: normalizedFPS
        )
        refreshNLETimelineUnsavedChanges()
        playbackController.pause()
        setPlaybackActive(false)
        refreshNLETimelinePresentation(
            focusFrame: stopFrame,
            sourceName: videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_erase",
            focusFrame: stopFrame,
            preservesExistingSpeechRanges: true
        )
        scheduleAutosaveBackupIfNeeded()
    }

    func resizeNLEClipTransition(
        pair: NLEClipTransitionPair,
        durationFrames: Int,
        finished: Bool
    ) {
        guard durationFrames > 0,
              let original = nleClipTransitions.first(where: { $0.pair == pair })
                ?? nleClipTransitionResizeSession?.beforeTimeline.nleClipTransitions
                    .first(where: { $0.pair == pair }) else {
            return
        }
        let startsResizeSession = nleClipTransitionResizeSession == nil
            || nleClipTransitionResizePair != pair
        if startsResizeSession {
            nleClipTransitionResizeSession = ClipTransitionEditSession(
                beforeTimeline: currentNLETimelineEditSnapshot(),
                beforeSubtitles: subtitles,
                originalPlayheadFrame: videoState.currentFrame
            )
            nleClipTransitionResizePair = pair
        }
        guard let session = nleClipTransitionResizeSession else { return }
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: original.replacing(durationFrames: durationFrames),
            pair: pair,
            transitions: session.beforeTimeline.nleClipTransitions,
            clips: nleTimelineClips
        )
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: session.beforeTimeline.nleClipTransitions
        )
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions
        )
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let subtitleMutation = nleClipTransitionSubtitleMutation(
            source: session.beforeSubtitles,
            pair: pair,
            beforeTimeline: session.beforeTimeline,
            before: beforeProjection,
            after: afterProjection,
            fps: normalizedFPS
        )
        // The transition popup and the `I` command share one frame-native seam
        // mutation. A duration draft therefore publishes the newly projected
        // center immediately, while document/Undo/save remain release-only.
        let previewSubtitles = subtitleMutation.subtitles
        let previewTotalFrames = max(1, afterProjection.totalFrames)
        nleClipTransitionResizePreviewTimelineCache = Self.buildTimelineCache(
            sourceSubtitles: previewSubtitles,
            signature: TimelineCacheSignature(
                sourceFingerprint: Self.timelineSourceFingerprint(
                    for: previewSubtitles
                ),
                fpsMilliframe: Int((normalizedFPS * 1_000).rounded()),
                totalFrames: previewTotalFrames
            ),
            normalizedFPS: normalizedFPS,
            rawCanvasTotalFrames: previewTotalFrames,
            quantizationCorrectionFPS: normalizedFPS
        )
        nleClipTransitionResizePreviewTransitions = mutation.transitions
        nleClipTransitionPreviewTransitions = mutation.transitions
        nleClipTransitionPreviewLoopRange = nil
        let focusFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            transitions: mutation.transitions
        ) ?? session.originalPlayheadFrame
        playbackController.pause()
        setPlaybackActive(false)

        if startsResizeSession {
            logNLEClipTransitionMutation(
                source: "resize_started",
                operation: "resize",
                pair: pair,
                beforeProjection: beforeProjection,
                afterProjection: afterProjection,
                beforeTransitions: session.beforeTimeline.nleClipTransitions,
                afterTransitions: mutation.transitions,
                beforeSubtitles: session.beforeSubtitles,
                afterSubtitles: previewSubtitles,
                adjustmentFrames: subtitleMutation.adjustmentFrames,
                fps: normalizedFPS
            )
        }

        guard finished else {
            scheduleNLEMultisourcePlayerRebuild(
                reason: "clip_transition_resize_preview",
                focusFrame: focusFrame,
                preservesExistingSpeechRanges: true,
                startsPlaybackWhenReady: false
            )
            return
        }

        defer {
            nleClipTransitionResizePreviewTimelineCache = nil
            nleClipTransitionResizePreviewTransitions = nil
            nleClipTransitionPreviewTransitions = nil
            nleClipTransitionResizeSession = nil
            nleClipTransitionResizePair = nil
        }
        guard mutation.transitions != session.beforeTimeline.nleClipTransitions else {
            return
        }
        nleClipTransitions = mutation.transitions
        nleClipTransitionSubtitleAdjustmentByPair =
            subtitleMutation.adjustmentByPair
        if subtitles != subtitleMutation.subtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = subtitleMutation.subtitles
        }
        registerNLETimelineEdit(
            before: session.beforeTimeline,
            beforeSubtitles: session.beforeSubtitles
        )
        logNLEClipTransitionMutation(
            source: "resize_commit",
            operation: "resize",
            pair: pair,
            beforeProjection: beforeProjection,
            afterProjection: afterProjection,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            afterTransitions: mutation.transitions,
            beforeSubtitles: session.beforeSubtitles,
            afterSubtitles: subtitleMutation.subtitles,
            adjustmentFrames: subtitleMutation.adjustmentFrames,
            fps: normalizedFPS
        )
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_resize_commit",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true,
            startsPlaybackWhenReady: false
        )
        scheduleAutosaveBackupIfNeeded()
    }

    private func clearNLEClipTransitionEditSession() {
        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitionEditPresentation = nil
        nleClipTransitionEditSession = nil
    }

    private func publishNLEClipTransitionDraftPreview() {
        guard let presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        let requested: NLEClipTransition? = presentation.effect == .dissolve
            ? NLEClipTransition(
                leftClipID: presentation.pair.leftClipID,
                rightClipID: presentation.pair.rightClipID,
                audioMode: presentation.audioMode,
                durationFrames: presentation.durationFrames
            )
            : nil
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: requested,
            pair: presentation.pair,
            transitions: session.beforeTimeline.nleClipTransitions,
            clips: nleTimelineClips
        )
        nleClipTransitionPreviewTransitions = mutation.transitions
        nleClipTransitionPreviewLoopRange = nil
        let editPointFrame = nleClipTransitionEditPointFrame(
            pair: presentation.pair,
            transitions: mutation.transitions
        ) ?? session.originalPlayheadFrame
        playbackController.pause()
        setPlaybackActive(false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_preview",
            focusFrame: editPointFrame,
            preservesExistingSpeechRanges: true,
            startsPlaybackWhenReady: false
        )
    }

    private func nleClipTransitionEditPointFrame(
        pair: NLEClipTransitionPair,
        transitions: [NLEClipTransition]
    ) -> Int? {
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: transitions
        )
        if let overlap = projection.overlaps.first(where: {
            $0.transition.pair == pair
        }) {
            return overlap.editPointFrame
        }
        return projection.clips.first(where: { $0.clip.id == pair.leftClipID })?
            .timelineEndFrame
    }

    private func resolveNLEClipTransitionAudioAvailability(
        pair: NLEClipTransitionPair
    ) async {
        let leftHasAudio = await nleClipHasAudio(id: pair.leftClipID)
        let rightHasAudio = await nleClipHasAudio(id: pair.rightClipID)
        guard var presentation = nleClipTransitionEditPresentation,
              presentation.pair == pair else { return }
        presentation.leftHasAudio = leftHasAudio
        presentation.rightHasAudio = rightHasAudio
        presentation.audioAvailabilityResolved = true
        if !presentation.hasAnyAudio {
            presentation.audioMode = .none
        }
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview()
    }

    private func nleClipHasAudio(id: String) async -> Bool {
        guard let clip = nleTimelineClips.first(where: { $0.id == id }) else {
            return false
        }
        let asset: AVAsset
        if let runtimeAsset = nleRuntimeAssetByClipID[id] {
            asset = runtimeAsset
        } else if let url = resolvedFileBackedRuntimeURL(for: clip) {
            asset = AVURLAsset(url: url)
        } else {
            return false
        }
        return ((try? await asset.loadTracks(withMediaType: .audio))?.isEmpty == false)
    }

    private func nleClipTransitionSubtitleMutation(
        source: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        beforeTimeline: NLETimelineEditSnapshot,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        fps: Double
    ) -> NLEClipTransitionSubtitleMutationResult {
        let beforeTransition = beforeTimeline.nleClipTransitions.first {
            $0.pair == pair
        }
        let afterTransition = after.acceptedTransitions.first {
            $0.pair == pair
        }
        if beforeTransition == afterTransition {
            return NLEClipTransitionSubtitleMutationResult(
                subtitles: source,
                adjustmentByPair: Dictionary(
                    beforeTimeline.nleClipTransitionSubtitleAdjustments.map {
                        ($0.pair, $0)
                    },
                    uniquingKeysWith: { first, _ in first }
                ),
                operation: "no_op",
                adjustmentFrames: 0
            )
        }

        // Recover one canonical subtitle document, then replay every accepted
        // transition in timeline order. This makes transition adjustments
        // commutative: deleting the first of several dissolves cannot restore
        // a later cue to an intermediate snapshot captured after that first
        // dissolve was applied.
        let canonicalSource = nleClipTransitionCanonicalSubtitleSource(
            source,
            adjustments: beforeTimeline.nleClipTransitionSubtitleAdjustments,
            transitionOrder: before.acceptedTransitions,
            fps: fps
        )
        let reprojection = nleClipTransitionSubtitleReprojection(
            canonicalSource: canonicalSource,
            transitions: after.acceptedTransitions,
            fps: fps
        )
        let operation: String
        if beforeTransition == nil {
            operation = "add"
        } else if afterTransition == nil {
            operation = "remove"
        } else {
            operation = "update"
        }
        return NLEClipTransitionSubtitleMutationResult(
            subtitles: reprojection.subtitles,
            adjustmentByPair: reprojection.adjustmentByPair,
            operation: operation,
            adjustmentFrames: operation == "remove"
                ? nleClipTransitionRightStartDelta(
                    pair: pair,
                    before: before,
                    after: after
                )
                : nleClipTransitionEditPointDelta(
                    pair: pair,
                    before: before,
                    after: after
                )
        )
    }

    private func nleClipTransitionCanonicalSubtitleSource(
        _ source: [SubtitleSegment],
        adjustments: [NLEClipTransitionSubtitleAdjustment],
        transitionOrder: [NLEClipTransition],
        fps: Double
    ) -> [SubtitleSegment] {
        guard !adjustments.isEmpty else { return source }
        let orderByPair = Dictionary(
            uniqueKeysWithValues: transitionOrder.enumerated().map {
                ($0.element.pair, $0.offset)
            }
        )
        let ordered = adjustments.sorted { lhs, rhs in
            let lhsOrder = orderByPair[lhs.pair] ?? Int.max
            let rhsOrder = orderByPair[rhs.pair] ?? Int.max
            if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
            if lhs.pair.leftClipID != rhs.pair.leftClipID {
                return lhs.pair.leftClipID < rhs.pair.leftClipID
            }
            return lhs.pair.rightClipID < rhs.pair.rightClipID
        }

        var canonical = source
        for adjustment in ordered.reversed()
        where adjustment.originalSubtitleTimings.isEmpty {
            canonical = NLEClipTransitionSubtitleRemapping.restoring(
                canonical,
                adjustment: adjustment,
                fps: fps
            )
        }

        var timingByID:
            [UUID: NLEClipTransitionSubtitleTimingSnapshot] = [:]
        for adjustment in ordered {
            for timing in adjustment.originalSubtitleTimings
            where timingByID[timing.segmentID] == nil {
                timingByID[timing.segmentID] = timing
            }
        }
        guard !timingByID.isEmpty, let pair = ordered.first?.pair else {
            return canonical
        }
        return NLEClipTransitionSubtitleRemapping.restoring(
            canonical,
            adjustment: NLEClipTransitionSubtitleAdjustment(
                pair: pair,
                appliedShiftFrames: 0,
                affectedSubtitleIDs: [],
                originalSubtitleTimings: Array(timingByID.values)
            ),
            fps: fps
        )
    }

    private func nleClipTransitionSubtitleReprojection(
        canonicalSource: [SubtitleSegment],
        transitions: [NLEClipTransition],
        fps: Double
    ) -> NLEClipTransitionSubtitleReprojectionResult {
        let canonicalTimingByID = Dictionary(
            uniqueKeysWithValues: canonicalSource.map { segment in
                (
                    segment.id,
                    NLEClipTransitionSubtitleTimingSnapshot(
                        segmentID: segment.id,
                        startFrame: nleClipTransitionSignedFrame(
                            for: segment.start,
                            fps: fps
                        ),
                        endFrame: nleClipTransitionSignedFrame(
                            for: segment.end,
                            fps: fps
                        )
                    )
                )
            }
        )
        var projected = canonicalSource
        var appliedTransitions: [NLEClipTransition] = []
        var adjustmentByPair:
            [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] = [:]

        for transition in transitions {
            let beforeProjection = NLEClipTransitionEngineAdapter.projection(
                clips: nleTimelineClips,
                transitions: appliedTransitions
            )
            let nextTransitions = appliedTransitions + [transition]
            let afterProjection = NLEClipTransitionEngineAdapter.projection(
                clips: nleTimelineClips,
                transitions: nextTransitions
            )
            let remapped = NLEClipTransitionSubtitleRemapping.remap(
                projected,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps
            )
            let aligned = nleClipTransitionSubtitlesAligningEditPoint(
                sourceBeforeProjection: projected,
                sourceAfterProjection: remapped,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps
            )
            if let adjustment = NLEClipTransitionSubtitleRemapping.adjustment(
                from: projected,
                to: aligned,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps
            ) {
                let canonicalTimings = adjustment.originalSubtitleTimings
                    .compactMap { canonicalTimingByID[$0.segmentID] }
                    .sorted { $0.segmentID.uuidString < $1.segmentID.uuidString }
                adjustmentByPair[transition.pair] =
                    NLEClipTransitionSubtitleAdjustment(
                        pair: transition.pair,
                        appliedShiftFrames: adjustment.appliedShiftFrames,
                        affectedSubtitleIDs: adjustment.affectedSubtitleIDs,
                        originalSubtitleTimings: canonicalTimings
                    )
            }
            projected = aligned
            appliedTransitions = nextTransitions
        }

        return NLEClipTransitionSubtitleReprojectionResult(
            subtitles: projected,
            adjustmentByPair: adjustmentByPair
        )
    }

    private func nleClipTransitionSignedFrame(
        for time: TimeInterval,
        fps: Double
    ) -> Int {
        time < 0
            ? -FrameClockSync.frame(for: -time, fps: fps)
            : FrameClockSync.frame(for: time, fps: fps)
    }

    private func nleClipTransitionSubtitlesAligningEditPoint(
        sourceBeforeProjection: [SubtitleSegment],
        sourceAfterProjection: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        fps: Double
    ) -> [SubtitleSegment] {
        guard let referenceFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            projection: before
        ),
        let targetFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            projection: after
        ),
        let adjacentPair = nleClipTransitionAdjacentSubtitlePair(
            in: sourceBeforeProjection,
            referenceFrame: referenceFrame,
            fps: fps
        ),
        let aligned = SubtitleSeamAlignment.alignedRows(
            in: sourceAfterProjection,
            leftSegmentID: adjacentPair.left,
            rightSegmentID: adjacentPair.right,
            seamFrame: targetFrame,
            fps: fps
        ) else {
            return sourceAfterProjection
        }
        return aligned
    }

    private func nleClipTransitionAdjacentSubtitlePair(
        in source: [SubtitleSegment],
        referenceFrame: Int,
        fps: Double
    ) -> (left: UUID, right: UUID)? {
        let ordered = source.filter { !$0.isGap }.sorted { lhs, rhs in
            let lhsRange = FrameClockSync.segmentFrameRange(for: lhs, fps: fps)
            let rhsRange = FrameClockSync.segmentFrameRange(for: rhs, fps: fps)
            if lhsRange.lowerBound == rhsRange.lowerBound {
                return lhs.index < rhs.index
            }
            return lhsRange.lowerBound < rhsRange.lowerBound
        }
        guard ordered.count >= 2,
              let leftOffset = ordered.lastIndex(where: {
                  FrameClockSync.segmentFrameRange(for: $0, fps: fps).lowerBound
                      < referenceFrame
              }),
              leftOffset + 1 < ordered.count else {
            return nil
        }
        return (ordered[leftOffset].id, ordered[leftOffset + 1].id)
    }

    private func nleClipTransitionEditPointFrame(
        pair: NLEClipTransitionPair,
        projection: NLEClipTransitionProjection
    ) -> Int? {
        if let overlap = projection.overlaps.first(where: {
            $0.transition.pair == pair
        }) {
            return overlap.editPointFrame
        }
        return projection.clips.first(where: { $0.clip.id == pair.leftClipID })?
            .timelineEndFrame
    }

    private func nleClipTransitionEditPointDelta(
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection
    ) -> Int {
        guard let beforeFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            projection: before
        ),
        let afterFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            projection: after
        ) else {
            return 0
        }
        return afterFrame - beforeFrame
    }

    private func nleClipTransitionRightStartDelta(
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection
    ) -> Int {
        guard let oldStart = before.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame,
        let newStart = after.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame else {
            return 0
        }
        return newStart - oldStart
    }

    private func logNLEClipTransitionMutation(
        source: String,
        operation: String,
        pair: NLEClipTransitionPair,
        beforeProjection: NLEClipTransitionProjection,
        afterProjection: NLEClipTransitionProjection,
        beforeTransitions: [NLEClipTransition],
        afterTransitions: [NLEClipTransition],
        beforeSubtitles: [SubtitleSegment],
        afterSubtitles: [SubtitleSegment],
        adjustmentFrames: Int,
        fps: Double
    ) {
        let beforeDuration = beforeTransitions.first { $0.pair == pair }?
            .durationFrames ?? 0
        let afterDuration = afterTransitions.first { $0.pair == pair }?
            .durationFrames ?? 0
        let beforeIDs = Set(beforeSubtitles.map(\.id))
        let afterIDs = Set(afterSubtitles.map(\.id))
        logAutomation(
            "nle_clip_transition_projection_committed",
            fields: [
                "source": .string(source),
                "operation": .string(operation),
                "left_clip_id": .string(pair.leftClipID),
                "right_clip_id": .string(pair.rightClipID),
                "before_duration_frames": .int(beforeDuration),
                "after_duration_frames": .int(afterDuration),
                "subtitle_adjustment_frames": .int(adjustmentFrames),
                "subtitle_count_before": .int(beforeSubtitles.count),
                "subtitle_count_after": .int(afterSubtitles.count),
                "subtitle_changed_count": .int(
                    nleClipTransitionChangedSubtitleCount(
                        before: beforeSubtitles,
                        after: afterSubtitles,
                        fps: fps
                    )
                ),
                "subtitle_ids_preserved": .bool(beforeIDs == afterIDs),
                "subtitle_signature_before": .string(
                    nleClipTransitionSubtitleFrameSignature(
                        beforeSubtitles,
                        fps: fps
                    )
                ),
                "subtitle_signature_after": .string(
                    nleClipTransitionSubtitleFrameSignature(
                        afterSubtitles,
                        fps: fps
                    )
                ),
                "transition_count_before": .int(beforeTransitions.count),
                "transition_count_after": .int(afterTransitions.count),
                "total_frames_before": .int(beforeProjection.totalFrames),
                "total_frames_after": .int(afterProjection.totalFrames),
                "status": .string("ok")
            ]
        )
    }

    private func nleClipTransitionChangedSubtitleCount(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        fps: Double
    ) -> Int {
        let afterByID = Dictionary(
            after.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var changed = before.reduce(into: 0) { count, segment in
            guard let updated = afterByID[segment.id] else {
                count += 1
                return
            }
            if FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                != FrameClockSync.segmentFrameRange(for: updated, fps: fps) {
                count += 1
            }
        }
        let beforeIDs = Set(before.map(\.id))
        changed += after.lazy.filter { !beforeIDs.contains($0.id) }.count
        return changed
    }

    private func nleClipTransitionSubtitleFrameSignature(
        _ source: [SubtitleSegment],
        fps: Double
    ) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        func combine(_ bytes: [UInt8]) {
            for byte in bytes {
                hash ^= UInt64(byte)
                hash &*= 1_099_511_628_211
            }
        }
        for segment in source.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            combine(Array(segment.id.uuidString.utf8))
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            combine(Array(String(range.lowerBound).utf8))
            combine(Array(String(range.upperBound).utf8))
        }
        return String(format: "%016llx", hash)
    }

}
