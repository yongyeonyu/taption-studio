import Foundation

extension ContentViewModel {
    /// Outcome of `finalizeNLEClipSplitMedia`, so a caller (e.g. the progressive
    /// clip-analysis batch) can log the media decision without recomputing the
    /// classifier signatures.
    struct NLEClipSplitMediaOutcome {
        /// The zero-rebuild / zero-recompute route ran (no AVComposition/player
        /// rebuild, no waveform reload). When `false`, the existing composition
        /// rebuild was scheduled instead.
        let tookZeroRebuildRoute: Bool
        /// The edit emitted byte-identical media (proven-pure split signature).
        let mediaOutputUnchanged: Bool
        /// The updated timeline is a single direct-loaded-source identity.
        let singleLoadedSourceIdentity: Bool
    }

    /// Media finalize for a manual clip split (or a batch of pure splits).
    ///
    /// rev430 pure split direct-source zero-composition route. A pure split of a
    /// single loaded source inserts a cut boundary only: every source sample, the
    /// timeline duration and the playback output stay byte-identical, and the
    /// waveform peaks are unchanged. When the updated timeline is still a single
    /// direct-loaded-source identity, the direct player/`currentItem`, the resident
    /// waveform peaks/cache and any in-flight waveform load already serve the split
    /// timeline exactly, so this must NOT rebuild the AVComposition or player, must
    /// NOT cancel/restart or re-request waveform extraction, must NOT re-decode peaks,
    /// and must NOT re-key any waveform cache (the cut position never enters cache
    /// identity). The only media step is the exact seek to the cut.
    ///
    /// Fail closed: the zero-rebuild route runs ONLY when BOTH the edit is proven
    /// media-identical (`nleMediaOutputUnchanged`) AND the updated timeline is a pure
    /// single-loaded-source identity (`nleTimelineOutputMatchesSingleLoadedSource`,
    /// which requires one video track, one `sourceInstanceID`, one canonical source
    /// URL, uniform fps and a gapless `0...mediaFrameCount` cover). Any trim, reorder,
    /// gap, overlap, multi-source or different-instance timeline keeps the existing
    /// composition/player/waveform rebuild contract.
    @discardableResult
    func finalizeNLEClipSplitMedia(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        focusFrame: Int?,
        reason: String
    ) -> NLEClipSplitMediaOutcome {
        let timelineFPS = nleTimelinePrimaryFPS

        let mediaOutputUnchanged = Self.nleMediaOutputUnchanged(
            previousClips: previousClips,
            updatedClips: updatedClips,
            timelineFPS: timelineFPS
        )
        let singleLoadedSourceIdentity = Self.nleTimelineOutputMatchesSingleLoadedSource(
            clips: updatedClips
        )
        let wouldRebuild = !(mediaOutputUnchanged && singleLoadedSourceIdentity)

        // PLY921A001: during a cut-analysis batch commit, if playback is active
        // and this split would rebuild the player (or issue an interim seek),
        // DEFER the media step so the AVPlayer the user is watching is not torn
        // down mid-run. The timeline/undo/persistence above already committed;
        // only the player-visible rebuild waits. It is flushed after playback
        // stops so a fast analysis run cannot interrupt the active transport.
        let playbackActive = isPlaying || playbackController.isPlaying
        if reason == "clip_analysis_batch_completed", playbackActive {
            pendingCutAnalysisPlayerRebuild = DeferredCutAnalysisPlayerRebuild(
                reason: reason,
                focusFrame: focusFrame
            )
            logAutomation(
                "nle_clip_split_media_deferred",
                fields: [
                    "reason": .string(reason),
                    "would_rebuild": .bool(wouldRebuild),
                    "playback_active": .bool(true),
                    "clip_count_after": .int(updatedClips.count),
                    "status": .string("deferred_for_playback")
                ]
            )
            return NLEClipSplitMediaOutcome(
                tookZeroRebuildRoute: !wouldRebuild,
                mediaOutputUnchanged: mediaOutputUnchanged,
                singleLoadedSourceIdentity: singleLoadedSourceIdentity
            )
        }

        // Exact seek to the cut first. This matches the pre-rev430 split contract
        // (which seeked before scheduling any rebuild), is idempotent for the
        // composition path, and is the ONLY media step the zero-rebuild route runs.
        if let focusFrame {
            let clampedFrame = FrameClockSync.clampedFrame(
                focusFrame,
                totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
            )
            seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
        }

        guard mediaOutputUnchanged, singleLoadedSourceIdentity else {
            // Not a proven-pure single-source split — keep the existing rebuild
            // contract (trim/reorder/gap/overlap/multi-source all land here).
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason,
                focusFrame: focusFrame,
                preservesExistingSpeechRanges: true,
                preservesExistingWaveform: true
            )
            return NLEClipSplitMediaOutcome(
                tookZeroRebuildRoute: false,
                mediaOutputUnchanged: mediaOutputUnchanged,
                singleLoadedSourceIdentity: singleLoadedSourceIdentity
            )
        }

