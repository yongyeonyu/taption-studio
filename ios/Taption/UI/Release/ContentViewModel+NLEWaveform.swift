import Foundation
import AVFoundation

extension ContentViewModel {
        func beginNLEMultisourceWaveformPlaceholder(
            reason: String,
            clipCount: Int,
            preservesExistingWaveform: Bool = false
        ) {
            cancelWaveformLoad(resetState: false)
            if preservesExistingWaveform,
               !waveformPresentationStore.state.peaks.isEmpty,
               case .loaded = waveformPresentationStore.state.loadState {
                logAutomation(
                    "nle_multisource_waveform_placeholder_skipped",
                    fields: [
                        "reason": .string(reason),
                        "clip_count": .int(clipCount),
                        "peak_count": .int(waveformPresentationStore.state.peaks.count),
                        "status": .string("reused_existing_peaks")
                    ]
                )
                return
            }
            let requestID = UUID()
            waveformRequestID = requestID
            waveformProgressApplicationState.reset(for: requestID)
            waveformPartialReadyUptime = nil
            waveformPresentationStore.replace(
                peaks: [],
                cache: .empty,
                loadState: .loading(requestID: requestID)
            )
            resetWaveformSpeechRegionDisplayProgress()
            logAutomation(
                "nle_multisource_waveform_placeholder_started",
                fields: [
                    "reason": .string(reason),
                    "clip_count": .int(clipCount),
                    "waveform_request_id": .string(requestID.uuidString),
                    "timeline_total_frames": .int(max(videoState.totalFrames, nleTimelineTotalFrames)),
                    "status": .string("fallback_visible")
                ]
            )
        }

