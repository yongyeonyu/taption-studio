import AVFoundation
import Foundation
import TaptionCoreEngine

struct NLEClipTransitionSubtitleMutationResult {
    let subtitles: [SubtitleSegment]
    let adjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment]
    let operation: String
    let adjustmentFrames: Int
}

struct NLEClipTransitionSubtitleReprojectionResult {
    let subtitles: [SubtitleSegment]
    let adjustmentByPair:
        [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment]
}

extension ContentViewModel {
    func timelineMagneticCutBoundaryCandidates(
        transitions explicitTransitions: [NLEClipTransition]? = nil
    ) -> TimelineCutBoundaryCandidateStore {
        let effectiveTransitions = explicitTransitions
            ?? nleClipTransitionPreviewTransitions
            ?? nleClipTransitions
        let snapshot = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: nleTimelineClips,
            transitions: effectiveTransitions,
            topologyRevision: nleTimelineClipsRevision,
            transitionRevision: nleClipTransitionsRevision,
            cached: explicitTransitions == nil
                && nleClipTransitionPreviewTransitions == nil
                ? nleClipTransitionProjectionSnapshot
                : nil
        )
        return NLEClipTransitionSnapCandidateProjection.store(
            base: timelineCutBoundaryCandidates,
            clips: nleTimelineClips,
            transitions: effectiveTransitions,
            projection: snapshot.projection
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
        var coordinator = nleClipTransitionCoordinator
        coordinator.clearDrafts()
        nleClipTransitionCoordinator = coordinator
    }

