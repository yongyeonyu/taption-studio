import Foundation
import Combine
import AVFoundation
import Photos
import QuartzCore

extension ContentViewModel {
    func samplePlaybackPerformanceIfNeeded(
        for state: VideoPresentationState,
        activeSubtitleChanged: Bool = false
    ) {
        guard PlaybackPerformanceSamplingPolicy.shouldSampleInterval(
            isPlaying: isPlaying,
            activeSubtitleChanged: activeSubtitleChanged
        ) else {
            return
        }
        let event = playbackPerformanceMonitor.sampleIfNeeded(
            now: ProcessInfo.processInfo.systemUptime,
            context: playbackPerformanceContext(for: state),
            resource: playbackResourceSampleForCurrentState()
        )
        logPlaybackPerformanceEvent(event)
    }

    func playbackResourceSampleForCurrentState() -> PlaybackResourceSample {
        if isPostSTTPlaybackPublishThrottleActive {
            return PlaybackResourceSampler.memoryOnlySample()
        }
        return playbackResourceSampler()
    }

    func logPlaybackPerformanceEvent(_ event: PlaybackPerformanceEvent?) {
        guard let event else { return }
        logAutomation("playback_performance_sample", fields: event.fields)
        logPlaybackSwiftUIPublishBudgetSample()
    }

    func recordPlaybackFrameIntervalSample(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard isPlaying || playbackController.isPlaying else {
            playbackSyncDiagnostics.lastFrameIntervalSampleUptime = nil
            return
        }
        defer {
            playbackSyncDiagnostics.lastFrameIntervalSampleUptime = now
        }
        guard let previousUptime = playbackSyncDiagnostics.lastFrameIntervalSampleUptime else { return }
        let elapsedMS = (now - previousUptime) * 1_000
        guard elapsedMS.isFinite, elapsedMS >= 0 else { return }
        playbackSyncDiagnostics.appendFrameIntervalSample(elapsedMS)
    }

    func playbackFrameIntervalP95Milliseconds() -> Double {
        playbackSyncDiagnostics.frameIntervalP95Milliseconds()
    }

    func playbackFrameIntervalMaxMilliseconds() -> Double {
        playbackSyncDiagnostics.frameIntervalMaxMilliseconds()
    }

    func appendInteractionFrameBudgetFields(to fields: inout [String: AutomationLogValue]) {
        let frameIntervalSampleCount = playbackSyncDiagnostics.frameIntervalSamplesMS.count
        let frameIntervalP95MS = playbackFrameIntervalP95Milliseconds()
        let frameIntervalMaxMS = playbackFrameIntervalMaxMilliseconds()
        let frameTimeSource = frameIntervalSampleCount > 0
            ? "playback_time_observer_callback_interval"
            : "not_sampled"
        let droppedFrameSource = playbackSyncDiagnostics.hasLatestDroppedVideoFrames
            ? "avplayer_access_log_latest"
            : "not_sampled"
        fields["interaction_kind"] = .string(isPlaying || playbackController.isPlaying ? "playback" : "idle")
        fields["frame_time_p95_ms"] = .double(frameIntervalP95MS)
        fields["frame_time_max_ms"] = .double(frameIntervalMaxMS)
        fields["frame_sample_count"] = .int(max(0, frameIntervalSampleCount))
        fields["frame_time_source"] = .string(frameTimeSource)
        let sourceFPS = silentVideoState.normalizedFPS
        fields["source_fps"] = .double((sourceFPS * 100).rounded() / 100)
        fields["observer_fps"] = .int(
            PlaybackRefreshClock.observerFPS(
                forSourceFPS: sourceFPS
            )
        )
        fields["display_fps"] = .int(PlaybackRefreshClock.supportedDisplayFPS())
        fields["dropped_video_frames"] = .int(max(0, playbackSyncDiagnostics.latestDroppedVideoFrames))
        fields["frame_drop_counter_source"] = .string(droppedFrameSource)
        fields["layout_count"] = .int(max(0, playbackSwiftUIPublishEventCount))
        fields["layout_count_source"] = .string("swiftui_publish_pass_proxy")
        fields["avplayer_item_rebuild_count"] = .int(max(0, playbackController.consumePlayerItemRebuildCount()))
        fields["avplayer_item_rebuild_count_source"] = .string("video_playback_ux_controller")
        playbackSyncDiagnostics.clearFrameIntervalSamples()
        playbackSyncDiagnostics.latestDroppedVideoFrames = 0
        playbackSyncDiagnostics.hasLatestDroppedVideoFrames = false
    }

