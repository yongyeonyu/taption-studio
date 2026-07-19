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
            playbackLastFrameIntervalSampleUptime = nil
            return
        }
        defer {
            playbackLastFrameIntervalSampleUptime = now
        }
        guard let previousUptime = playbackLastFrameIntervalSampleUptime else { return }
        let elapsedMS = (now - previousUptime) * 1_000
        guard elapsedMS.isFinite, elapsedMS >= 0 else { return }
        let sampleLimit = 240
        if playbackFrameIntervalSamplesMS.count < sampleLimit {
            playbackFrameIntervalSamplesMS.append(elapsedMS)
        } else {
            playbackFrameIntervalSamplesMS[playbackFrameIntervalSampleWriteIndex] = elapsedMS
            playbackFrameIntervalSampleWriteIndex =
                (playbackFrameIntervalSampleWriteIndex + 1) % sampleLimit
        }
    }

    func playbackFrameIntervalP95Milliseconds() -> Double {
        let samples = playbackFrameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard !samples.isEmpty else { return 0 }
        let ordered = samples.sorted()
        let index = max(0, min(ordered.count - 1, Int(ceil(Double(ordered.count) * 0.95)) - 1))
        return (ordered[index] * 100).rounded() / 100
    }

    func playbackFrameIntervalMaxMilliseconds() -> Double {
        let samples = playbackFrameIntervalSamplesMS.filter { $0.isFinite && $0 >= 0 }
        guard let maxValue = samples.max() else { return 0 }
        return (maxValue * 100).rounded() / 100
    }

    func appendInteractionFrameBudgetFields(to fields: inout [String: AutomationLogValue]) {
        let frameIntervalSampleCount = playbackFrameIntervalSamplesMS.count
        let frameIntervalP95MS = playbackFrameIntervalP95Milliseconds()
        let frameIntervalMaxMS = playbackFrameIntervalMaxMilliseconds()
        let frameTimeSource = frameIntervalSampleCount > 0
            ? "playback_time_observer_callback_interval"
            : "not_sampled"
        let droppedFrameSource = hasLatestPlaybackDroppedVideoFrames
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
        fields["dropped_video_frames"] = .int(max(0, latestPlaybackDroppedVideoFrames))
        fields["frame_drop_counter_source"] = .string(droppedFrameSource)
        fields["layout_count"] = .int(max(0, playbackSwiftUIPublishEventCount))
        fields["layout_count_source"] = .string("swiftui_publish_pass_proxy")
        fields["avplayer_item_rebuild_count"] = .int(max(0, playbackController.consumePlayerItemRebuildCount()))
        fields["avplayer_item_rebuild_count_source"] = .string("video_playback_ux_controller")
        playbackFrameIntervalSamplesMS.removeAll(keepingCapacity: true)
        playbackFrameIntervalSampleWriteIndex = 0
        playbackLastFrameIntervalSampleUptime = nil
        latestPlaybackDroppedVideoFrames = 0
        hasLatestPlaybackDroppedVideoFrames = false
    }

    func logPlaybackSwiftUIPublishBudgetSample() {
        let activeSubtitleProjectionReuseCount = max(0, playbackActiveSubtitleProjectionReuseCount)
        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(silentVideoState.currentFrame),
            "swiftui_publish_event_count": .int(max(0, playbackSwiftUIPublishEventCount)),
            "active_subtitle_projection_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "playback_position_publish_count": .int(max(0, playbackPositionPublishCount)),
            "playback_position_publish_skip_count": .int(max(0, playbackPositionPublishSkipCount)),
            "is_c109_playback_position_coalescing_active": .bool(true),
            "c109_playback_position_publish_interval_ms": .double(
                playbackPositionPublishMinimumIntervalForCurrentState() * 1_000
            ),
            "post_stt_playback_publish_throttle_active": .bool(isPostSTTPlaybackPublishThrottleActive),
            "post_stt_playback_time_update_deferral_active": .bool(isPostSTTPlaybackTimeUpdateDeferralActive),
            "post_stt_playback_publish_throttle_interval_ms": .double(
                Self.postSTTPlaybackPositionPublishMinimumInterval * 1_000
            ),
            "c109_playback_position_publish_coalesced_count": .int(max(0, playbackPositionPublishCoalescedCount)),
            "c109_boundary_position_publish_coalesced_count": .int(max(0, playbackBoundaryPositionPublishCoalescedCount)),
            "is_c117_boundary_position_publish_reducer_active": .bool(true),
            "c117_playback_position_publish_count": .int(max(0, playbackPositionPublishCount)),
            "c117_boundary_position_publish_attempt_count": .int(max(0, playbackBoundaryPositionPublishAttemptCount)),
            "c117_boundary_position_publish_suppressed_count": .int(max(0, playbackBoundaryPositionPublishSuppressedCount)),
            "c117_boundary_position_publish_window_hit_count": .int(max(0, playbackBoundaryPositionPublishWindowHitCount)),
            "c117_boundary_position_publish_sent_count": .int(max(0, playbackBoundaryPositionPublishSentCount)),
            "c117_boundary_position_publish_suppression_window_ms": .double(
                Self.playbackBoundaryPositionPublishSuppressionWindow * 1_000
            ),
            "c117_boundary_position_publish_owner_candidate": .string(
                playbackBoundaryPositionPublishAttemptCount > 0 || playbackBoundaryPositionPublishSuppressedCount > 0
                    ? "boundary_publish_fanout_reduced"
                    : "none"
            ),
            "is_c110_localized_boundary_visual_transaction_active": .bool(true),
            "is_c127_active_subtitle_sync_diagnostic_coalescing_active": .bool(true),
            "c127_active_subtitle_sync_diagnostic_sample_stride": .int(Self.playbackActiveSubtitleSyncDiagnosticSampleStride),
            "c127_active_subtitle_sync_diagnostic_total_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticTotalCount)),
            "c127_active_subtitle_sync_diagnostic_full_payload_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticFullPayloadCount)),
            "c127_active_subtitle_sync_diagnostic_compact_payload_count": .int(max(0, playbackActiveSubtitleSyncDiagnosticCompactPayloadCount)),
            "c127_active_subtitle_boundary_crossing_count": .int(max(0, playbackActiveSubtitleBoundaryCrossingCount)),
            "is_c128_playback_boundary_snapshot_active": .bool(
                playbackBoundarySnapshotHitCount > 0 || playbackBoundarySnapshotBoundaryCount > 0
            ),
            "c128_playback_boundary_snapshot_hit_count": .int(max(0, playbackBoundarySnapshotHitCount)),
            "c128_playback_boundary_snapshot_miss_count": .int(max(0, playbackBoundarySnapshotMissCount)),
            "c128_playback_boundary_snapshot_steady_reuse_count": .int(activeSubtitleProjectionReuseCount),
            "c128_playback_boundary_snapshot_boundary_count": .int(max(0, playbackBoundarySnapshotBoundaryCount)),
            "c128_playback_boundary_snapshot_lookup_ms_max": .double(max(0, playbackBoundarySnapshotLookupMSMax)),
            "is_c129_playback_deferral_active": .bool(true),
            "c129_playback_snap_candidate_refresh_deferred_count": .int(
                max(0, playbackDeferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_playback_cache_invalidation_deferred_count": .int(
                max(0, playbackDeferredTimelineCacheInvalidationCount)
            ),
            "c129_playback_boundary_analysis_deferred_count": .int(
                max(0, playbackDeferredTimelineCacheInvalidationCount)
            ),
            "c129_deferred_snapping_refresh_count": .int(
                max(0, playbackDeferredPlayheadSnapCandidateRefreshCount)
            ),
            "c129_deferred_boundary_analysis_count": .int(max(0, playbackDeferredTimelineCacheInvalidationCount)),
            "c129_deferred_cache_rebuild_count": .int(max(0, playbackDeferredTimelineCacheInvalidationCount)),
            "c129_has_pending_deferred_snap_candidate_refresh": .bool(playbackHasDeferredPlayheadSnapCandidateRefresh),
            "c129_has_pending_deferred_cache_rebuild": .bool(playbackHasDeferredTimelineCacheInvalidation),
            "c110_visual_active_subtitle_publish_count": .int(max(0, playbackVisualActiveSubtitlePublishCount)),
            "c110_localized_boundary_visual_transaction_count": .int(max(0, playbackLocalizedBoundaryVisualTransactionCount)),
            "c110_boundary_video_state_publish_count": .int(max(0, playbackBoundaryVideoStatePublishCount)),
            "c110_boundary_video_state_publish_elided_count": .int(max(0, playbackBoundaryVideoStatePublishElidedCount)),
            "c110_localized_boundary_segment_count_max": .int(max(0, playbackLocalizedBoundarySegmentCountMax)),
            "is_c111_root_active_subtitle_publish_suppression_active": .bool(true),
            "c111_budget_root_active_subtitle_publish_count": .int(max(0, playbackVisualActiveSubtitleRootPublishCount)),
            "c111_budget_root_active_subtitle_publish_suppressed_count": .int(max(0, playbackVisualActiveSubtitleRootPublishSuppressedCount)),
            "c111_budget_visual_transaction_bus_publish_count": .int(max(0, playbackVisualActiveSubtitleBusPublishCount)),
            "c107b_deferred_selected_subtitle_change_count": .int(max(0, playbackDeferredSelectedSubtitleChangeCount)),
            "c107b_selected_subtitle_publish_count": .int(max(0, playbackSelectedSubtitlePublishCount)),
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
        playbackActiveSubtitleProjectionReuseCount = 0
        resetPlaybackActiveSubtitleSyncDiagnostics()
        resetPlaybackBoundarySnapshotDiagnostics()
        playbackPositionPublishCount = 0
        playbackPositionPublishSkipCount = 0
        playbackPositionPublishCoalescedCount = 0
        playbackBoundaryPositionPublishCoalescedCount = 0
        playbackBoundaryPositionPublishAttemptCount = 0
        playbackBoundaryPositionPublishSuppressedCount = 0
        playbackBoundaryPositionPublishWindowHitCount = 0
        playbackBoundaryPositionPublishSentCount = 0
        playbackVisualActiveSubtitlePublishCount = 0
        playbackLocalizedBoundaryVisualTransactionCount = 0
        playbackVisualActiveSubtitleRootPublishCount = 0
        playbackVisualActiveSubtitleRootPublishSuppressedCount = 0
        playbackVisualActiveSubtitleBusPublishCount = 0
        playbackBoundaryVideoStatePublishCount = 0
        playbackBoundaryVideoStatePublishElidedCount = 0
        playbackLocalizedBoundarySegmentCountMax = 0
        playbackDeferredSelectedSubtitleChangeCount = 0
        playbackSelectedSubtitlePublishCount = 0
        #if DEBUG
        playbackDebugAVOnlyCPUProbeTickCount = 0
        #endif
    }

    func resetPlaybackActiveSubtitleSyncDiagnostics() {
        playbackActiveSubtitleSyncDiagnosticTotalCount = 0
        playbackActiveSubtitleSyncDiagnosticFullPayloadCount = 0
        playbackActiveSubtitleSyncDiagnosticCompactPayloadCount = 0
        playbackActiveSubtitleBoundaryCrossingCount = 0
    }

    func resetPlaybackBoundarySnapshotDiagnostics() {
        playbackBoundarySnapshotHitCount = 0
        playbackBoundarySnapshotMissCount = 0
        playbackBoundarySnapshotBoundaryCount = 0
        playbackBoundarySnapshotLookupMSMax = 0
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
            latestPlaybackDroppedVideoFrames = max(0, droppedVideoFrames)
            hasLatestPlaybackDroppedVideoFrames = true
            fields["dropped_video_frames"] = .int(droppedVideoFrames)
        }
        if let stallCount = event.stallCount {
            fields["stall_count"] = .int(stallCount)
        }
        if let observedBitrate = event.observedBitrate {
            fields["observed_bitrate"] = .double(observedBitrate)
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
