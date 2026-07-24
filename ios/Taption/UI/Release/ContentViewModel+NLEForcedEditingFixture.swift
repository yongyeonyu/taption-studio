import Foundation

extension ContentViewModel {
    func applyForcedNLEMulticlipFixtureIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE"] == "1",
              !didForceNLEMulticlipFixture,
              nleTimelineClips.count == 1,
              let clip = nleTimelineClips.first else {
            return
        }
        let durationFrames = clip.timelineEndFrame - clip.timelineStartFrame
        guard durationFrames >= 4 else { return }
        didForceNLEMulticlipFixture = true
        let subtitleAlignedSplitFrame = environment["AISS_FORCE_NLE_MULTICLIP_SPLIT_AT_SUBTITLE_END"] == "1"
            ? subtitles.lazy
                .filter { !$0.isGap }
                .map { FrameClockSync.segmentFrameRange(for: $0, fps: self.nleTimelinePrimaryFPS).upperBound }
                .first {
                    $0 >= clip.timelineStartFrame + 2
                        && $0 <= clip.timelineEndFrame - 2
                }
            : nil
        let splitFrame = subtitleAlignedSplitFrame
            ?? (clip.timelineStartFrame + max(2, durationFrames / 2))
        guard let result = NLEMulticlipTimelinePlanner.splittingClip(
            targetClipID: clip.id,
            at: splitFrame,
            in: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            logAutomation(
                "nle_multiclip_forced_fixture",
                fields: [
                    "source": .string("debug_env"),
                    "status": .string("split_unavailable"),
                    "clip_count": .int(nleTimelineClips.count),
                    "split_frame": .int(splitFrame)
                ]
            )
            return
        }

        let previousClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        selectedNLEClipID = result.originalClipID
        refreshNLETimelineUnsavedChanges()
        let selectedClipMidpoint = (clip.timelineStartFrame + result.splitFrame) / 2
        let forcedFocusFrame = environment["AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT"] == "1"
            ? max(clip.timelineStartFrame + 1, min(result.splitFrame - 1, selectedClipMidpoint))
            : clip.timelineStartFrame
        refreshNLETimelinePresentation(
            focusFrame: forcedFocusFrame,
            sourceName: "\(nleTimelineClips.count) clips",
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        if forcedFocusFrame != clip.timelineStartFrame {
            seek(toFrame: forcedFocusFrame, exact: true, clearsSelection: false)
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "forced_multiclip_fixture",
            focusFrame: forcedFocusFrame
        )
        logAutomation(
            "nle_multiclip_forced_fixture",
            fields: [
                "source": .string("debug_env"),
                "status": .string("ok"),
                "clip_count": .int(nleTimelineClips.count),
                "selected_clip_id": .string(selectedNLEClipID ?? ""),
                "left_clip_id": .string(result.originalClipID),
                "right_clip_id": .string(result.rightClipID),
                "split_frame": .int(result.splitFrame),
                "split_source": .string(subtitleAlignedSplitFrame == nil ? "midpoint" : "subtitle_end"),
                "focus_frame": .int(forcedFocusFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames)
            ]
        )
        applyForcedNLEClipTrimAdjustIfNeeded(environment: environment)
    }

    /// Deterministic staged-trim model replay for latency measurement.
    /// `AISS_FORCE_NLE_CLIP_TRIM_ADJUST="trailing:shorten:24"` drives the
    /// exact model adjust the direct-touch staged commit calls after the
    /// forced fixture engages. Physical input delivery remains covered by
    /// the dedicated trim interaction test.
    func applyForcedNLEClipTrimAdjustIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        guard let raw = environment["AISS_FORCE_NLE_CLIP_TRIM_ADJUST"],
              !raw.isEmpty,
              !didForceNLEClipTrimAdjust else {
            return
        }
        let parts = raw.split(separator: ":").map(String.init)
        guard parts.count == 3, let frameDelta = Int(parts[2]), frameDelta > 0 else {
            logAutomation(
                "nle_clip_forced_trim_adjust",
                fields: [
                    "status": .string("invalid_spec"),
                    "spec": .string(raw)
                ]
            )
            return
        }
        let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge?
        switch parts[0] {
        case "leading": edge = .leading
        case "trailing": edge = .trailing
        default: edge = nil
        }
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection?
        switch parts[1] {
        case "shorten": direction = .shorten
        case "lengthen": direction = .lengthen
        default: direction = nil
        }
        guard let edge, let direction else {
            logAutomation(
                "nle_clip_forced_trim_adjust",
                fields: [
                    "status": .string("invalid_spec"),
                    "spec": .string(raw)
                ]
            )
            return
        }
        didForceNLEClipTrimAdjust = true
        let applied = adjustSelectedNLEClip(edge: edge, direction: direction, frameDelta: frameDelta)
        logAutomation(
            "nle_clip_forced_trim_adjust",
            fields: [
                "status": .string(applied ? "ok" : "adjust_rejected"),
                "spec": .string(raw)
            ]
        )
    }
}