    func logPlaybackSwiftUIPublishBudgetSample() {
        let activeSubtitleProjectionReuseCount = max(0, playbackSyncDiagnostics.activeSubtitleProjectionReuseCount)
        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(silentVideoState.currentFrame),
            "swiftui_publish_event_count": .int(max(0, playbackSwiftUIPublishEventCount)),
            "active_subtitle_projection_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "playback_position_publish_count": .int(max(0, playbackSyncDiagnostics.positionPublishCount)),
            "playback_position_publish_skip_count": .int(max(0, playbackSyncDiagnostics.positionPublishSkipCount)),
            "is_c109_playback_position_coalescing_active": .bool(true),
            "c109_playback_position_publish_interval_ms": .double(
                playbackPositionPublishMinimumIntervalForCurrentState() * 1_000
            ),
            "post_stt_playback_publish_throttle_active": .bool(isPostSTTPlaybackPublishThrottleActive),
            "post_stt_playback_time_update_deferral_active": .bool(isPostSTTPlaybackTimeUpdateDeferralActive),
            "post_stt_playback_publish_throttle_interval_ms": .double(
                Self.postSTTPlaybackPositionPublishMinimumInterval * 1_000
            ),
            "c109_playback_position_publish_coalesced_count": .int(max(0, playbackSyncDiagnostics.positionPublishCoalescedCount)),
            "c109_boundary_position_publish_coalesced_count": .int(max(0, playbackSyncDiagnostics.boundaryPositionPublishCoalescedCount)),
            "is_c117_boundary_position_publish_reducer_active": .bool(true),
            "c117_playback_position_publish_count": .int(max(0, playbackSyncDiagnostics.positionPublishCount)),
            "c117_boundary_position_publish_attempt_count": .int(max(0, playbackSyncDiagnostics.boundaryPositionPublishAttemptCount)),
            "c117_boundary_position_publish_suppressed_count": .int(max(0, playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount)),
            "c117_boundary_position_publish_window_hit_count": .int(max(0, playbackSyncDiagnostics.boundaryPositionPublishWindowHitCount)),
            "c117_boundary_position_publish_sent_count": .int(max(0, playbackSyncDiagnostics.boundaryPositionPublishSentCount)),
            "c117_boundary_position_publish_suppression_window_ms": .double(
                Self.playbackBoundaryPositionPublishSuppressionWindow * 1_000
            ),
            "c117_boundary_position_publish_owner_candidate": .string(
                playbackSyncDiagnostics.boundaryPositionPublishAttemptCount > 0 || playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount > 0
                    ? "boundary_publish_fanout_reduced"
                    : "none"
            ),
            "is_c110_localized_boundary_visual_transaction_active": .bool(true),
            "is_c127_active_subtitle_sync_diagnostic_coalescing_active": .bool(true),
            "c127_active_subtitle_sync_diagnostic_sample_stride": .int(Self.playbackActiveSubtitleSyncDiagnosticSampleStride),
            "c127_active_subtitle_sync_diagnostic_total_count": .int(max(0, playbackSyncDiagnostics.activeSubtitleSyncDiagnosticTotalCount)),
            "c127_active_subtitle_sync_diagnostic_full_payload_count": .int(max(0, playbackSyncDiagnostics.activeSubtitleSyncDiagnosticFullPayloadCount)),
            "c127_active_subtitle_sync_diagnostic_compact_payload_count": .int(max(0, playbackSyncDiagnostics.activeSubtitleSyncDiagnosticCompactPayloadCount)),
            "c127_active_subtitle_boundary_crossing_count": .int(max(0, playbackSyncDiagnostics.activeSubtitleBoundaryCrossingCount)),
            "is_c128_playback_boundary_snapshot_active": .bool(
                playbackSyncDiagnostics.boundarySnapshotHitCount > 0 || playbackSyncDiagnostics.boundarySnapshotBoundaryCount > 0
            ),
            "c128_playback_boundary_snapshot_hit_count": .int(max(0, playbackSyncDiagnostics.boundarySnapshotHitCount)),
            "c128_playback_boundary_snapshot_miss_count": .int(max(0, playbackSyncDiagnostics.boundarySnapshotMissCount)),
            "c128_playback_boundary_snapshot_steady_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "c128_playback_boundary_snapshot_boundary_count": .int(max(0, playbackSyncDiagnostics.boundarySnapshotBoundaryCount)),
            "c128_playback_boundary_snapshot_lookup_ms_max": .double(max(0, playbackSyncDiagnostics.boundarySnapshotLookupMSMax)),
            "is_c129_playback_deferral_active": .bool(true),
            "c129_playback_snap_candidate_refresh_deferred_count": .int(
                max(0, playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_playback_cache_invalidation_deferred_count": .int(
                max(0, playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount)
            ),
            "c129_playback_boundary_analysis_deferred_count": .int(
                max(0, playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount)
            ),
            "c129_deferred_snapping_refresh_count": .int(
                max(0, playbackSyncDiagnostics.deferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_deferred_boundary_analysis_count": .int(max(0, playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount)),
            "c129_deferred_cache_rebuild_count": .int(max(0, playbackSyncDiagnostics.deferredTimelineCacheInvalidationCount)),
            "c129_has_pending_deferred_snap_candidate_refresh": .bool(playbackHasDeferredPlayheadSnapCandidateRefresh),
            "c129_has_pending_deferred_cache_rebuild": .bool(playbackHasDeferredTimelineCacheInvalidation),
            "c110_visual_active_subtitle_publish_count": .int(max(0, playbackSyncDiagnostics.visualActiveSubtitlePublishCount)),
            "c110_localized_boundary_visual_transaction_count": .int(max(0, playbackSyncDiagnostics.localizedBoundaryVisualTransactionCount)),
            "c110_boundary_video_state_publish_count": .int(max(0, playbackSyncDiagnostics.boundaryVideoStatePublishCount)),
            "c110_boundary_video_state_publish_elided_count": .int(max(0, playbackSyncDiagnostics.boundaryVideoStatePublishElidedCount)),
            "c110_localized_boundary_segment_count_max": .int(max(0, playbackSyncDiagnostics.localizedBoundarySegmentCountMax)),
            "is_c111_root_active_subtitle_publish_suppression_active": .bool(true),
            "c111_budget_root_active_subtitle_publish_count": .int(max(0, playbackSyncDiagnostics.visualActiveSubtitleRootPublishCount)),
            "c111_budget_root_active_subtitle_publish_suppressed_count": .int(max(0, playbackSyncDiagnostics.visualActiveSubtitleRootPublishSuppressedCount)),
            "c111_budget_visual_transaction_bus_publish_count": .int(max(0, playbackSyncDiagnostics.visualActiveSubtitleBusPublishCount)),
            "c107b_deferred_selected_subtitle_change_count": .int(max(0, playbackSyncDiagnostics.deferredSelectedSubtitleChangeCount)),
            "c107b_selected_subtitle_publish_count": .int(max(0, playbackSyncDiagnostics.selectedSubtitlePublishCount)),
            "c107b_has_pending_deferred_selected_subtitle": .bool(pendingPlaybackSelectionSyncID != nil),
            "is_playing": .bool(isPlaying),
            "status": .string("ok")
        ]
        #if DEBUG
        fields["debug_av_only_cpu_probe_tick_count"] = .int(max(0, playbackDebugAVOnlyCPUProbeTickCount))
        #endif
        appendInteractionFrameBudgetFields(to: &fields)
        logAutomation("swiftui_playback_publish_budget", fields: fields)
        playbackSwiftUIPublishEventCount = 0
        playbackSyncDiagnostics.activeSubtitleProjectionReuseCount = 0
        resetPlaybackActiveSubtitleSyncDiagnostics()
        resetPlaybackBoundarySnapshotDiagnostics()
        playbackSyncDiagnostics.positionPublishCount = 0
        playbackSyncDiagnostics.positionPublishSkipCount = 0
        playbackSyncDiagnostics.positionPublishCoalescedCount = 0
        playbackSyncDiagnostics.boundaryPositionPublishCoalescedCount = 0
        playbackSyncDiagnostics.boundaryPositionPublishAttemptCount = 0
        playbackSyncDiagnostics.boundaryPositionPublishSuppressedCount = 0
        playbackSyncDiagnostics.boundaryPositionPublishWindowHitCount = 0
        playbackSyncDiagnostics.boundaryPositionPublishSentCount = 0
        playbackSyncDiagnostics.visualActiveSubtitlePublishCount = 0
        playbackSyncDiagnostics.localizedBoundaryVisualTransactionCount = 0
        playbackSyncDiagnostics.visualActiveSubtitleRootPublishCount = 0
        playbackSyncDiagnostics.visualActiveSubtitleRootPublishSuppressedCount = 0
        playbackSyncDiagnostics.visualActiveSubtitleBusPublishCount = 0
        playbackSyncDiagnostics.boundaryVideoStatePublishCount = 0
        playbackSyncDiagnostics.boundaryVideoStatePublishElidedCount = 0
        playbackSyncDiagnostics.localizedBoundarySegmentCountMax = 0
        playbackSyncDiagnostics.deferredSelectedSubtitleChangeCount = 0
        playbackSyncDiagnostics.selectedSubtitlePublishCount = 0
        #if DEBUG
        playbackDebugAVOnlyCPUProbeTickCount = 0
        #endif
    }

    func resetPlaybackActiveSubtitleSyncDiagnostics() {
        playbackSyncDiagnostics.activeSubtitleSyncDiagnosticTotalCount = 0
        playbackSyncDiagnostics.activeSubtitleSyncDiagnosticFullPayloadCount = 0
        playbackSyncDiagnostics.activeSubtitleSyncDiagnosticCompactPayloadCount = 0
        playbackSyncDiagnostics.activeSubtitleBoundaryCrossingCount = 0
    }

    func resetPlaybackBoundarySnapshotDiagnostics() {
        playbackSyncDiagnostics.boundarySnapshotHitCount = 0
        playbackSyncDiagnostics.boundarySnapshotMissCount = 0
        playbackSyncDiagnostics.boundarySnapshotBoundaryCount = 0
        playbackSyncDiagnostics.boundarySnapshotLookupMSMax = 0
    }

    func logPlaybackDiagnosticEvent(_ event: VideoPlaybackDiagnosticEvent) {
        var fields: [String: AutomationLogValue] = [
            "reason": .string(event.reason),
            "time_control_status": .string(event.timeControlStatus),
            "reason_for_waiting": .string(event.reasonForWaitingToPlay),
            "is_buffer_empty": .bool(event.isPlaybackBufferEmpty),
            "is_likely_to_keep_up": .bool(event.isPlaybackLikelyToKeepUp),
            "is_buffer_full": .bool(event.isPlaybackBufferFull),
            "observer_fps": .int(event.observerFPS),
            "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
            "status": .string("ok")
        ]
        if let sourceFPS = event.sourceFPS {
            fields["source_fps"] = .double(sourceFPS)
        }
        if let droppedVideoFrames = event.droppedVideoFrames {
            playbackSyncDiagnostics.latestDroppedVideoFrames = max(0, droppedVideoFrames)
            playbackSyncDiagnostics.hasLatestDroppedVideoFrames = true
            fields["dropped_video_frames"] = .int(droppedVideoFrames)
        }
        if let stallCount = event.stallCount {
            fields["stall_count"] = .int(stallCount)
        }
        if let observedBitrate = event.observedBitrate {
            fields["observed_bitrate"] = .double(observedBitrate)
        }
        if let progress = event.progress {
            fields["progress_verdict"] = .string(progress.verdict.rawValue)
            fields["progress_elapsed_ms"] = .double(progress.elapsedSeconds * 1_000)
            fields["progress_player_advance_ms"] = .double(progress.playerAdvanceSeconds * 1_000)
            fields["progress_rate"] = .double(Double(progress.rate))
            fields["progress_item_status"] = .string(progress.itemStatus)
            fields["progress_item_error"] = .string(progress.itemError)
            fields["progress_waits_to_minimize_stalling"] = .bool(progress.waitsToMinimizeStalling)
            fields["progress_delivered_time_updates"] = .int(progress.deliveredTimeUpdateCount)
            fields["progress_has_refresh_lease"] = .bool(progress.hasRefreshLease)
            if progress.verdict != .advancing { fields["status"] = .string("stalled") }
        }
        logAutomation("video_playback_diagnostic", fields: fields)
    }

    func playbackPerformanceContext(for state: VideoPresentationState) -> PlaybackPerformanceContext {
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        return PlaybackPerformanceContext(
            currentFrame: state.currentFrame,
            totalFrames: state.totalFrames,
            fps: state.normalizedFPS,
            displayFPS: displayFPS,
            observerFPS: PlaybackRefreshClock.observerFPS(
                forSourceFPS: state.normalizedFPS,
                displayFPS: displayFPS
            )
        )
    }
}
