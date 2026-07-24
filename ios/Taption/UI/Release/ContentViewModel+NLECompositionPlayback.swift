import AVFoundation
import Foundation

extension ContentViewModel {
    @discardableResult
    func scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded(
        preservingSelectionForEditing: Bool
    ) -> Bool {
        guard player == nil,
              nleTimelineClips.count > 1,
              max(videoState.totalFrames, nleTimelineTotalFrames) > 0 else {
            return false
        }
        if let pendingGeneration = pendingNLEMultisourcePlaybackGeneration,
           pendingGeneration == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            pendingNLEMultisourcePlaybackPreservesSelection =
                pendingNLEMultisourcePlaybackPreservesSelection || preservingSelectionForEditing
            logAutomation(
                "nle_multisource_composition_rebuild_playback_request_reused",
                fields: [
                    "reason": .string("playback_toggle_missing_player"),
                    "generation": .int(pendingGeneration),
                    "clip_count": .int(nleTimelineClips.count),
                    "preserves_selection": .bool(pendingNLEMultisourcePlaybackPreservesSelection),
                    "status": .string("pending")
                ]
            )
            return true
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "playback_toggle_missing_player",
            focusFrame: videoState.currentFrame,
            startsPlaybackWhenReady: true,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditing
        )
        return true
    }

    func logNLEMultisourcePlayerReadyWhenAvailable(
        generation: Int,
        reason: String,
        clipCount: Int,
        targetFrame: Int,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) {
        guard let item = player?.currentItem else { return }

        func logReadiness(itemStatus: String, attempt: Int, status: String) {
            logAutomation(
                "nle_multisource_player_ready",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(player?.timeControlStatus)),
                    "reason_for_waiting": .string(player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(attempt),
                    "status": .string(status)
                ], context: projectOpenTraceContext)
            )
        }

        let initialStatus = Self.nlePlayerItemStatus(item.status)
        if initialStatus != "unknown" {
            logReadiness(
                itemStatus: initialStatus,
                attempt: 0,
                status: initialStatus == "ready_to_play" ? "ready" : "not_ready"
            )
            return
        }

        Task { @MainActor [weak self, weak item] in
            for attempt in 1...10 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self,
                      let item,
                      self.nleMultisourceCompositionGeneration == generation,
                      self.player?.currentItem === item else {
                    return
                }
                let itemStatus = Self.nlePlayerItemStatus(item.status)
                if itemStatus != "unknown" {
                    self.logAutomation(
                        "nle_multisource_player_ready",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clipCount),
                            "target_frame": .int(targetFrame),
                            "is_player_ready": .bool(self.player != nil),
                            "player_ready": .bool(itemStatus == "ready_to_play"),
                            "item_status": .string(itemStatus),
                            "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                            "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                            "ready_probe_attempt": .int(attempt),
                            "status": .string(itemStatus == "ready_to_play" ? "ready" : "not_ready")
                        ], context: projectOpenTraceContext)
                    )
                    return
                }
            }

            guard let self,
                  let item,
                  self.nleMultisourceCompositionGeneration == generation,
                  self.player?.currentItem === item else {
                return
            }
            let itemStatus = Self.nlePlayerItemStatus(item.status)
            self.logAutomation(
                "nle_multisource_player_ready",
                fields: self.fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(self.player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                    "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(10),
                    "status": .string("timeout")
                ], context: projectOpenTraceContext)
            )
        }
    }

    func isNLEMultisourceCompositionReady(cacheKey: String) -> Bool {
        guard player != nil,
              loadedMediaRuntimeOverrides?.waveformSourceID == "nle_multisource_composition",
              loadedMediaRuntimeOverrides?.waveformCacheKey == cacheKey,
              case .runtimeAsset = loadedMediaRuntimeOverrides?.exportSource else {
            return false
        }
        return true
    }

    func clearPendingNLEMultisourcePlaybackRequest(generation: Int) {
        guard pendingNLEMultisourcePlaybackGeneration == generation else { return }
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
    }

    func clearNLEMultisourceCompositionInFlightRequest(generation: Int) {
        guard nleMultisourceCompositionInFlightRequest?.generation == generation else { return }
        nleMultisourceCompositionInFlightRequest = nil
    }

    func startPlaybackAfterNLEMultisourceRebuild(preservingSelectionForEditing: Bool) {
        guard player != nil, !isPlaying else { return }
        let selectedBeforeToggle = selectedSubtitleID
        let scrubPreviewWasActive = activeTimelineScrubPreviewFrame != nil
        activeTimelineScrubPreviewFrame = nil
        if !preservingSelectionForEditing {
            selectedSubtitleID = nil
        }
        playbackEditingSessionSelectionFollowActive = preservingSelectionForEditing
        let postSTTStartup = isPostSTTPlaybackPublishThrottleActive
        playbackController.play(
            emitsStartupDiagnostic: !postSTTStartup,
            startsImmediately: postSTTStartup
        )
        setPlaybackActive(true)
        logAutomation(
            "video_playback_toggled",
            fields: [
                "is_playing": .bool(isPlaying),
                "playback_toggle_context": .string(
                    preservingSelectionForEditing ? "subtitle_editing" : "normal"
                ),
                "preserved_editing_session": .bool(preservingSelectionForEditing),
                "cleared_stale_scrub_preview": .bool(scrubPreviewWasActive),
                "selected_before_toggle_id": .string(selectedBeforeToggle?.uuidString ?? ""),
                "selected_after_toggle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync"),
                "deferred_nle_player_rebuild": .bool(true)
            ]
        )
    }
}
