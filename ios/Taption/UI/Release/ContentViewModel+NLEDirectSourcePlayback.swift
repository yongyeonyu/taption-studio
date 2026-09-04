import AVFoundation
import Foundation

extension ContentViewModel {
    /// rev430 atomic B — existing pure-split project-open direct-source fast path.
    ///
    /// A saved same-source clip-split project (e.g. one video cut into hundreds of
    /// pieces) restores N clips that form a strict pure single-loaded-source full-length
    /// identity: atomic A's `nleTimelineOutputMatchesSingleLoadedSource` (one video
    /// track, one canonical file source, one shared non-empty `sourceInstanceID`,
    /// uniform fps, gapless in-order cover of the whole source). When the actually
    /// loaded playback selection (`selectedVideoURL`) is that same on-disk file, the
    /// direct file player already emits byte-for-byte the timeline output, so the open
    /// prepares that ORIGINAL file player once instead of building the N-segment
    /// AVComposition — no `scheduleNLEMultisourcePlayerRebuild`, no
    /// `nle_multisource_composition_rebuild_*`. The per-clip model/indexes are restored
    /// unchanged by the caller; only the media route changes.
    ///
    /// Fail closed: returns `false` (caller keeps the composition rebuild) for any
    /// trim/reorder/gap/overlap/multi-source/different-`sourceInstanceID` timeline, or a
    /// loaded-source mismatch — a missing/moved file (`selectedVideoURL` nil, different,
    /// or not on disk) or a Photos-library project (no synchronous file player). The
    /// loaded-source match is an EXTRA guard beyond the clip-only classifier so a project
    /// whose clips describe source X but whose loaded player is source Y (or no file)
    /// never plays or exports the wrong media through the direct route.
    @discardableResult
    func prepareDirectSingleLoadedSourcePlayerForProjectOpen(
        clips: [AISSProjectMappedClip]
    ) -> Bool {
        guard nleClipTransitions.isEmpty, timelineFillerState.isEmpty else {
            return false
        }
        guard Self.nleTimelineOutputMatchesSingleLoadedSource(clips: clips) else {
            return false
        }
        guard let loadedURL = selectedVideoURL,
              loadedURL.isFileURL,
              let firstVideoClip = clips.first(where: {
                  Self.isNLEVideoRuntimeClip($0) && $0.timelineEndFrame > $0.timelineStartFrame
              }),
              let clipSourceURL = firstVideoClip.sourceURL,
              Self.nleRuntimeSourceKey(for: loadedURL) == Self.nleRuntimeSourceKey(for: clipSourceURL),
              let resolvedURL = resolvedFileBackedRuntimeURL(for: firstVideoClip) else {
            return false
        }

        // Invalidate any prior / in-flight composition so a late completion can never
        // overwrite the direct player, and drop any composition export/waveform override
        // so burned export uses the ORIGINAL source (no stale override on repeated
        // reopen). `reconcileNLERuntimeAssets` already recorded this source's runtime
        // lease + security scope before this call, so the retained lease stays valid.
        nleMultisourceCompositionGeneration += 1
        nleMultisourceCompositionTask?.cancel()
        nleMultisourceCompositionTask = nil
        nleMultisourceCompositionInFlightRequest = nil
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
        loadedMediaRuntimeOverrides = nil

        // Ask AVFoundation to load the long-file properties asynchronously before
        // creating AVPlayerItem on the main actor. This preserves actor safety and
        // prevents project restore from synchronously probing the source file.
        let originalSourceAsset = nleRuntimeAssetByClipID[firstVideoClip.id]
            ?? Self.previewAsset(for: resolvedURL)
        let sourceAsset = loadedAISSProjectURL == nil
            ? originalSourceAsset
            : audioEnhancementPlaybackAsset(
                for: resolvedURL,
                fallbackAsset: originalSourceAsset
            )
        let generation = nleMultisourceCompositionGeneration
        let targetFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        directProjectOpenPlayerPreparationTask?.cancel()
        directProjectOpenPlayerPreparationTask = Task { [weak self] in
            var preloadStatus = "ready"
            do {
                _ = try await sourceAsset.load(.isPlayable)
                _ = try await sourceAsset.load(.duration)
            } catch is CancellationError {
                return
            } catch {
                // Keep playback available if metadata preloading fails; the normal
                // AVPlayerItem path can still recover and report its own diagnostics.
                preloadStatus = "fallback_after_preload_error"
            }
            guard !Task.isCancelled, let self,
                  self.nleMultisourceCompositionGeneration == generation else { return }
            self.prepareLoadedMediaPlayer(for: sourceAsset)
            self.seek(toFrame: targetFrame, exact: true, clearsSelection: false)
            self.logAutomation(
                "nle_project_open_media_route",
                fields: self.fieldsWithProjectOpenTrace([
                    "route": .string("direct_source_identity"),
                    "clip_count": .int(clips.count),
                    "composition_generation": .int(generation),
                    "player_present": .bool(self.player != nil),
                    "preload_status": .string(preloadStatus),
                    "player_prepare_elapsed_ms": .double(
                        Double(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
                    ),
                    "status": .string("direct_source_ready")
                ], context: self.currentProjectOpenTraceContext())
            )
        }

        // Load waveform peaks from the same source selected for playback. A
        // validated persisted enhancement uses its composed asset; otherwise the
        // original file path is used. Restored speech ranges (VAD) are left
        // untouched — only the peaks surface is reset.
        reloadDirectSingleLoadedSourceWaveformPeaks(
            from: resolvedURL,
            asset: sourceAsset
        )

        logAutomation(
            "nle_project_open_media_route",
            fields: fieldsWithProjectOpenTrace([
                "route": .string("direct_source_identity"),
                "clip_count": .int(clips.count),
                "composition_rebuild_requested": .bool(false),
                "nle_multisource_composition_rebuild_requested": .int(0),
                "nle_multisource_composition_rebuild_completed": .int(0),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "single_loaded_source_identity": .bool(true),
                "player_present": .bool(player != nil),
                "player_asset_identity_digest": .string(
                    Self.nleWaveformCacheKeyDigest(Self.nleRuntimeSourceKey(for: resolvedURL))
                ),
                "status": .string("player_preparation_scheduled")
            ], context: currentProjectOpenTraceContext())
        )
        return true
    }

    /// Peaks-only waveform (re)load for the pure single-source direct-open route.
    /// Mirrors the composition reload's peaks reset but keeps the restored
    /// `waveformSpeechRanges` (VAD) untouched — only the peaks surface is reset — and
    /// decodes from the direct file unless a validated enhanced selection is active.
    private func reloadDirectSingleLoadedSourceWaveformPeaks(
        from url: URL,
        asset: AVAsset
    ) {
        cancelWaveformLoad(resetState: false)
        let waveformRequestID = UUID()
        self.waveformRequestID = waveformRequestID
        waveformProgressApplicationState.reset(for: waveformRequestID)
        waveformPartialReadyUptime = nil
        waveformPresentationStore.replace(
            peaks: [],
            cache: .empty,
            loadState: .loading(requestID: waveformRequestID)
        )
        if audioEnhancementSessionOwner.featureCoordinator.state.isEnabled {
            scheduleWaveformLoad(
                from: asset,
                sourceID: url.lastPathComponent,
                cacheKey: audioEnhancementRecognitionCacheKey(
                    for: "waveform|\(url.standardizedFileURL.path)"
                ),
                requestID: waveformRequestID
            )
        } else {
            scheduleWaveformLoad(from: url, requestID: waveformRequestID)
        }
    }
}