        // Zero-composition / zero-recompute: the direct loaded source already emits
        // byte-identical media, so keep the current player, peaks, cache and any
        // in-flight waveform load untouched — no re-key, no reload. Burned export
        // stays available through the original source (see
        // `burnedSubtitleVideoExportSource`). Log only a digest + length of the
        // resident waveform cache key so a large multi-clip key never floods the log
        // and the cut position never appears in the recorded identity.
        let residentCacheKey = loadedMediaRuntimeOverrides?.waveformCacheKey
        logAutomation(
            "nle_clip_split_media_preserved",
            fields: [
                "reason": .string(reason),
                "clip_count_after": .int(updatedClips.count),
                "pure_same_source_split": .bool(true),
                "single_loaded_source_identity": .bool(true),
                "composition_rebuild_requested": .bool(false),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "waveform_reload_requested": .bool(false),
                "waveform_recompute_requested": .bool(false),
                "waveform_request_id_unchanged": .bool(true),
                "waveform_request_id": .string(waveformRequestID.uuidString),
                "waveform_load_task_present": .bool(waveformLoadTask != nil),
                "player_item_asset_identity_unchanged": .bool(true),
                "player_present": .bool(player != nil),
                "resident_peak_count": .int(waveformPeaks.count),
                "resident_cache_level_count": .int(waveformCache.levels.count),
                "waveform_cache_key_digest": .string(Self.nleWaveformCacheKeyDigest(residentCacheKey)),
                "waveform_cache_key_length": .int(residentCacheKey?.count ?? 0),
                "timeline_total_frames": .int(max(videoState.totalFrames, nleTimelineTotalFrames)),
                "status": .string("zero_rebuild_zero_recompute")
            ]
        )
        return NLEClipSplitMediaOutcome(
            tookZeroRebuildRoute: true,
            mediaOutputUnchanged: true,
            singleLoadedSourceIdentity: true
        )
    }

    /// PLY921A001: apply a cut-analysis player rebuild that was deferred while
    /// playback was active. A run completion can arrive while the transport is
    /// still playing; keep the rebuild deferred until playback actually stops.
    func flushPendingCutAnalysisPlayerRebuild(reason flushReason: String) {
        guard let pending = pendingCutAnalysisPlayerRebuild else { return }
        let stillPlaying = isPlaying || playbackController.isPlaying
        if stillPlaying, flushReason != "playback_stopped" {
            logAutomation(
                "nle_clip_split_media_deferred_retained",
                fields: [
                    "reason": .string(pending.reason),
                    "flush_reason": .string(flushReason),
                    "status": .string("waiting_for_playback_stop")
                ]
            )
            return
        }
        pendingCutAnalysisPlayerRebuild = nil
        let preservedFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
        )
        logAutomation(
            "nle_clip_split_media_deferred_flushed",
            fields: [
                "reason": .string(pending.reason),
                "flush_reason": .string(flushReason),
                "resumes_playback": .bool(false),
                "preserved_frame": .int(preservedFrame),
                "status": .string("applied")
            ]
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: pending.reason,
            focusFrame: preservedFrame,
            preservesExistingSpeechRanges: true,
            preservesExistingWaveform: true,
            startsPlaybackWhenReady: false
        )
    }

    /// A stable, compact digest of a waveform cache key for diagnostics. The
    /// multisource cache key can grow to hundreds of characters over many clips, so
    /// logging it raw floods the automation log and embeds the cut positions in the
    /// recorded identity; a truncated content hash keeps the log readable and split
    /// invariant.
    nonisolated static func nleWaveformCacheKeyDigest(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "none" }
        return String(WhisperProgressiveProofAuditPolicy.textHash(key).prefix(16))
    }

    /// True when every timeline clip is a contiguous, in-order, gapless, full-length
    /// slice of the SAME single loaded source — i.e. the timeline emits byte-for-byte
    /// the original loaded file. A pure clip split (cut boundary only) keeps this true,
    /// so burned-subtitle export can use the direct source without an AVComposition.
    /// Any genuine trim/reorder/gap/overlap/multi-source timeline returns `false` and
    /// still requires the composition export override (fail closed).
    var nleTimelineOutputMatchesSingleLoadedSource: Bool {
        timelineFillerState.isEmpty
            && Self.nleTimelineOutputMatchesSingleLoadedSource(clips: nleTimelineClips)
    }

    /// Strict rev430 "pure single loaded source identity" classifier. Returns `true`
    /// only when the clips satisfy every condition: exactly one video track; one
    /// non-empty `sourceInstanceID`; one canonical (file-backed) source URL; a uniform
    /// source fps; and a timeline+source walk that is gapless, in-order and contiguous
    /// from `0` and covers the source `0...mediaFrameCount` with no trim. Violating any
    /// one condition returns `false`, which routes callers to the composition path.
    nonisolated static func nleTimelineOutputMatchesSingleLoadedSource(
        clips: [AISSProjectMappedClip]
    ) -> Bool {
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        // A single untrimmed clip already exports/plays through the direct source, so
        // the zero-composition route is only meaningful once a split produced ≥2 clips.
        guard videoClips.count > 1 else { return false }
        // Exactly one video track.
        let trackKeys = Set(videoClips.map {
            "\($0.timelineTrackID)|\($0.timelineTrackType)|\($0.timelineTrackOrder)"
        })
        guard trackKeys.count == 1 else { return false }
        // One canonical source URL. A metadata-only clip (no URL) has no directly
        // playable source, so it is never a zero-composition identity.
        let sourceKeys = Set(videoClips.map { clip in
            clip.sourceURL.map(Self.nleRuntimeSourceKey(for:)) ?? "__nil_source__"
        })
        guard sourceKeys.count == 1, !sourceKeys.contains("__nil_source__") else {
            return false
        }
        // One per-instance lineage. A re-added copy of the same file mints a fresh
        // `sourceInstanceID`, so two same-URL instances must NOT collapse to identity.
        let instanceIDs = Set(videoClips.map(\.sourceInstanceID))
        guard instanceIDs.count == 1, instanceIDs.first?.isEmpty == false else {
            return false
        }
        // Uniform source fps.
        let fpsKeys = Set(videoClips.map { FrameClockSync.normalizeFPS($0.fps) })
        guard fpsKeys.count == 1 else { return false }
        guard let first = videoClips.first,
              first.timelineStartFrame == 0,
              first.sourceStartFrame == 0 else {
            return false
        }
        var cursorTimeline = 0
        var cursorSource = 0
        for clip in videoClips {
            guard clip.timelineStartFrame == cursorTimeline,
                  clip.sourceStartFrame == cursorSource else {
                return false
            }
            cursorTimeline = clip.timelineEndFrame
            cursorSource = clip.sourceEndFrame
        }
        // Untrimmed tail: the covered source must equal the full media length.
        guard let mediaFrameCount = videoClips.last?.sourceMediaFrameCount,
              cursorSource == mediaFrameCount else {
            return false
        }
        return true
    }
}
