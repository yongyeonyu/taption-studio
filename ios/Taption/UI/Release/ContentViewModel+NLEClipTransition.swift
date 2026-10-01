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
        let effectiveDetails = explicitTransitions == nil
            ? (nleClipTransitionPreviewDetailsByPair
                ?? nleClipTransitionDetailsByPair)
            : nleClipTransitionDetailsByPair
        let snapshot = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: nleTimelineClips,
            transitions: effectiveTransitions,
            detailsByPair: effectiveDetails,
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
        var coordinator = nleClipTransitionFeatureOwner.coordinator
        coordinator.clearDrafts()
        nleClipTransitionFeatureOwner.coordinator = coordinator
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
        let resolvedDetails: NLEClipTransitionDetails
        if let existing {
            let resolution = NLEClipTransitionDetailsResolver.resolve(
                nleClipTransitionDetailsByPair[pair],
                for: existing
            )
            guard resolution.isExecutable else { return }
            resolvedDetails = resolution.details
        } else {
            resolvedDetails = .legacyCentered(
                for: requested.replacing(durationFrames: durationFrames)
            )
        }
        let sideFrames = nleClipTransitionSideFrames(
            before: resolvedDetails.framesBeforeEditPoint,
            after: resolvedDetails.framesAfterEditPoint,
            fitting: durationFrames
        )
        let parameters = NLETransitionEffectDispatch.resolvedParameters(
            for: requested.replacing(durationFrames: durationFrames),
            details: existing == nil ? nil : resolvedDetails
        ) ?? []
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
            framesBeforeEditPoint: sideFrames.before,
            framesAfterEditPoint: sideFrames.after,
            alignmentPreset: nleClipTransitionAlignmentPreset(
                before: sideFrames.before,
                after: sideFrames.after
            ),
            sidesLinked: existing == nil
                || sideFrames.before == sideFrames.after,
            parameters: parameters,
            leftHasAudio: false,
            rightHasAudio: false,
            audioAvailabilityResolved: false,
            preservesImportedExactDurationUntilEdited: existing != nil,
            isDurationLimitedByMedia:
                (existing?.durationFrames ?? defaultFrames)
                    > mutation.maximumDurationFrames
        )
        var coordinator = nleClipTransitionFeatureOwner.coordinator
        coordinator.beginEdit(session: session, presentation: presentation)
        nleClipTransitionFeatureOwner.coordinator = coordinator
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: false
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
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        presentation.effect = effect
        if effect == .none {
            presentation.audioMode = .none
            presentation.parameters = []
        } else if let kind = effect.kind {
            presentation.parameters = NLETransitionEffectDispatch
                .effectDescriptor(for: kind)?.defaultParameters ?? []
        }
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying
        )
    }

    func setNLEClipTransitionDuration(seconds requestedSeconds: Double) {
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession,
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
        let durationFrames = min(
            presentation.maximumDurationFrames,
            requestedFrames
        )
        if presentation.sidesLinked {
            presentation.durationFrames = durationFrames
        } else {
            let currentDuration = max(1, presentation.durationFrames)
            let scaledBefore = Int(
                (Double(presentation.framesBeforeEditPoint)
                    / Double(currentDuration)
                    * Double(durationFrames)).rounded()
            )
            presentation.framesBeforeEditPoint = min(
                durationFrames,
                max(0, scaledBefore)
            )
            presentation.framesAfterEditPoint =
                durationFrames - presentation.framesBeforeEditPoint
            presentation.alignmentPreset = nleClipTransitionAlignmentPreset(
                before: presentation.framesBeforeEditPoint,
                after: presentation.framesAfterEditPoint
            )
        }
        presentation.isDurationLimitedByMedia =
            requestedFrames > presentation.maximumDurationFrames
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying,
            debouncesPlayerRebuild: true
        )
    }

    func setNLEClipTransitionAudioEnabled(_ enabled: Bool) {
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        presentation.audioMode = enabled && presentation.audioControlIsEnabled
            ? .equalPower
            : .none
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying
        )
    }

    func setNLEClipTransitionAlignment(_ preset: ClipTransitionAlignmentPreset) {
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        let duration = max(1, presentation.durationFrames)
        switch preset {
        case .center:
            presentation.framesBeforeEditPoint = duration / 2
            presentation.framesAfterEditPoint =
                duration - presentation.framesBeforeEditPoint
            presentation.sidesLinked = true
        case .start:
            presentation.framesBeforeEditPoint = 0
            presentation.framesAfterEditPoint = duration
            presentation.sidesLinked = false
        case .end:
            presentation.framesBeforeEditPoint = duration
            presentation.framesAfterEditPoint = 0
            presentation.sidesLinked = false
        case .custom:
            presentation.sidesLinked = false
        }
        presentation.alignmentPreset = preset
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying
        )
    }

    func setNLEClipTransitionSidesLinked(_ linked: Bool) {
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        presentation.sidesLinked = linked
        if linked {
            guard presentation.maximumDurationFrames >= 2 else {
                presentation.framesBeforeEditPoint = 0
                presentation.framesAfterEditPoint = min(
                    1,
                    presentation.maximumDurationFrames
                )
                presentation.alignmentPreset = .center
                presentation.preservesImportedExactDurationUntilEdited = false
                nleClipTransitionEditPresentation = presentation
                publishNLEClipTransitionDraftPreview(
                    presentation,
                    session: session,
                    startsPlaybackWhenReady: isPlaying
                )
                return
            }
            let equalSide = min(
                presentation.maximumDurationFrames / 2,
                max(
                    1,
                    Int((Double(presentation.durationFrames) / 2).rounded())
                )
            )
            presentation.framesBeforeEditPoint = equalSide
            presentation.framesAfterEditPoint = equalSide
            presentation.alignmentPreset = .center
        } else {
            presentation.alignmentPreset = .custom
        }
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying
        )
    }

    func setNLEClipTransitionSideFrames(
        _ side: ClipTransitionFrameSide,
        frames requestedFrames: Int
    ) {
        guard var presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        let requested = max(0, requestedFrames)
        if presentation.sidesLinked {
            let sideFrames = min(
                requested,
                presentation.maximumDurationFrames / 2
            )
            presentation.framesBeforeEditPoint = sideFrames
            presentation.framesAfterEditPoint = sideFrames
            presentation.alignmentPreset = .center
        } else {
            switch side {
            case .beforeEditPoint:
                presentation.framesBeforeEditPoint = min(
                    requested,
                    max(
                        0,
                        presentation.maximumDurationFrames
                            - presentation.framesAfterEditPoint
                    )
                )
            case .afterEditPoint:
                presentation.framesAfterEditPoint = min(
                    requested,
                    max(
                        0,
                        presentation.maximumDurationFrames
                            - presentation.framesBeforeEditPoint
                    )
                )
            }
            if presentation.durationFrames == 0 {
                switch side {
                case .beforeEditPoint:
                    presentation.framesAfterEditPoint = 1
                case .afterEditPoint:
                    presentation.framesBeforeEditPoint = 1
                }
            }
            presentation.alignmentPreset = nleClipTransitionAlignmentPreset(
                before: presentation.framesBeforeEditPoint,
                after: presentation.framesAfterEditPoint
            )
        }
        presentation.preservesImportedExactDurationUntilEdited = false
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying
        )
    }

    func setNLEClipTransitionEffectParameter(key: String, value: String) {
        guard var presentation = nleClipTransitionEditPresentation,
              let kind = presentation.effect.kind,
              let descriptor = NLETransitionEffectDispatch.effectDescriptor(
                  for: kind
              ),
              descriptor.allowedParameterKeys.contains(key),
              let parameter = NLETransitionEffectParameter(
                  key: key,
                  value: value
              ),
              let session = nleClipTransitionEditSession else { return }
        var values = Dictionary(
            uniqueKeysWithValues: presentation.parameters.map {
                ($0.key, $0.value)
            }
        )
        values[key] = parameter.value
        presentation.parameters = descriptor.allowedParameterKeys.compactMap {
            guard let value = values[$0] else { return nil }
            return NLETransitionEffectParameter(key: $0, value: value)
        }
        nleClipTransitionEditPresentation = presentation
        publishNLEClipTransitionDraftPreview(
            presentation,
            session: session,
            startsPlaybackWhenReady: isPlaying,
            debouncesPlayerRebuild: true
        )
    }

    func cancelNLEClipTransitionEdit() {
        clearNLEClipTransitionEditSession()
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
        guard let beforeDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                session.beforeTimeline.nleClipTransitionDetails,
                matching: session.beforeTimeline.nleClipTransitions
            ) else {
            cancelNLEClipTransitionEdit()
            return
        }
        var afterDetailsByPair = beforeDetailsByPair
        if let applied = mutation.appliedTransition {
            afterDetailsByPair[presentation.pair] =
                nleClipTransitionDetails(
                    from: presentation,
                    fitting: applied
                )
        } else {
            afterDetailsByPair.removeValue(forKey: presentation.pair)
        }
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: session.beforeTimeline.nleClipTransitions,
            detailsByPair: beforeDetailsByPair
        )
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions,
            detailsByPair: afterDetailsByPair
        )
        // Keep semantic edit-point truth for playback while the subtitle seam
        // follows the separately authored visual 50% frame of the effect.
        // Both values come from the same immutable frame projection.
        let projectedStopFrame = afterProjection.overlaps.first(where: {
            $0.transition.pair == presentation.pair
        })?.editPointFrame
        let subtitleAlignmentFrame = afterProjection.overlaps.first(where: {
            $0.transition.pair == presentation.pair
        }).map {
            $0.timelineStartFrame + $0.durationFrames / 2
        }
        let stopFrame = projectedStopFrame ?? session.originalPlayheadFrame
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: session.beforeSubtitles,
            pair: presentation.pair,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            beforeDetailsByPair: beforeDetailsByPair,
            beforeAdjustments:
                session.beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            afterDetailsByPair: afterDetailsByPair,
            clips: nleTimelineClips,
            fps: presentation.timelineFPS,
            alignmentFrame: subtitleAlignmentFrame
        )

        nleClipTransitionPreviewTransitions = nil
        nleClipTransitionPreviewDetailsByPair = nil
        nleClipTransitionPreviewLoopRange = nil
        nleClipTransitions = mutation.transitions
        nleClipTransitionDetailsByPair = afterDetailsByPair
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
        var coordinator = nleClipTransitionFeatureOwner.coordinator
        coordinator.previewRebuildTask?.cancel()
        coordinator.previewRebuildTask = nil
        nleClipTransitionFeatureOwner.coordinator = coordinator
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
            "nle_clip_transition_committed",
            fields: [
                "left_clip_id": .string(presentation.pair.leftClipID),
                "right_clip_id": .string(presentation.pair.rightClipID),
                "semantic_edit_point_frame": .int(projectedStopFrame ?? -1),
                "visual_midpoint_frame": .int(subtitleAlignmentFrame ?? -1),
                "playhead_frame": .int(videoState.currentFrame),
                "fps": .double(presentation.timelineFPS),
                "subtitle_alignment": .string(
                    subtitleAlignmentFrame == nil
                        ? "none"
                        : "visual_midpoint_frame_native"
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
        guard let beforeDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                beforeTimeline.nleClipTransitionDetails,
                matching: beforeTimeline.nleClipTransitions
            ) else {
            return
        }
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: beforeTimeline.nleClipTransitions,
            detailsByPair: beforeDetailsByPair
        )
        let mutation = NLEClipTransitionEngineAdapter.mutation(
            requested: nil,
            pair: pair,
            transitions: beforeTimeline.nleClipTransitions,
            clips: nleTimelineClips
        )
        var afterDetailsByPair = beforeDetailsByPair
        afterDetailsByPair.removeValue(forKey: pair)
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions,
            detailsByPair: afterDetailsByPair
        )
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: beforeSubtitles,
            pair: pair,
            beforeTransitions: beforeTimeline.nleClipTransitions,
            beforeDetailsByPair: beforeDetailsByPair,
            beforeAdjustments:
                beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            afterDetailsByPair: afterDetailsByPair,
            clips: nleTimelineClips,
            fps: normalizedFPS
        )
        let stopFrame = beforeProjection.overlaps.first(where: {
            $0.transition.pair == pair
        })?.editPointFrame ?? videoState.currentFrame

        nleClipTransitions = mutation.transitions
        nleClipTransitionDetailsByPair = afterDetailsByPair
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
        guard let beforeDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                session.beforeTimeline.nleClipTransitionDetails,
                matching: session.beforeTimeline.nleClipTransitions
            ) else {
            nleClipTransitionResizeSession = nil
            nleClipTransitionResizePair = nil
            return
        }
        var afterDetailsByPair = beforeDetailsByPair
        if let applied = mutation.appliedTransition {
            let sourceDetails = NLEClipTransitionDetailsResolver.resolve(
                beforeDetailsByPair[pair],
                for: original
            ).details
            let sides = nleClipTransitionSideFrames(
                before: sourceDetails.framesBeforeEditPoint,
                after: sourceDetails.framesAfterEditPoint,
                fitting: applied.durationFrames
            )
            afterDetailsByPair[pair] = NLEClipTransitionDetails(
                pair: pair,
                kind: applied.kind,
                framesBeforeEditPoint: sides.before,
                framesAfterEditPoint: sides.after,
                parameters: sourceDetails.parameters
            )
        }
        let beforeProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: session.beforeTimeline.nleClipTransitions,
            detailsByPair: beforeDetailsByPair
        )
        let afterProjection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions,
            detailsByPair: afterDetailsByPair
        )
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let subtitleMutation = NLEClipTransitionSubtitleProjector.mutation(
            source: session.beforeSubtitles,
            pair: pair,
            beforeTransitions: session.beforeTimeline.nleClipTransitions,
            beforeDetailsByPair: beforeDetailsByPair,
            beforeAdjustments:
                session.beforeTimeline.nleClipTransitionSubtitleAdjustments,
            before: beforeProjection,
            after: afterProjection,
            afterDetailsByPair: afterDetailsByPair,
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
        nleClipTransitionPreviewDetailsByPair = afterDetailsByPair
        nleClipTransitionPreviewLoopRange = nil
        let focusFrame = nleClipTransitionEditPointFrame(
            pair: pair,
            transitions: mutation.transitions,
            detailsByPair: afterDetailsByPair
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
            nleClipTransitionPreviewDetailsByPair = nil
            nleClipTransitionResizeSession = nil
            nleClipTransitionResizePair = nil
        }
        guard mutation.transitions != session.beforeTimeline.nleClipTransitions
                || afterDetailsByPair != beforeDetailsByPair else {
            return
        }
        nleClipTransitions = mutation.transitions
        nleClipTransitionDetailsByPair = afterDetailsByPair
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
        let restoreFrame = nleClipTransitionEditSession?.originalPlayheadFrame
        let wasPreviewing = nleClipTransitionPreviewLoopRange != nil
        var coordinator = nleClipTransitionFeatureOwner.coordinator
        coordinator.clearEdit()
        nleClipTransitionFeatureOwner.coordinator = coordinator
        if wasPreviewing {
            playbackController.pause()
            setPlaybackActive(false)
        }
        if let restoreFrame {
            seek(
                toFrame: restoreFrame,
                exact: true,
                clearsSelection: false,
                seekSettleReason: "clip_transition_preview_cancel"
            )
        }
    }

    private func nleClipTransitionEditPointFrame(
        pair: NLEClipTransitionPair,
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:]
    ) -> Int? {
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: transitions,
            detailsByPair: detailsByPair
        )
        if let overlap = projection.overlaps.first(where: {
            $0.transition.pair == pair
        }) {
            return overlap.editPointFrame
        }
        return projection.clips.first(where: { $0.clip.id == pair.leftClipID })?
            .timelineEndFrame
    }

    private func nleClipTransitionAlignmentPreset(
        before: Int,
        after: Int
    ) -> ClipTransitionAlignmentPreset {
        if before == 0 { return .start }
        if after == 0 { return .end }
        if abs(before - after) <= 1 { return .center }
        return .custom
    }

    private func nleClipTransitionSideFrames(
        before: Int,
        after: Int,
        fitting duration: Int
    ) -> (before: Int, after: Int) {
        let target = max(1, duration)
        let sourceBefore = max(0, before)
        let sourceAfter = max(0, after)
        let (sourceDuration, overflow) = sourceBefore.addingReportingOverflow(
            sourceAfter
        )
        guard !overflow, sourceDuration > 0 else {
            let fittedBefore = target / 2
            return (fittedBefore, target - fittedBefore)
        }
        if sourceDuration == target {
            return (sourceBefore, sourceAfter)
        }
        let fittedBefore = min(
            target,
            max(
                0,
                Int(
                    (Double(sourceBefore) / Double(sourceDuration)
                        * Double(target)).rounded()
                )
            )
        )
        return (fittedBefore, target - fittedBefore)
    }

    private func nleClipTransitionDetails(
        from presentation: ClipTransitionEditPresentation,
        fitting transition: NLEClipTransition
    ) -> NLEClipTransitionDetails {
        let sides = nleClipTransitionSideFrames(
            before: presentation.framesBeforeEditPoint,
            after: presentation.framesAfterEditPoint,
            fitting: transition.durationFrames
        )
        return NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: sides.before,
            framesAfterEditPoint: sides.after,
            parameters: presentation.parameters
        )
    }

    private func publishNLEClipTransitionDraftPreview(
        _ presentation: ClipTransitionEditPresentation,
        session: ClipTransitionEditSession,
        startsPlaybackWhenReady: Bool,
        debouncesPlayerRebuild: Bool = false
    ) {
        let requested = presentation.effect.kind.map {
            NLEClipTransition(
                leftClipID: presentation.pair.leftClipID,
                rightClipID: presentation.pair.rightClipID,
                kind: $0,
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
        guard var detailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                session.beforeTimeline.nleClipTransitionDetails,
                matching: session.beforeTimeline.nleClipTransitions
            ) else {
            clearNLEClipTransitionEditSession()
            return
        }
        if let applied = mutation.appliedTransition {
            detailsByPair[presentation.pair] = nleClipTransitionDetails(
                from: presentation,
                fitting: applied
            )
        } else {
            detailsByPair.removeValue(forKey: presentation.pair)
        }
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: nleTimelineClips,
            transitions: mutation.transitions,
            detailsByPair: detailsByPair
        )
        nleClipTransitionPreviewTransitions = mutation.transitions
        nleClipTransitionPreviewDetailsByPair = detailsByPair
        let overlap = projection.overlaps.first {
            $0.transition.pair == presentation.pair
        }
        nleClipTransitionPreviewLoopRange = overlap.map {
            FrameClockSync.time(
                for: $0.timelineStartFrame,
                fps: presentation.timelineFPS
            )...FrameClockSync.time(
                for: max($0.timelineStartFrame, $0.timelineEndFrame - 1),
                fps: presentation.timelineFPS
            )
        }
        let focusFrame = overlap.map {
            $0.timelineStartFrame + $0.durationFrames / 2
        } ?? session.originalPlayheadFrame
        scheduleNLEClipTransitionDraftPreviewRebuild(
            sessionID: session.id,
            focusFrame: focusFrame,
            startsPlaybackWhenReady: startsPlaybackWhenReady,
            debounced: debouncesPlayerRebuild
        )
    }

    private func scheduleNLEClipTransitionDraftPreviewRebuild(
        sessionID: UUID,
        focusFrame: Int,
        startsPlaybackWhenReady: Bool,
        debounced: Bool
    ) {
        var coordinator = nleClipTransitionFeatureOwner.coordinator
        coordinator.previewRebuildTask?.cancel()
        coordinator.previewRebuildTask = nil
        if debounced {
            coordinator.previewRebuildTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 80_000_000)
                guard !Task.isCancelled,
                      let self,
                      self.nleClipTransitionEditSession?.id == sessionID else {
                    return
                }
                self.scheduleNLEMultisourcePlayerRebuild(
                    reason: "clip_transition_edit_preview",
                    focusFrame: focusFrame,
                    preservesExistingSpeechRanges: true,
                    startsPlaybackWhenReady: startsPlaybackWhenReady
                )
            }
            nleClipTransitionFeatureOwner.coordinator = coordinator
            return
        }
        nleClipTransitionFeatureOwner.coordinator = coordinator
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_transition_edit_preview",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true,
            startsPlaybackWhenReady: startsPlaybackWhenReady
        )
    }

    func setNLEClipTransitionPreviewPlaying(_ playing: Bool) {
        guard let presentation = nleClipTransitionEditPresentation,
              let session = nleClipTransitionEditSession else { return }
        if playing {
            publishNLEClipTransitionDraftPreview(
                presentation,
                session: session,
                startsPlaybackWhenReady: true
            )
        } else {
            playbackController.pause()
            setPlaybackActive(false)
        }
    }

    func setNLEClipTransitionPreviewProgress(_ progress: Double) {
        guard let range = nleClipTransitionPreviewLoopRange,
              progress.isFinite else { return }
        playbackController.pause()
        setPlaybackActive(false)
        let clamped = min(1, max(0, progress))
        let time = range.lowerBound
            + (range.upperBound - range.lowerBound) * clamped
        seek(
            toFrame: FrameClockSync.frame(
                for: time,
                fps: nleTimelinePrimaryFPS
            ),
            exact: true,
            clearsSelection: false,
            seekSettleReason: "clip_transition_preview_scrub"
        )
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
        guard let leftHasAudio = leftAudioState,
              let rightHasAudio = rightAudioState else { return }
        presentation.leftHasAudio = leftHasAudio
        presentation.rightHasAudio = rightHasAudio
        presentation.audioAvailabilityResolved = true
        if !presentation.hasAnyAudio {
            presentation.audioMode = .none
        }
        nleClipTransitionEditPresentation = presentation
    }

    private func nleClipHasAudio(id: String) async -> Bool? {
        guard let clip = nleTimelineClips.first(where: { $0.id == id }) else {
            return nil
        }
        let asset: AVAsset
        if let runtimeAsset = nleRuntimeAssetByClipID[id] {
            asset = runtimeAsset
        } else if let url = resolvedFileBackedRuntimeURL(for: clip) {
            asset = CameraProxyVideoAsset.make(url: url)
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
