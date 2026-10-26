import AVFoundation
import Foundation
import TaptionCoreEngine

/// AVFoundation's mutable composition classes are not `Sendable`, but this
/// payload has a strict ownership handoff: the detached builder finishes all
/// mutation before the result is consumed on MainActor, and the composition is
/// never mutated again after that handoff.
nonisolated struct NLEMultisourceDetachedBuildProduct: @unchecked Sendable {
    let composition: AVMutableComposition
    let playbackComposition: AVMutableComposition?
    let videoComposition: AVMutableVideoComposition?
    let playbackVideoComposition: AVMutableVideoComposition?
    let audioMix: AVMutableAudioMix?
    let playbackAudioMix: AVMutableAudioMix?
    let duration: CMTime
    let videoTrackCount: Int
    let videoSegmentCount: Int
    let elapsedMilliseconds: Int
}

/// Immutable snapshot captured before leaving MainActor. AVAsset references
/// are read-only inputs during this build and remain retained by the model.
nonisolated struct NLEMultisourceDetachedBuildInput: @unchecked Sendable {
    let clips: [AISSProjectMappedClip]
    let fillerState: TaptionTimelineFillerState
    let transitions: [NLEClipTransition]
    let transitionDetails: [NLEClipTransitionDetails]
    let runtimeAssets: [String: AVAsset]
    let playbackRuntimeAssets: [String: AVAsset]?
    let runtimeSourceURLs: [String: URL]
    let seekPreviewAssetsByClipID: [String: AVAsset]
    let timelineFPS: Double
    let minimumTimelineFrames: Int
    let renderPlan: NLEMultisourceTransitionRenderPlan?
}