        /// A restored multi-clip project first prepares the exact composition
        /// used for playback. Keep its full-media waveform decode behind the
        /// player-ready and interaction gates so the compact subtitle/clip
        /// indexes already resident in memory own the first drag.
        func scheduleNLEMultisourceWaveformReloadAfterPlayerReady(
            reason: String,
            cacheKey: String?,
            asset: AVAsset,
            preservesExistingSpeechRanges: Bool,
            preservesExistingWaveform: Bool,
            generation: Int,
            projectOpenTraceContext: ProjectOpenTraceContext?
        ) {
            deferredWaveformStartTask?.cancel()
            let placeholderRequestID = waveformRequestID
            let playerItem = player?.currentItem
            // D-4: one monotonic base for every logged duration. This gate read
            // the DispatchTime uptime-nanosecond API, which is the same mach
            // clock but a different base in the code, and it shipped no start
            // sample — so its wait could not be lined up against the
            // `started_at_ms` records around it.
            let gateStartedAt = DiagnosticsClock.now()
            logAutomation(
                "nle_multisource_waveform_reload_deferred",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "waveform_request_id": .string(placeholderRequestID.uuidString),
                    "cache_key": .string(cacheKey ?? ""),
                    "task_priority": .string("utility"),
                    "started_at_ms": .double(DiagnosticsClock.startedAtMilliseconds(gateStartedAt)),
                    "status": .string("waiting_for_player_ready_and_interaction_idle")
                ], context: projectOpenTraceContext)
            )

            deferredWaveformStartTask = Task { @MainActor [weak self, weak playerItem] in
                guard let self else { return }
                var releaseReason: String?
                while !Task.isCancelled,
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation {
                    let status: ProjectOpenWaveformGateStatus
                    if let playerItem {
                        switch playerItem.status {
                        case .readyToPlay:
                            status = .playerReady
                        case .failed:
                            status = .playerFailed
                        case .unknown:
                            status = .waitingForPlayer
                        @unknown default:
                            status = .waitingForPlayer
                        }
                    } else {
                        status = .playerUnavailable
                    }
                    let elapsed = DiagnosticsClock.elapsedNanoseconds(since: gateStartedAt)
                    if let reason = ProjectOpenWaveformGatePolicy.releaseReason(
                        status: status,
                        elapsedNanoseconds: elapsed
                    ) {
                        releaseReason = reason
                        break
                    }
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.pollIntervalNanoseconds
                    )
                }
                guard !Task.isCancelled,
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation,
                      let releaseReason else {
                    return
                }
                if releaseReason == "player_ready" {
                    try? await Task.sleep(
                        nanoseconds: ProjectOpenWaveformGatePolicy.postPlayerReadySettleNanoseconds
                    )
                }
                await BackgroundAnalysisInteractionGate.shared
                    .waitUntilInteractionHasBeenIdle(
                        forNanoseconds:
                            ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                    )
                guard !Task.isCancelled,
                      self.waveformRequestID == placeholderRequestID,
                      self.nleMultisourceCompositionGeneration == generation,
                      self.player?.currentItem === playerItem else {
                    return
                }

                let elapsedMS = DiagnosticsClock.elapsedMillisecondsInt(since: gateStartedAt)
                self.logAutomation(
                    "nle_multisource_waveform_background_gate_released",
                    fields: self.fieldsWithProjectOpenTrace([
                        "reason": .string(reason),
                        "generation": .int(generation),
                        "release_reason": .string(releaseReason),
                        "started_at_ms": .double(
                            DiagnosticsClock.startedAtMilliseconds(gateStartedAt)
                        ),
                        "wait_elapsed_ms": .int(elapsedMS),
                        "interaction_active": .bool(
                            BackgroundAnalysisInteractionGate.shared.isInteractionActive
                        ),
                        "status": .string("project_cache_restore_or_extraction_start")
                    ], context: projectOpenTraceContext)
                )

                // The exact project cache can contain more than 160k peaks.
                // Reading, hashing, decoding and building its multi-resolution
                // render cache used to happen synchronously during project open,
                // blocking UIKit before the owner's first drag. Do every costly
                // step on a detached utility executor, then re-check interaction
                // idleness and request identity before the sub-millisecond apply.
                if let projectURL = self.loadedAISSProjectURL,
                   let cacheKey,
                   !cacheKey.isEmpty {
                    let sourceID = self.loadedMediaRuntimeOverrides?.waveformSourceID
                        ?? "nle_multisource_composition"
                    let durationHint = self.videoState.duration > 0
                        ? self.videoState.duration
                        : nil
                    let fps = self.videoState.fps
                    self.logAutomation(
                        "project_waveform_peak_asset_restore_started",
                        fields: self.fieldsWithProjectOpenTrace([
                            "project": .string(projectURL.lastPathComponent),
                            "filename": .string(sourceID),
                            "fingerprint_digest": .string(
                                AISSProjectWaveformPeakAssetStore.fingerprintDigest(cacheKey)
                            ),
                            "fingerprint_length": .int(cacheKey.count),
                            "task_priority": .string("utility"),
                            "status": .string("background_prepare")
                        ], context: projectOpenTraceContext)
                    )
                    let preparation = await Self.prepareProjectBundledWaveformRestore(
                        projectURL: projectURL,
                        fingerprint: cacheKey,
                        sourceID: sourceID,
                        requestID: placeholderRequestID,
                        durationHint: durationHint,
                        fps: fps
                    )
                    await BackgroundAnalysisInteractionGate.shared
                        .waitUntilInteractionHasBeenIdle(
                            forNanoseconds:
                                ProjectOpenWaveformGatePolicy.interactionIdleSettleNanoseconds
                        )
                    guard !Task.isCancelled,
                          self.waveformRequestID == placeholderRequestID,
                          self.nleMultisourceCompositionGeneration == generation,
                          self.player?.currentItem === playerItem,
                          self.loadedAISSProjectURL?.standardizedFileURL
                            == projectURL.standardizedFileURL,
                          self.loadedMediaRuntimeOverrides?.waveformCacheKey == cacheKey else {
                        return
                    }

                    let commonFields: [String: AutomationLogValue] = [
                        "project": .string(projectURL.lastPathComponent),
                        "filename": .string(sourceID),
                        "fingerprint_digest": .string(
                            AISSProjectWaveformPeakAssetStore.fingerprintDigest(cacheKey)
                        ),
                        "fingerprint_length": .int(cacheKey.count)
                    ]
                    switch preparation {
                    case .restored(
                        let result,
                        let peakCount,
                        let restoreElapsedMilliseconds
                    ):
                        let applyStartedAt = ProcessInfo.processInfo.systemUptime
                        self.applyWaveformLoadResult(result, filename: sourceID)
                        // Timeline presentation can complete immediately. The
                        // producer assets are only needed by a later trim, so
                        // hydrate them without extending project-open latency.
                        self.scheduleProjectBundledSourceWaveformPeakRestore(
                            projectURL: projectURL
                        )
                        let applyElapsedMilliseconds = Int(
                            max(
                                0,
                                ProcessInfo.processInfo.systemUptime - applyStartedAt
                            ) * 1_000
                        )
                        self.deferredWaveformStartTask = nil
                        self.logAutomation(
                            "project_waveform_peak_asset_restored",
                            fields: self.fieldsWithProjectOpenTrace(
                                commonFields.merging([
                                    "peak_count": .int(peakCount),
                                    "restore_background_elapsed_ms":
                                        .int(restoreElapsedMilliseconds),
                                    "main_actor_apply_elapsed_ms":
                                        .int(applyElapsedMilliseconds),
                                    "extraction_scheduled": .bool(false),
                                    "status": .string("ok")
                                ]) { _, new in new },
                                context: projectOpenTraceContext
                            )
                        )
                        return
                    case .miss(let reason, let restoreElapsedMilliseconds):
                        if reason == "cancelled" {
                            return
                        }
                        // A missing/stale timeline asset can still be assembled
                        // entirely from the project's full-source peak assets.
                        // The old fire-and-forget restore raced the extraction
                        // fallback: source hydration finished seconds later,
                        // after a redundant 24 s composition decode had already
                        // started. Await detached I/O here, then let the normal
                        // reload path try its in-memory derived assembly first.
                        await self.restoreProjectBundledSourceWaveformPeaksIfAvailable(
                            projectURL: projectURL
                        )
                        guard !Task.isCancelled,
                              self.waveformRequestID == placeholderRequestID,
                              self.nleMultisourceCompositionGeneration == generation,
                              self.player?.currentItem === playerItem,
                              self.loadedAISSProjectURL?.standardizedFileURL
                                == projectURL.standardizedFileURL,
                              self.loadedMediaRuntimeOverrides?.waveformCacheKey
                                == cacheKey else {
                            return
                        }
                        if reason != "manifest_missing" {
                            self.logAutomation(
                                "project_waveform_peak_asset_fallback",
                                fields: self.fieldsWithProjectOpenTrace(
                                    commonFields.merging([
                                        "reason": .string(reason),
                                        "restore_background_elapsed_ms":
                                            .int(restoreElapsedMilliseconds),
                                        "status": .string(
                                            "source_restore_then_derived_assembly"
                                        )
                                    ]) { _, new in new },
                                    context: projectOpenTraceContext
                                )
                            )
                        }
                    }
                }

                self.deferredWaveformStartTask = nil
                self.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
                    reason: reason,
                    cacheKey: cacheKey,
                    assetOverride: asset,
                    preservesExistingSpeechRanges: preservesExistingSpeechRanges,
                    preservesExistingWaveform: preservesExistingWaveform
                )
            }
        }

        func reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: String,
            cacheKey: String?,
            assetOverride: AVAsset? = nil,
            preservesExistingSpeechRanges: Bool = false,
            preservesExistingWaveform: Bool = false,
            allowsFullSourceRecovery: Bool = true
        ) {
            guard let runtimeOverrides = loadedMediaRuntimeOverrides,
                  runtimeOverrides.prefersPlayerAssetWaveformReload,
                  let asset = assetOverride ?? player?.currentItem?.asset,
                  let sourceID = runtimeOverrides.waveformSourceID else {
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("missing_player_asset_or_runtime_override")
                    ]
                )
                return
            }

            // Same-source edits (clip split) do NOT change the audio at any timeline
            // position — the timeline duration and every sample stay byte-identical,
            // only a cut point is inserted. When peaks are already resident we reuse
            // them instead of dropping to `[]` and re-decoding the full asset (~11.5s
            // on a 28-min clip). Only splitNLEClip passes preservesExistingWaveform;
            // any topology change that alters audio (trim/ripple/reorder/multi-source
            // append) leaves it false and forces the full reload below.
            if preservesExistingWaveform,
               !waveformPresentationStore.state.peaks.isEmpty,
               case .loaded = waveformPresentationStore.state.loadState {
                // `loadedMediaRuntimeOverrides.waveformCacheKey` was already set to
                // the new composition key by the rebuild completion before this call,
                // so the resident peaks are correctly re-keyed — we just keep them.
                logAutomation(
                    "nle_multisource_waveform_reload_skipped",
                    fields: [
                        "reason": .string(reason),
                        "status": .string("reused_existing_peaks"),
                        "source_id": .string(sourceID),
                        "cache_key": .string(cacheKey ?? ""),
                        "peak_count": .int(waveformPresentationStore.state.peaks.count)
                    ]
                )
                return
            }

            // Producer model: peaks belong to the source, the timeline only
            // holds in/out. Before paying for another full composition decode,
            // try to re-slice the resident source peaks. Pure array work — the
            // trim that used to cost ~33 s becomes a few milliseconds.
            if applyDerivedNLEWaveformFromSourcePeaksIfPossible(
                reason: reason,
                cacheKey: cacheKey,
                sourceID: sourceID,
                preservesExistingSpeechRanges: preservesExistingSpeechRanges
            ) {
                return
            }

            // A coverage-shaped assembly failure (an extend into source media
            // the producer store has never observed) is served by filling the
            // producer — bundle restore or ONE whole-source decode — instead of
            // re-decoding the composition on every such edit. Non-coverage
            // failures return false here and keep the extraction below.
            if allowsFullSourceRecovery,
               attemptNLEFullSourceWaveformRecovery(
                   reason: reason,
                   cacheKey: cacheKey,
                   sourceID: sourceID,
                   preservesExistingSpeechRanges: preservesExistingSpeechRanges
               ) {
                return
            }

            let preservedSpeechRanges = waveformSpeechRanges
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
            let speechRegionRequestID: UUID? = nil
            if preservesExistingSpeechRanges {
                waveformSpeechRanges = preservedSpeechRanges
                waveformSpeechRegionLoadState = preservedSpeechRanges.isEmpty
                    ? .idle
                    : .loaded(
                        requestID: UUID(),
                        rangeCount: preservedSpeechRanges.count,
                        detectorLabel: "Reused VAD"
                    )
            } else {
                waveformSpeechRanges = []
                waveformSpeechRegionLoadState = speechRegionRequestID.map { .loading(requestID: $0, progress: 0.0) } ?? .idle
            }
            resetWaveformSpeechRegionDisplayProgress()

            logAutomation(
                "nle_multisource_waveform_reload_requested",
                fields: [
                    "reason": .string(reason),
                    "waveform_request_id": .string(waveformRequestID.uuidString),
                    "speech_region_request_id": .string(speechRegionRequestID?.uuidString ?? ""),
                    "source_id": .string(sourceID),
                    "cache_key": .string(cacheKey ?? ""),
                    "cache_key_length": .int(cacheKey?.count ?? 0),
                    "vad_enabled": .bool(speechRegionRequestID != nil),
                    "vad_reused": .bool(preservesExistingSpeechRanges),
                    "speech_range_count": .int(waveformSpeechRanges.count),
                    "load_mode": .string(
                        preservesExistingSpeechRanges
                            ? "waveform_only_preserving_speech_region"
                            : (speechRegionRequestID == nil ? "waveform_only" : "combined_waveform_speech_region")
                    ),
                    "status": .string("starting_on_composition")
                ]
            )
            if let speechRegionRequestID {
                waveformSpeechRegionLoadState = .loading(requestID: speechRegionRequestID, progress: 0.0)
                beginWaveformSpeechRegionDisplayProgress(requestID: speechRegionRequestID)
                scheduleDeferredWaveformStart(requestID: waveformRequestID) { [weak self] in
                    self?.startCombinedWaveformSpeechRegionLoad(
                        from: asset,
                        sourceID: sourceID,
                        cacheKey: cacheKey,
                        waveformRequestID: waveformRequestID,
                        speechRegionRequestID: speechRegionRequestID
                    )
                }
            } else {
                scheduleWaveformLoad(
                    from: asset,
                    sourceID: sourceID,
                    cacheKey: cacheKey,
                    requestID: waveformRequestID
                )
            }
        }
}