    func beginNLEClipTransitionEdit(pair: NLEClipTransitionPair) {
        guard nleClipTransitionEditPresentation == nil else { return }
        let existing = nleClipTransitions.first { $0.pair == pair }
        guard existing?.kind.isKnown != false else { return }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let factoryDefaults = TaptionFactoryDefaults.current
        let defaultFrames = max(
            1,
            FrameClockSync.frame(
                for: factoryDefaults.clipTransitionDurationSeconds,
                fps: fps
            )
        )
        let requested = existing ?? NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            audioMode: factoryDefaults.clipTransitionAudioDissolveEnabled
                ? .equalPower
                : .none,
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
        let session = ClipTransitionEditSession(
            beforeTimeline: currentNLETimelineEditSnapshot(),
            beforeSubtitles: subtitles,
            originalPlayheadFrame: videoState.currentFrame
        )
        let presentation = ClipTransitionEditPresentation(
            pair: pair,
            effect: existing.map { .effect($0.kind) } ?? .dissolve,
            durationFrames: durationFrames,
            maximumDurationFrames: mutation.maximumDurationFrames,
            timelineFPS: fps,
            audioMode: existing?.audioMode ?? requested.audioMode,
            leftHasAudio: false,
            rightHasAudio: false,
            audioAvailabilityResolved: false,
            preservesImportedExactDurationUntilEdited: existing != nil,
            isDurationLimitedByMedia:
                (existing?.durationFrames ?? defaultFrames)
                    > mutation.maximumDurationFrames
        )
        var coordinator = nleClipTransitionCoordinator
        coordinator.beginEdit(session: session, presentation: presentation)
        nleClipTransitionCoordinator = coordinator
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
        let sessionID = session.id
        let topologyRevision = nleTimelineClipsRevision
        let transitionRevision = nleClipTransitionsRevision
        Task { [weak self] in
            await self?.resolveNLEClipTransitionAudioAvailability(
                pair: pair,
                sessionID: sessionID,
                topologyRevision: topologyRevision,
                transitionRevision: transitionRevision
            )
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
        let requested: NLEClipTransition? = presentation.effect.kind.map { kind in
            NLEClipTransition(
                leftClipID: presentation.pair.leftClipID,
                rightClipID: presentation.pair.rightClipID,
                kind: kind,
                audioMode: presentation.audioMode,
                durationFrames: presentation.durationFrames
            )
        }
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
        // Resolve the post-mutation edit point once, in the same immutable
        // projection that drives playback. The subtitle seam must use this
        // exact frame; it must never fall back to the pre-apply playhead or a
        // seconds/30-fps conversion.
        let projectedStopFrame = afterProjection.overlaps.first(where: {
            $0.transition.pair == presentation.pair
        })?.editPointFrame
        let stopFrame = projectedStopFrame ?? session.originalPlayheadFrame
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: session.beforeSubtitles,
            pair: presentation.pair,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            beforeAdjustments:
                session.beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            clips: nleTimelineClips,
            fps: presentation.timelineFPS,
            alignmentFrame: projectedStopFrame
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
        logAutomation(
            "nle_clip_transition_center_alignment_committed",
            fields: [
                "left_clip_id": .string(presentation.pair.leftClipID),
                "right_clip_id": .string(presentation.pair.rightClipID),
                "projected_center_frame": .int(projectedStopFrame ?? -1),
                "playhead_frame": .int(videoState.currentFrame),
                "fps": .double(presentation.timelineFPS),
                "subtitle_alignment": .string(
                    projectedStopFrame == nil ? "none" : "i_frame_native"
                ),
                "status": .string(
                    projectedStopFrame != nil
                        && videoState.currentFrame == stopFrame
                        ? "ok"
                        : "fallback"
                )
            ]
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
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: beforeSubtitles,
            pair: pair,
            beforeTransitions: beforeTimeline.nleClipTransitions,
            beforeAdjustments:
                beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            clips: nleTimelineClips,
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
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: session.beforeSubtitles,
            pair: pair,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            beforeAdjustments:
                session.beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            clips: nleTimelineClips,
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
        var coordinator = nleClipTransitionCoordinator
        coordinator.clearEdit()
        nleClipTransitionCoordinator = coordinator
    }

    private func publishNLEClipTransitionDraftPreview() {
        guard let presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        let requested: NLEClipTransition? = presentation.effect.kind.map { kind in
            NLEClipTransition(
                leftClipID: presentation.pair.leftClipID,
                rightClipID: presentation.pair.rightClipID,
                kind: kind,
                audioMode: presentation.audioMode,
                durationFrames: presentation.durationFrames
            )
        }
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
        pair: NLEClipTransitionPair,
        sessionID: UUID,
        topologyRevision: Int,
        transitionRevision: Int
    ) async {
        let leftAudioState = await nleClipHasAudio(id: pair.leftClipID)
        let rightAudioState = await nleClipHasAudio(id: pair.rightClipID)
        guard var presentation = nleClipTransitionEditPresentation,
              presentation.pair == pair,
              nleClipTransitionEditSession?.id == sessionID,
              nleTimelineClipsRevision == topologyRevision,
              nleClipTransitionsRevision == transitionRevision else { return }
        let hasKnownAudio = leftAudioState == true || rightAudioState == true
        guard hasKnownAudio || (leftAudioState != nil && rightAudioState != nil) else {
            return
        }
        presentation.leftHasAudio = leftAudioState == true
        presentation.rightHasAudio = rightAudioState == true
        presentation.audioAvailabilityResolved = true
        if !presentation.hasAnyAudio {
            presentation.audioMode = .none
        }
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview()
    }

    private func nleClipHasAudio(id: String) async -> Bool? {
        guard let clip = nleTimelineClips.first(where: { $0.id == id }) else {
            return nil
        }
        let asset: AVAsset
        if let runtimeAsset = nleRuntimeAssetByClipID[id] {
            asset = runtimeAsset
        } else if let url = resolvedFileBackedRuntimeURL(for: clip) {
            asset = AVURLAsset(url: url)
        } else {
            return nil
        }
        do {
            return try await asset.loadTracks(withMediaType: .audio).isEmpty == false
        } catch {
            return nil
        }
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