extension ContentViewModel {
    private nonisolated static func nlePlaybackAsset(
        previewAsset: AVAsset,
        audioAsset: AVAsset
    ) -> AVAsset? {
        guard let previewVideoTrack = previewAsset.tracks(withMediaType: .video).first,
              let playbackAudioTrack = audioAsset.tracks(withMediaType: .audio).first else {
            return nil
        }
        let videoRange = previewVideoTrack.timeRange
        let audioRange = playbackAudioTrack.timeRange
        guard CMTimeCompare(videoRange.start, .zero) == 0,
              CMTimeCompare(audioRange.start, .zero) == 0,
              videoRange.duration.isNumeric,
              audioRange.duration.isNumeric,
              videoRange.duration > .zero,
              audioRange.duration > .zero else {
            return nil
        }
        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(
            withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ), let compositionAudioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            return nil
        }
        do {
            try compositionVideoTrack.insertTimeRange(
                videoRange,
                of: previewVideoTrack,
                at: .zero
            )
            try compositionAudioTrack.insertTimeRange(
                audioRange,
                of: playbackAudioTrack,
                at: .zero
            )
        } catch {
            return nil
        }
        compositionVideoTrack.preferredTransform = previewVideoTrack.preferredTransform
        return composition
    }

    func scheduleNLEMultisourcePlayerRebuild(
        reason: String,
        focusFrame: Int? = nil,
        preservesExistingSpeechRanges: Bool = false,
        preservesExistingWaveform: Bool = false,
        defersWaveformUntilPlayerReady: Bool = false,
        startsPlaybackWhenReady: Bool = false,
        preservingSelectionForEditingOnPlaybackStart: Bool = false,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil,
        forcesEditedQueueComposition: Bool = false,
        forcesProjectComposition: Bool = false
    ) {
        // The drawn clips, not the stored ones (FEAT-027). The composition is
        // what plays, and a hidden clip must not play. Building it from the
        // stored clips would leave the hole in the composition and playback
        // would freeze on it. Identical to the stored clips while nothing is
        // deleted.
        let clips = nleTimelineDrawnClips
        let fillerState = timelineFillerState
        let minimumTimelineFrames = nlePlaybackMinimumTimelineFrames()
        guard !clips.isEmpty,
              forcesEditedQueueComposition || forcesProjectComposition || clips.count > 1
                || nleMultisourceCompositionGeneration > 0
                || minimumTimelineFrames > nleTimelineTotalFrames
                || !fillerState.isEmpty else { return }
        let resolvedDefersWaveformUntilPlayerReady =
            defersWaveformUntilPlayerReady || projectOpenTraceContext != nil
        let timelineFPS = nleTimelinePrimaryFPS
        let playbackTransitions = nleClipTransitionPreviewTransitions
            ?? nleClipTransitions
        let playbackDetailsByPair = nleClipTransitionPreviewDetailsByPair
            ?? nleClipTransitionDetailsByPair
        let playbackTransitionDetails = playbackDetailsByPair.values.sorted {
            if $0.pair.leftClipID != $1.pair.leftClipID {
                return $0.pair.leftClipID < $1.pair.leftClipID
            }
            return $0.pair.rightClipID < $1.pair.rightClipID
        }
        let compositionCacheKey = Self.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: timelineFPS,
            transitions: playbackTransitions,
            transitionDetails: playbackTransitionDetails,
            fillerState: fillerState,
            minimumTimelineFrames: minimumTimelineFrames
        )
        // Never read, hash or decode the project waveform bundle on MainActor.
        // A 30-minute asset also builds a multi-level render cache, which made
        // the editor miss its very first drag after a saved project opened.
        // The player-ready waveform gate restores this exact bundle later on a
        // detached utility task and applies it only after interaction is idle.
        let shouldPreserveExistingWaveform = preservesExistingWaveform
        if isNLEMultisourceCompositionReady(cacheKey: compositionCacheKey) {
            let targetFrame = focusFrame ?? videoState.currentFrame
            let clampedFrame = FrameClockSync.clampedFrame(
                targetFrame,
                totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
            )
            if focusFrame != nil, clampedFrame != videoState.currentFrame {
                seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
            }
            if startsPlaybackWhenReady {
                startPlaybackAfterNLEMultisourceRebuild(
                    preservingSelectionForEditing: preservingSelectionForEditingOnPlaybackStart
                )
            }
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "is_player_ready": .bool(player != nil),
                    "target_frame": .int(clampedFrame),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "preserves_existing_speech_ranges": .bool(preservesExistingSpeechRanges),
                    "preserves_existing_waveform": .bool(shouldPreserveExistingWaveform),
                    "status": .string("current_signature_ready")
                ], context: projectOpenTraceContext)
            )
            return
        }
        // Only a real rebuild needs the plan; the ready-skip above must not
        // pay an O(clips) projection and planning pass.
        let projectionSnapshot = NLEClipTransitionProjectionSnapshotResolver.resolve(
            clips: clips,
            transitions: playbackTransitions,
            detailsByPair: playbackDetailsByPair,
            topologyRevision: nleTimelineClipsRevision,
            transitionRevision: nleClipTransitionsRevision,
            cached: playbackTransitions == nleClipTransitions
                ? nleClipTransitionProjectionSnapshot
                : nil
        )
        let renderPlan = NLEMultisourceTransitionRenderPlanner.makePlan(
            clips: clips,
            timelineFillerState: fillerState,
            transitions: playbackTransitions,
            transitionDetails: playbackTransitionDetails,
            timelineFPS: timelineFPS,
            minimumTimelineFrames: minimumTimelineFrames,
            projection: projectionSnapshot.projection
        )
        loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: loadedMediaRuntimeOverrides?.waveformSourceID,
            waveformCacheKey: loadedMediaRuntimeOverrides?.waveformCacheKey
        )
        let missingClipIDs = clips.compactMap { clip -> String? in
            if nleRuntimeAssetByClipID[clip.id] != nil {
                return nil
            }
            if resolvedFileBackedRuntimeURL(for: clip) != nil {
                return nil
            }
            return clip.id
        }
        guard missingClipIDs.isEmpty else {
            if startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackAfterRuntimeReattach = true
                pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection =
                    pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection
                    || preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "missing_clip_ids": .string(Self.nleClipIDDiagnosticSummary(missingClipIDs)),
                    "missing_clip_count": .int(missingClipIDs.count),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "pending_playback_after_runtime_reattach": .bool(
                        pendingNLEMultisourcePlaybackAfterRuntimeReattach
                    ),
                    "status": .string("missing_runtime_asset")
                ], context: projectOpenTraceContext)
            )
            return
        }

        let targetFrame = focusFrame ?? videoState.currentFrame
        if var inFlight = nleMultisourceCompositionInFlightRequest,
           inFlight.cacheKey == compositionCacheKey,
           inFlight.generation == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            let previousTargetFrame = inFlight.targetFrame
            inFlight.targetFrame = targetFrame
            inFlight.preservesExistingSpeechRanges =
                inFlight.preservesExistingSpeechRanges || preservesExistingSpeechRanges
            // Only reuse resident peaks if EVERY coalesced request is same-source
            // (a split). If any coalesced sibling changes audio topology, force the
            // full reload so peaks stay correct.
            inFlight.preservesExistingWaveform =
                inFlight.preservesExistingWaveform && shouldPreserveExistingWaveform
            inFlight.defersWaveformUntilPlayerReady =
                inFlight.defersWaveformUntilPlayerReady
                || resolvedDefersWaveformUntilPlayerReady
            inFlight.startsPlaybackWhenReady =
                inFlight.startsPlaybackWhenReady || startsPlaybackWhenReady
            inFlight.preservingSelectionForEditingOnPlaybackStart =
                inFlight.preservingSelectionForEditingOnPlaybackStart
                || preservingSelectionForEditingOnPlaybackStart
            if inFlight.projectOpenTraceContext == nil {
                inFlight.projectOpenTraceContext = projectOpenTraceContext
            }
            nleMultisourceCompositionInFlightRequest = inFlight
            if inFlight.startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackGeneration = inFlight.generation
                pendingNLEMultisourcePlaybackPreservesSelection =
                    pendingNLEMultisourcePlaybackPreservesSelection
                    || inFlight.preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_request_coalesced",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "coalesced_into_reason": .string(inFlight.reason),
                    "generation": .int(inFlight.generation),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "previous_target_frame": .int(previousTargetFrame),
                    "target_frame": .int(targetFrame),
                    "starts_playback_when_ready": .bool(inFlight.startsPlaybackWhenReady),
                    "preserves_selection": .bool(inFlight.preservingSelectionForEditingOnPlaybackStart),
                    "preserves_existing_speech_ranges": .bool(inFlight.preservesExistingSpeechRanges),
                    "defers_waveform_until_player_ready": .bool(
                        inFlight.defersWaveformUntilPlayerReady
                    ),
                    "status": .string("pending")
                ], context: inFlight.projectOpenTraceContext)
            )
            return
        }

        nleMultisourceCompositionGeneration += 1
        let generation = nleMultisourceCompositionGeneration
        if nleClipTrimPreviewPendingCompositionGeneration != nil {
            nleClipTrimPreviewPendingCompositionGeneration = generation
        }
        directProjectOpenPlayerPreparationTask?.cancel()
        directProjectOpenPlayerPreparationTask = nil
        if startsPlaybackWhenReady {
            pendingNLEMultisourcePlaybackGeneration = generation
            pendingNLEMultisourcePlaybackPreservesSelection = preservingSelectionForEditingOnPlaybackStart
        } else {
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
        }
        let runtimeAssets = nleRuntimeAssetByClipID
        var playbackRuntimeAssets: [String: AVAsset]?
        if audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
            var enhancedRuntimeAssets = runtimeAssets
            var resolvedBySource: [URL: AVAsset] = [:]
            for clip in clips {
                guard let sourceURL = clip.sourceURL, sourceURL.isFileURL else { continue }
                let fallbackAsset = enhancedRuntimeAssets[clip.id]
                let resolvedAsset: AVAsset
                if let cached = resolvedBySource[sourceURL.standardizedFileURL] {
                    resolvedAsset = cached
                } else {
                    resolvedAsset = audioEnhancementPlaybackAsset(
                        for: sourceURL,
                        fallbackAsset: fallbackAsset
                    )
                    resolvedBySource[sourceURL.standardizedFileURL] = resolvedAsset
                }
                enhancedRuntimeAssets[clip.id] = resolvedAsset
            }
            playbackRuntimeAssets = enhancedRuntimeAssets
        }
        // One resolution (and file-existence probe) per source file, not per clip.
        var resolvedRuntimeURLBySourceURL: [URL: URL?] = [:]
        let runtimeSourceURLs = Dictionary(
            uniqueKeysWithValues: clips.compactMap { clip -> (String, URL)? in
                guard let clipSourceURL = clip.sourceURL else { return nil }
                let resolved: URL?
                if let cached = resolvedRuntimeURLBySourceURL[clipSourceURL] {
                    resolved = cached
                } else {
                    resolved = resolvedFileBackedRuntimeURL(for: clip)
                    resolvedRuntimeURLBySourceURL[clipSourceURL] = resolved
                }
                guard let sourceURL = resolved else { return nil }
                return (clip.id, sourceURL)
            }
        )
        let seekPreviewResolution = resolveNLESeekOptimizedPreviews(
            clips: clips,
            runtimeAssets: runtimeAssets,
            runtimeSourceURLs: runtimeSourceURLs
        )
        nleSeekOptimizedPreviewAssetByClipID =
            seekPreviewResolution.cachedAssetsByClipID
        let seekPreviewMissSummary = seekPreviewResolution
            .cacheMissReasonCounts
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: ",")
        nleSeekOptimizedPreviewRuntimeState =
            NLESeekOptimizedPreviewRuntimeState(
                generation: generation,
                eligibleSourceCount:
                    seekPreviewResolution.eligibleSourceCount,
                cachedSourceCount:
                    seekPreviewResolution.cachedSourceCount,
                cachedClipCount:
                    seekPreviewResolution.cachedAssetsByClipID.count,
                generationRequestCount:
                    seekPreviewResolution.generationRequests.count,
                completedSourceCount: 0,
                failedSourceCount: 0,
                playbackUsesCache: false,
                generationStatus:
                    seekPreviewResolution.generationRequests.isEmpty
                    ? (
                        seekPreviewResolution.cachedSourceCount > 0
                        ? "cache_hit"
                        : "idle"
                    )
                    : "generation_pending"
            )
        let videoClips = clips.filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
        let timelineTrackCount = Set(
            videoClips.map { "\($0.timelineTrackType)|\($0.timelineTrackOrder)|\($0.timelineTrackID)" }
        ).count
        let startedAt = ProcessInfo.processInfo.systemUptime
        nleMultisourceCompositionTask?.cancel()
        nleMultisourceCompositionInFlightRequest = NLEMultisourceCompositionInFlightRequest(
            generation: generation,
            cacheKey: compositionCacheKey,
            reason: reason,
            targetFrame: targetFrame,
            preservesExistingSpeechRanges: preservesExistingSpeechRanges,
            preservesExistingWaveform: shouldPreserveExistingWaveform,
            defersWaveformUntilPlayerReady: resolvedDefersWaveformUntilPlayerReady,
            startsPlaybackWhenReady: startsPlaybackWhenReady,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditingOnPlaybackStart,
            projectOpenTraceContext: projectOpenTraceContext
        )
        beginNLEMultisourceWaveformPlaceholder(
            reason: reason,
            clipCount: clips.count,
            preservesExistingWaveform: shouldPreserveExistingWaveform
        )
        let compositionWaveformRequestID = waveformRequestID
        logAutomation(
            "nle_multisource_composition_rebuild_started",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "generation": .int(generation),
                "clip_count": .int(clips.count),
                "target_frame": .int(targetFrame),
                "nle_seek_preview_eligible_source_count": .int(
                    seekPreviewResolution.eligibleSourceCount
                ),
                "nle_seek_preview_cached_source_count": .int(
                    seekPreviewResolution.cachedSourceCount
                ),
                "nle_seek_preview_cached_clip_count": .int(
                    seekPreviewResolution.cachedAssetsByClipID.count
                ),
                "nle_seek_preview_generation_request_count": .int(
                    seekPreviewResolution.generationRequests.count
                ),
                "nle_seek_preview_cache_miss_reasons": .string(
                    seekPreviewMissSummary
                ),
                "status": .string("started")
            ], context: projectOpenTraceContext)
        )
        let detachedBuildInput = NLEMultisourceDetachedBuildInput(
            clips: clips,
            fillerState: fillerState,
            transitions: playbackTransitions,
            transitionDetails: playbackTransitionDetails,
            runtimeAssets: runtimeAssets,
            playbackRuntimeAssets: playbackRuntimeAssets,
            runtimeSourceURLs: runtimeSourceURLs,
            seekPreviewAssetsByClipID:
                seekPreviewResolution.cachedAssetsByClipID,
            timelineFPS: timelineFPS,
            minimumTimelineFrames: minimumTimelineFrames,
            renderPlan: renderPlan
        )
        nleMultisourceCompositionTask = Task { [weak self] in
            do {
                // Keep every mutable-composition insertion and asset-track
                // load on an explicit detached executor. The outer task stays
                // MainActor-isolated for safe model ownership; cancellation is
                // forwarded to the detached builder.
                let detachedBuildTask = Task.detached(priority: .userInitiated) {
                    let compositionBuildStartedAt = ProcessInfo.processInfo.systemUptime
                    let compositionProduct = try await NLEMultisourceCompositionBuilder.buildProduct(
                        clips: detachedBuildInput.clips,
                        fillerClips: detachedBuildInput.fillerState.clips,
                        transitions: detachedBuildInput.transitions,
                        transitionDetails: detachedBuildInput.transitionDetails,
                        assetForClip: { clip in
                            if let asset = detachedBuildInput.runtimeAssets[clip.id] {
                                return asset
                            }
                            guard let sourceURL = clip.sourceURL else {
                                throw NLEMultisourceRuntimeAssetError.missingRuntimeAsset(clip.id)
                            }
                            return CameraProxyVideoAsset.make(
                                url: detachedBuildInput.runtimeSourceURLs[clip.id] ?? sourceURL
                            )
                        },
                        timelineFPS: detachedBuildInput.timelineFPS,
                        minimumTimelineFrames: detachedBuildInput.minimumTimelineFrames,
                        renderPlan: detachedBuildInput.renderPlan
                    )
                    let playbackProduct: NLEMultisourceCompositionBuildProduct?
                    if detachedBuildInput.seekPreviewAssetsByClipID.isEmpty,
                       detachedBuildInput.playbackRuntimeAssets == nil {
                        playbackProduct = nil
                    } else {
                        playbackProduct = try await
                            NLEMultisourceCompositionBuilder.buildProduct(
                                clips: detachedBuildInput.clips,
                                fillerClips: detachedBuildInput.fillerState.clips,
                                transitions: detachedBuildInput.transitions,
                                transitionDetails: detachedBuildInput.transitionDetails,
                                assetForClip: { clip in
                                    if let previewAsset = detachedBuildInput
                                        .seekPreviewAssetsByClipID[clip.id] {
                                        if let playbackAsset = detachedBuildInput
                                            .playbackRuntimeAssets?[clip.id] {
                                            return Self.nlePlaybackAsset(
                                                previewAsset: previewAsset,
                                                audioAsset: playbackAsset
                                            ) ?? playbackAsset
                                        }
                                        return previewAsset
                                    }
                                    if let asset = detachedBuildInput
                                        .playbackRuntimeAssets?[clip.id]
                                        ?? detachedBuildInput.runtimeAssets[clip.id] {
                                        return asset
                                    }
                                    guard let sourceURL = clip.sourceURL else {
                                        throw NLEMultisourceRuntimeAssetError
                                            .missingRuntimeAsset(clip.id)
                                    }
                                    return CameraProxyVideoAsset.make(
                                        url: detachedBuildInput
                                            .runtimeSourceURLs[clip.id]
                                            ?? sourceURL
                                    )
                                },
                                timelineFPS: detachedBuildInput.timelineFPS,
                                minimumTimelineFrames: detachedBuildInput.minimumTimelineFrames,
                                renderPlan: detachedBuildInput.renderPlan
                            )
                    }
                    let composition = compositionProduct.composition
                    let duration = try await composition.load(.duration)
                    let compositionVideoTracks = try await composition.loadTracks(withMediaType: .video)
                    let compositionVideoSegmentCount = compositionVideoTracks.reduce(0) { count, track in
                        count + track.segments.count
                    }
                    return NLEMultisourceDetachedBuildProduct(
                        composition: composition,
                        playbackComposition: playbackProduct?.composition,
                        videoComposition: compositionProduct.videoComposition,
                        playbackVideoComposition: playbackProduct?.videoComposition,
                        audioMix: compositionProduct.audioMix,
                        playbackAudioMix: playbackProduct?.audioMix,
                        duration: duration,
                        videoTrackCount: compositionVideoTracks.count,
                        videoSegmentCount: compositionVideoSegmentCount,
                        elapsedMilliseconds: nleMulticlipOperationElapsedMilliseconds(
                            since: compositionBuildStartedAt
                        )
                    )
                }
                let buildProduct = try await withTaskCancellationHandler {
                    try await detachedBuildTask.value
                } onCancel: {
                    detachedBuildTask.cancel()
                }
                let composition = buildProduct.composition
                let playbackComposition =
                    buildProduct.playbackComposition
                let playbackVideoComposition = buildProduct.playbackVideoComposition
                    ?? buildProduct.videoComposition
                let playbackAudioMix = buildProduct.playbackAudioMix
                    ?? buildProduct.audioMix
                let duration = buildProduct.duration
                let compositionVideoTrackCount = buildProduct.videoTrackCount
                let compositionVideoSegmentCount = buildProduct.videoSegmentCount
                let compositionBuildElapsedMS = buildProduct.elapsedMilliseconds
                await MainActor.run {
                    guard let self else { return }
                    guard self.nleMultisourceCompositionGeneration == generation else {
                        self.logAutomation(
                            "nle_multisource_composition_rebuild_stale",
                            fields: self.fieldsWithProjectOpenTrace([
                                "reason": .string(reason),
                                "generation": .int(generation),
                                "current_generation": .int(self.nleMultisourceCompositionGeneration),
                                "clip_count": .int(clips.count),
                                "status": .string("stale_result_ignored")
                            ], context: projectOpenTraceContext)
                        )
                        self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                        return
                    }
                    let request = self.nleMultisourceCompositionInFlightRequest?.generation == generation
                        ? self.nleMultisourceCompositionInFlightRequest
                        : nil
                    let completionReason = request?.reason ?? reason
                    let completionTargetFrame = request?.targetFrame ?? targetFrame
                    let completionStartsPlaybackWhenReady = request?.startsPlaybackWhenReady ?? startsPlaybackWhenReady
                    let completionPreservesExistingSpeechRanges =
                        request?.preservesExistingSpeechRanges ?? preservesExistingSpeechRanges
                    let completionPreservesExistingWaveform =
                        request?.preservesExistingWaveform ?? preservesExistingWaveform
                    let completionDefersWaveformUntilPlayerReady =
                        request?.defersWaveformUntilPlayerReady
                        ?? resolvedDefersWaveformUntilPlayerReady
                    let completionProjectOpenTraceContext =
                        request?.projectOpenTraceContext ?? projectOpenTraceContext
                    let mainActorApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    let playerApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    let playbackAsset: AVAsset =
                        playbackComposition ?? composition
                    let playbackUsesCache = !seekPreviewResolution.cachedAssetsByClipID.isEmpty
                    self.nleSeekOptimizedPreviewRuntimeState
                        .playbackUsesCache = playbackUsesCache
                    if playbackUsesCache {
                        self.logAutomation(
                            "nle_seek_preview_cache_hit",
                            fields: self.fieldsWithProjectOpenTrace([
                                "generation": .int(generation),
                                "cached_clip_count": .int(
                                    seekPreviewResolution
                                        .cachedAssetsByClipID.count
                                ),
                                "cached_source_count": .int(
                                    seekPreviewResolution.cachedSourceCount
                                ),
                                "status": .string("reused")
                            ], context: completionProjectOpenTraceContext)
                        )
                    } else {
                        self.logAutomation(
                            "nle_seek_preview_cache_miss",
                            fields: self.fieldsWithProjectOpenTrace([
                                "generation": .int(generation),
                                "eligible_source_count": .int(
                                    seekPreviewResolution
                                        .eligibleSourceCount
                                ),
                                "cache_miss_reasons": .string(
                                    seekPreviewMissSummary
                                ),
                                "status": .string(
                                    seekPreviewResolution
                                        .eligibleSourceCount == 0
                                        ? "unsupported_source_geometry"
                                        : "generation_scheduled"
                                )
                            ], context: completionProjectOpenTraceContext)
                        )
                    }
                    self.prepareLoadedMediaPlayer(
                        for: playbackAsset,
                        videoComposition: playbackVideoComposition,
                        audioMix: playbackAudioMix
                    )
                    if self.nleClipTrimPreviewPendingCompositionGeneration
                            == generation,
                       let previewPlayer = self.nleClipTrimPreviewPlayer,
                       self.player !== previewPlayer {
                        // The controller owns the newly prepared composition
                        // player, but the visible player remains the exact
                        // source preview until that composition finishes its
                        // target-frame seek. This prevents a stale/blank frame
                        // from flashing during the decoder handoff.
                        self.nleClipTrimPreviewPendingCompositionPlayer =
                            self.player
                        self.player = previewPlayer
                    }
                    let playerApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: playerApplyStartedAt
                    )
                    let waveformCacheKey = compositionCacheKey
                    let exportDisplayName = self.nleMultisourceExportDisplayName(clipCount: clips.count)
                    let exportSourceID = Self.nleMultisourceExportSourceID(
                        clips: clips,
                        generation: generation
                    )
                    self.loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
                        exportSource: .runtimeAsset(
                            BurnedSubtitleVideoExportRuntimeAsset(
                                sourceID: exportSourceID,
                                displayName: exportDisplayName,
                                asset: composition,
                                videoComposition: buildProduct.videoComposition,
                                audioMix: buildProduct.audioMix,
                                qualitySourceAssets: clips.compactMap { clip in
                                    if let runtimeAsset = detachedBuildInput.runtimeAssets[clip.id] {
                                        return runtimeAsset
                                    }
                                    guard let sourceURL = detachedBuildInput.runtimeSourceURLs[clip.id]
                                        ?? clip.sourceURL else {
                                        return nil
                                    }
                                    return CameraProxyVideoAsset.make(url: sourceURL)
                                }
                            )
                        ),
                        waveformSourceID: "nle_multisource_composition",
                        waveformCacheKey: waveformCacheKey
                    )
                    if !seekPreviewResolution.generationRequests.isEmpty {
                        self.scheduleNLESeekOptimizedPreviewGeneration(
                            requests:
                                seekPreviewResolution.generationRequests,
                            generation: generation
                        )
                    }
                    // Record exactly which clip list the waveform about to be
                    // produced describes, so promoting it back into source
                    // ("producer") domain never has to infer the topology.
                    self.captureNLEWaveformSourcePromotionContext(
                        cacheKey: waveformCacheKey,
                        clips: clips,
                        timelineFPS: timelineFPS
                    )
                    if self.videoState.totalFrames <= 0, self.nleTimelineTotalFrames > 0 {
                        self.refreshNLETimelinePresentation(
                            focusFrame: completionTargetFrame,
                            sourceName: exportDisplayName,
                            resolution: clips.first?.sourceSize ?? self.videoState.resolution,
                            details: self.videoState.details,
                            sourceTimecode: self.videoState.sourceTimecode
                        )
                    }
                    let completionTotalFrames = max(self.videoState.totalFrames, self.nleTimelineTotalFrames)
                    let effectiveCompletionFrame = completionStartsPlaybackWhenReady
                        ? self.videoState.currentFrame
                        : completionTargetFrame
                    let clampedFrame = FrameClockSync.clampedFrame(
                        effectiveCompletionFrame,
                        totalFrames: completionTotalFrames
                    )
                    let seekStartedAt = ProcessInfo.processInfo.systemUptime
                    self.seek(
                        toFrame: clampedFrame,
                        exact: true,
                        clearsSelection: false,
                        seekSettleReason: "nle_composition_apply",
                        completionHandler: { [weak self] completed in
                            Task { @MainActor in
                                guard let self,
                                      self.nleMultisourceCompositionGeneration
                                        == generation else {
                                    return
                                }
                                self.settleNLEClipTrimLivePreviewIfNeeded(
                                    compositionGeneration: generation,
                                    seekCompleted: completed
                                )
                            }
                        }
                    )
                    let seekElapsedMS = nleMulticlipOperationElapsedMilliseconds(since: seekStartedAt)
                    let waveformReloadStartedAt = ProcessInfo.processInfo.systemUptime
                    if completionDefersWaveformUntilPlayerReady {
                        self.scheduleNLEMultisourceWaveformReloadAfterPlayerReady(
                            reason: completionReason,
                            cacheKey: waveformCacheKey,
                            asset: composition,
                            preservesExistingSpeechRanges: completionPreservesExistingSpeechRanges,
                            preservesExistingWaveform: completionPreservesExistingWaveform,
                            generation: generation,
                            projectOpenTraceContext: completionProjectOpenTraceContext
                        )
                    } else {
                        self.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
                            reason: completionReason,
                            cacheKey: waveformCacheKey,
                            assetOverride: composition,
                            preservesExistingSpeechRanges: completionPreservesExistingSpeechRanges,
                            preservesExistingWaveform: completionPreservesExistingWaveform
                        )
                    }
                    let waveformReloadScheduleElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: waveformReloadStartedAt
                    )
                    if completionStartsPlaybackWhenReady, self.player != nil {
                        self.startPlaybackAfterNLEMultisourceRebuild(
                            preservingSelectionForEditing: self.pendingNLEMultisourcePlaybackPreservesSelection
                        )
                    }
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                    let mainActorApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: mainActorApplyStartedAt
                    )
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_completed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(completionReason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "timeline_track_count": .int(timelineTrackCount),
                            "composition_video_track_count": .int(compositionVideoTrackCount),
                            "composition_video_segment_count": .int(compositionVideoSegmentCount),
                            "target_frame": .int(clampedFrame),
                            "duration_sec": .double(
                                FrameTimeQuantizer.seconds(from: duration)
                            ),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_build_elapsed_ms": .int(compositionBuildElapsedMS),
                            "main_actor_apply_elapsed_ms": .int(mainActorApplyElapsedMS),
                            "player_apply_elapsed_ms": .int(playerApplyElapsedMS),
                            "seek_apply_elapsed_ms": .int(seekElapsedMS),
                            "waveform_reload_schedule_elapsed_ms": .int(waveformReloadScheduleElapsedMS),
                            "is_player_ready": .bool(self.player != nil),
                            "item_status": .string(Self.nlePlayerItemStatus(self.player?.currentItem?.status)),
                            "starts_playback_when_ready": .bool(completionStartsPlaybackWhenReady),
                            "waveform_reload_deferred": .bool(
                                completionDefersWaveformUntilPlayerReady
                            ),
                            "nle_seek_preview_playback_active": .bool(
                                playbackUsesCache
                            ),
                            "nle_seek_preview_eligible_source_count": .int(
                                seekPreviewResolution.eligibleSourceCount
                            ),
                            "nle_seek_preview_cached_source_count": .int(
                                seekPreviewResolution.cachedSourceCount
                            ),
                            "nle_seek_preview_cached_clip_count": .int(
                                seekPreviewResolution
                                    .cachedAssetsByClipID.count
                            ),
                            "nle_seek_preview_generation_request_count": .int(
                                seekPreviewResolution
                                    .generationRequests.count
                            ),
                            "nle_seek_preview_cache_miss_reasons": .string(
                                seekPreviewMissSummary
                            ),
                            "status": .string("ok")
                        ], context: completionProjectOpenTraceContext)
                    )
                    self.logNLEMultisourcePlayerReadyWhenAvailable(
                        generation: generation,
                        reason: completionReason,
                        clipCount: clips.count,
                        targetFrame: clampedFrame,
                        projectOpenTraceContext: completionProjectOpenTraceContext
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self,
                          self.nleMultisourceCompositionGeneration == generation else {
                        return
                    }
                    let failure = error as NSError
                    let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError
                    let wasCancelled = Task.isCancelled || error is CancellationError
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_failed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "error": .string(error.localizedDescription),
                            "error_domain": .string(failure.domain),
                            "error_code": .int(failure.code),
                            "underlying_error_domain": .string(underlying?.domain ?? ""),
                            "underlying_error_code": .int(underlying?.code ?? 0),
                            "status": .string(wasCancelled ? "cancelled" : "error")
                        ], context: projectOpenTraceContext)
                    )
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                    self.nleSeekOptimizedPreviewRuntimeState
                        .generationStatus = "rebuild_failed"
                    // A failed composition never starts its waveform decoder.
                    // Publish a terminal result for only the placeholder this
                    // generation owns so queue preparation cannot wait forever.
                    if self.waveformRequestID == compositionWaveformRequestID,
                       self.waveformLoadState == .loading(requestID: compositionWaveformRequestID) {
                        self.waveformLoadState = wasCancelled
                            ? .cancelled(requestID: compositionWaveformRequestID)
                            : .failed(requestID: compositionWaveformRequestID, message: error.localizedDescription)
                    }
                    self.failNLEClipTrimLivePreviewIfNeeded(
                        compositionGeneration: generation
                    )
                }
            }
        }
    }
}

private enum NLEMultisourceRuntimeAssetError: Error {
    case missingRuntimeAsset(String)
}
