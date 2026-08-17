import AVFoundation
import Foundation
import TaptionCoreEngine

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
        let updatedSubtitles = NLEClipTransitionSubtitleRemapping.remap(
            session.beforeSubtitles,
            pair: presentation.pair,
            before: beforeProjection,
            after: afterProjection,
            fps: presentation.timelineFPS
        )

        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitions = mutation.transitions
        if subtitles != updatedSubtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = updatedSubtitles
        }
        let stopFrame = nleClipTransitionEditPointFrame(
            pair: presentation.pair,
            transitions: mutation.transitions
        ) ?? session.originalPlayheadFrame
        registerNLETimelineEdit(
            before: session.beforeTimeline,
            beforeSubtitles: session.beforeSubtitles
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
        let updatedSubtitles = NLEClipTransitionSubtitleRemapping.remap(
            beforeSubtitles,
            pair: pair,
            before: beforeProjection,
            after: afterProjection,
            fps: FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        )
        let stopFrame = beforeProjection.overlaps.first(where: {
            $0.transition.pair == pair
        })?.editPointFrame ?? videoState.currentFrame

        nleClipTransitions = mutation.transitions
        if subtitles != updatedSubtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = updatedSubtitles
        }
        registerNLETimelineEdit(
            before: beforeTimeline,
            beforeSubtitles: beforeSubtitles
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
        if nleClipTransitionResizeSession == nil
            || nleClipTransitionResizePair != pair {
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
        let previewSubtitles = NLEClipTransitionSubtitleRemapping.remap(
            session.beforeSubtitles,
            pair: pair,
            before: beforeProjection,
            after: afterProjection,
            fps: normalizedFPS
        )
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
        if subtitles != previewSubtitles {
            pendingSubtitleTimelineEditScript = .unsupported
            subtitles = previewSubtitles
        }
        registerNLETimelineEdit(
            before: session.beforeTimeline,
            beforeSubtitles: session.beforeSubtitles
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

}
