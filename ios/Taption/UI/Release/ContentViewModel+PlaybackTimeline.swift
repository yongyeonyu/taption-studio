import Foundation
import AVFoundation
import QuartzCore
import TaptionCoreEngine
import UIKit

#if DEBUG
private enum TimelineScrubDebugPolicy {
    static let skipsIntermediatePlayerSeek =
        ProcessInfo.processInfo.environment[
            "TAPTION_DEBUG_TIMELINE_SKIP_INTERMEDIATE_PLAYER_SEEK"
        ] == "1"
}
#endif

struct PlayheadSnapCandidateCache: Equatable {
    let signature: PlayheadSnapCandidateIndex.Signature
    let index: PlayheadSnapCandidateIndex
}

struct PlayheadSnapCandidateIndex: Equatable {
    struct Signature: Equatable {
        let subtitleFingerprint: Int
        let speechRangeFingerprint: Int
        let clipBoundaryFingerprint: Int
        let cutCandidateFingerprint: Int
        let transitionFingerprint: Int
        let fpsMilliframe: Int
    }

    struct Candidate: Equatable {
        let frame: Int
        let order: Int
    }

    let candidates: [Candidate]

    static func make(
        speechRanges: [WaveformSpeechRange],
        subtitles: [SubtitleSegment],
        nleClips: [AISSProjectMappedClip] = [],
        cutCandidates: [TimelineCutBoundaryCandidate] = [],
        fps: Double
    ) -> PlayheadSnapCandidateIndex {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var ordered: [Candidate] = []
        ordered.reserveCapacity((speechRanges.count + subtitles.count + nleClips.count + cutCandidates.count) * 2)
        var order = 0

        for range in speechRanges {
            ordered.append(Candidate(
                frame: FrameClockSync.frame(for: range.start, fps: normalizedFPS, mode: .nearest),
                order: order
            ))
            order += 1
            ordered.append(Candidate(
                frame: FrameClockSync.frame(for: range.end, fps: normalizedFPS, mode: .nearest),
                order: order
            ))
            order += 1
        }

        for subtitle in subtitles {
            ordered.append(Candidate(
                frame: FrameClockSync.frame(for: subtitle.start, fps: normalizedFPS, mode: .nearest),
                order: order
            ))
            order += 1
            ordered.append(Candidate(
                frame: FrameClockSync.frame(for: subtitle.end, fps: normalizedFPS, mode: .nearest),
                order: order
            ))
            order += 1
        }

        for clip in nleClips {
            ordered.append(Candidate(
                frame: max(0, clip.timelineStartFrame),
                order: order
            ))
            order += 1
            ordered.append(Candidate(
                frame: max(0, clip.timelineEndFrame),
                order: order
            ))
            order += 1
        }

        // Detected/exact cut boundaries become playhead snap targets so scrubbing
        // lands on an analysis cut even before it is split into a clip. Exact
        // (user/confirmed) cuts are inserted first so they win ties over detected
        // ones, and existing subtitle/clip targets keep their higher priority.
        for cut in cutCandidates where cut.kind == .exact {
            ordered.append(Candidate(frame: max(0, cut.frame), order: order))
            order += 1
        }
        for cut in cutCandidates where cut.kind == .detected {
            ordered.append(Candidate(frame: max(0, cut.frame), order: order))
            order += 1
        }

        return PlayheadSnapCandidateIndex(
            candidates: ordered.sorted { lhs, rhs in
                if lhs.frame != rhs.frame {
                    return lhs.frame < rhs.frame
                }
                return lhs.order < rhs.order
            }
        )
    }

    func nearestFrame(to frame: Int, threshold: Int) -> Int? {
        guard threshold >= 0, !candidates.isEmpty else { return nil }
        let lowerFrame = frame - threshold
        let upperFrame = frame + threshold
        var index = lowerBound(forFrame: lowerFrame)
        var best: Candidate?
        var bestDistance = Int.max
        var bestOrder = Int.max

        while index < candidates.count {
            let candidate = candidates[index]
            guard candidate.frame <= upperFrame else { break }
            let distance = abs(frame - candidate.frame)
            if distance <= threshold,
               distance < bestDistance || (distance == bestDistance && candidate.order < bestOrder) {
                best = candidate
                bestDistance = distance
                bestOrder = candidate.order
            }
            index += 1
        }

        return best?.frame
    }

    private func lowerBound(forFrame frame: Int) -> Int {
        var low = 0
        var high = candidates.count
        while low < high {
            let mid = (low + high) >> 1
            if candidates[mid].frame < frame {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }
}

extension ContentViewModel {
    func resolvedTrackpadSegmentBoundaryIndex() -> TouchWidgetSegmentBoundaryIndex {
        if let trackpadSegmentBoundaryIndexCache {
            return trackpadSegmentBoundaryIndexCache
        }
        let index = TouchWidgetSegmentBoundaryIndex(
            subtitleFrames: timelineDerivedState().timelineSubtitles
                .filter { !$0.isGap }
                .flatMap { segment in
                    let range = FrameClockSync.segmentFrameRange(
                        for: segment,
                        fps: videoState.normalizedFPS
                    )
                    return [range.lowerBound, range.upperBound]
                },
            clipFrames: nleTimelineClips.flatMap { clip in
                [clip.timelineStartFrame, clip.timelineEndFrame]
            }
        )
        trackpadSegmentBoundaryIndexCache = index
        return index
    }

    // 절대 계약: 재생 중 플레이헤드 전체는 중앙 X에 고정한다. AVPlayer의
    // 동일 시간축/프레임으로 룰러·파형·클립·자막 세그먼트·자막 에디터를
    // 실시간 이동/중앙 포커싱하며, 선택 하이라이트와 세그먼트 텍스트를
    // 매 프레임 유지한다. 이 가시 동작을 성능 최적화로 생략하지 않는다.
    func togglePlayback(preservingSelectionForEditing: Bool = false) {
        if player == nil, let controllerPlayer = playbackController.player {
            player = controllerPlayer
        }
        guard player != nil else {
            _ = scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded(
                preservingSelectionForEditing: preservingSelectionForEditing
            )
            return
        }
        let selectedBeforeToggle = selectedSubtitleID
        let scrubPreviewWasActive = activeTimelineScrubPreviewFrame != nil
        if isPlaying {
            playbackController.pause()
            setPlaybackActive(false)
        } else {
            // A stale scrub preview frame can pin the timeline even after playback resumes.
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
        }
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
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync")
            ]
        )
    }

    func toggleSelectedSubtitleLoopPlayback() {
        guard player != nil else { return }
        guard let segment = selectedSubtitleLoopTargetSegment else {
            statusMessage = AppUIStrings.timelineTrackpadSegmentLoopUnavailableMessage
            logAutomation(
                "selected_subtitle_loop_toggled",
                fields: [
                    "status": .string("unavailable"),
                    "reason": .string("no_selected_subtitle")
                ]
            )
            return
        }

        if isSelectedSubtitleLoopPlaybackActive,
           selectedSubtitleLoopSegmentID == segment.id {
            clearSelectedSubtitleLoopPlayback(pausePlayback: false, logReason: "manual_stop")
            return
        }

        selectedSubtitleID = segment.id
        selectedSubtitleLoopSegmentID = segment.id
        selectedSubtitleLoopTimeRange = segment.start...segment.end
        isSelectedSubtitleLoopPlaybackActive = true
        seek(
            toFrame: FrameClockSync.frame(for: segment.start, fps: videoState.fps),
            exact: true,
            clearsSelection: false
        )
        activeTimelineScrubPreviewFrame = nil
        playbackController.play()
        setPlaybackActive(true)
        statusMessage = AppUIStrings.timelineTrackpadSegmentLoopStartedMessage
        logAutomation(
            "selected_subtitle_loop_toggled",
            fields: [
                "status": .string("started"),
                "segment_id": .string(segment.id.uuidString),
                "index": .int(segment.index),
                "start_sec": .double(segment.start),
                "end_sec": .double(segment.end)
            ]
        )
    }

    func pausePlaybackForTimelineInteraction() {
        guard isPlaying else { return }
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "timeline_interaction_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "timeline_interaction_started")
        playbackController.pause()
        setPlaybackActive(false)
        logAutomation(
            "video_playback_paused_for_timeline_interaction",
            fields: [
                "display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "committed_frame": .int(videoState.currentFrame)
            ]
        )
    }

    /// Returns the editor player to the exact frame and play/pause state owned
    /// by the separate original-resolution fullscreen player. The editor stays
    /// paused until the decoder has accepted the exact seek, so returning from
    /// fullscreen cannot briefly play the old proxy frame.
    func restorePlaybackAfterFullscreen(
        frame: Int,
        resumesPlayback: Bool
    ) {
        playbackController.pause()
        setPlaybackActive(false)
        let targetFrame = FrameClockSync.clampedFrame(
            frame,
            totalFrames: max(1, videoState.totalFrames, nleTimelineTotalFrames)
        )
        seek(
            toFrame: targetFrame,
            exact: true,
            clearsSelection: false,
            seekSettleReason: "fullscreen_original_return",
            completionHandler: { [weak self] completed in
                Task { @MainActor in
                    guard let self else { return }
                    if resumesPlayback {
                        self.playbackController.play()
                        self.setPlaybackActive(true)
                    }
                    self.logAutomation(
                        "video_panel_fullscreen_editor_restored",
                        fields: [
                            "target_frame": .int(targetFrame),
                            "seek_completed": .bool(completed),
                            "resumed_playback": .bool(resumesPlayback),
                            "status": .string(completed ? "restored" : "seek_superseded")
                        ]
                    )
                }
            }
        )
    }

    func timelineInteractionAnchorFrame() -> Int {
        let state = (isPlaying || playbackController.isPlaying) ? silentVideoState : videoState
        return FrameClockSync.clampedFrame(
            state.currentFrame,
            totalFrames: max(1, timelineTotalFrames, state.totalFrames)
        )
    }

    func seekZero() {
        seek(to: 0, exact: true)
        logAutomation("video_seek_zero", fields: ["target_sec": .double(0)])
    }

    func focusTimelineNavigation(atFrame frame: Int) {
        let totalFrames = nleTimelineDisplay.isCompressed ? timelineTotalFrames : editableTimelineTotalFrames
        guard totalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        let candidateSubtitles = nleTimelineDisplay.isCompressed
            ? timelineSubtitlesOnDrawnTimeline.filter { !$0.isGap }
            : subtitles
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: candidateSubtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            return
        }

        guard let focusedSubtitle = candidateSubtitles.first(where: { $0.id == focusedSubtitleID }) else {
            selectedSubtitleID = focusedSubtitleID
            return
        }

        let segmentStartFrame = FrameClockSync.segmentFrameRange(
            for: focusedSubtitle,
            fps: videoState.normalizedFPS
        ).lowerBound

        if selectedSubtitleID != focusedSubtitleID || videoState.currentFrame != segmentStartFrame {
            // Owner (07-18, 355): keep the playhead at the navigated/stopped
            // frame instead of snapping to the segment start. Selection still
            // follows `focusedSubtitleID`; `selectSubtitleAndSyncPlayback`
            // clamps `targetFrame` into the segment range, so re-syncs stay
            // idempotent. Root cause of `<<`/`>>` reverting to 643 and stop
            // landing at the segment start (device evidence 20260718-122445).
            selectSubtitleAndSyncPlayback(focusedSubtitleID, preferredFrame: targetFrame)
            return
        }

        selectedSubtitleID = focusedSubtitleID
    }

    // 삭제 금지: 터치위젯 자막 스크롤에서는 선택 상태만 갱신하고 재생 프레임은 유지해
    // 플레이해드를 가운데 기준으로 고정한다.
    func focusTimelineNavigationWithSelectionOnly(atFrame frame: Int) {
        let totalFrames = nleTimelineDisplay.isCompressed ? timelineTotalFrames : editableTimelineTotalFrames
        guard totalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        let candidateSubtitles = nleTimelineDisplay.isCompressed
            ? timelineSubtitlesOnDrawnTimeline.filter { !$0.isGap }
            : subtitles
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: candidateSubtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            if voiceScriptState.isActive {
                voiceScriptState.selectedSegmentID = nil
            }
            return
        }

        selectedSubtitleID = focusedSubtitleID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = focusedSubtitleID
        }
    }

    func scrubTimelineNavigation(
        toFrame frame: Int,
        finished: Bool,
        timelineIsExpanded: Bool = false,
        avoidEdgeSubtitleSelection: Bool = false,
        bypassesVADSnapping: Bool = false,
        usesGlobalCanvasOverviewSeekThrottle: Bool = false,
        seekCompletionHandler: (@Sendable (Bool) -> Void)? = nil
    ) {
        #if DEBUG
        let measuresScrubStages = EditingLatencyScrubStageProbe.isEnabled
        let scrubStageStarted = measuresScrubStages ? CACurrentMediaTime() : 0
        var scrubStagePreflightEnded = scrubStageStarted
        var scrubStageLiveSurfaceEnded = scrubStageStarted
        var scrubStageSeekDecisionEnded = scrubStageStarted
        var scrubStageSeekDispatchEnded = scrubStageStarted
        #endif
        let beginsTimelineScrub =
            !finished && activeTimelineScrubPreviewFrame == nil
        // ABSOLUTE DEFAULT CONTRACT: every drag input frame drives the active
        // subtitle-editor row, clip segment, subtitle segment (including text),
        // and their containing-frame highlights from this same project frame.
        // Freezing/defering a surface until release is a functional regression,
        // even when it improves a performance number.
        // D3: an intermediate global-canvas overview tick crosses hundreds of
        // subtitle/clip boundaries. `previewTimelinePosition`/`seek` run before
        // the existing overview selection defer (`shouldSyncNavigationSelection`
        // below) and leak root `selectedNLEClipID` and `selectedSubtitleID`.
        // Suppress both root publishes for the duration of this intermediate
        // tick — the leaf playhead still tracks every input. The release tick
        // (`finished`) leaves the flag off so the final selection publishes
        // exactly once through the normal path.
        isDeferringGlobalCanvasOverviewSelectionPublication =
            usesGlobalCanvasOverviewSeekThrottle && !finished
        defer { isDeferringGlobalCanvasOverviewSelectionPublication = false }
        // rev428: the synchronous flag above only gates this call stack. Keep a
        // gesture-persistent flag armed across intermediate overview ticks so
        // delayed async seek / time-observer callbacks stay deferred too. Clear
        // it before the exact release (and on any non-overview transition) so the
        // final selection publishes exactly once through the normal path below.
        if finished {
            isGlobalCanvasOverviewSelectionDeferralActive = false
            isTimelineNavigationSubtitleSelectionDeferralActive = false
        } else {
            isGlobalCanvasOverviewSelectionDeferralActive = usesGlobalCanvasOverviewSeekThrottle
            isTimelineNavigationSubtitleSelectionDeferralActive = true
        }
        flushDeferredPlaybackTimelineCacheInvalidationIfNeeded(reason: "timeline_scrub_started")
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "timeline_scrub_started")
        guard editableTimelineTotalFrames > 0 else {
            seekCompletionHandler?(false)
            return
        }
        let rawFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        // @Published fires objectWillChange in willSet with no equality check, and
        // ContentView is the god object's only observer — so re-writing the same
        // value here invalidated the whole editor tree on every scrub tick. Guard
        // the write (same pattern as syncPlaybackState in ContentViewModel+Playback).
        if bypassesVADSnapping, isPlayheadSnapped {
            isPlayheadSnapped = false
        }
        let targetFrame = bypassesVADSnapping ? rawFrame : snapPlayheadFrameToVAD(rawFrame, timelineIsExpanded: timelineIsExpanded)
        let completedScrubTelemetry: TimelineScrubTelemetrySummary?
        if finished {
            completedScrubTelemetry = timelineNavigationScrubTelemetry.finish(
                finalTargetFrame: targetFrame
            )
        } else {
            timelineNavigationScrubTelemetry.recordIntermediateTick(targetFrame: targetFrame)
            completedScrubTelemetry = nil
        }
        #if DEBUG
        if measuresScrubStages {
            scrubStagePreflightEnded = CACurrentMediaTime()
        }
        #endif
        let preparedTargetState = presentTimelineLiveSurfaceFrame(
            targetFrame: targetFrame,
            finished: finished,
            beginsTimelineScrub: beginsTimelineScrub,
            source: usesGlobalCanvasOverviewSeekThrottle
                ? .globalCanvas
                : .timelineTrackpad
        )
        #if DEBUG
        if measuresScrubStages {
            scrubStageLiveSurfaceEnded = CACurrentMediaTime()
        }
        #endif

        let now = ProcessInfo.processInfo.systemUptime
        let interval =
            TimelineLiveSurfacePresentationPolicy
                .videoPreviewInputDispatchInterval
        let minimumFrameDelta =
            TimelineLiveSurfacePresentationPolicy.videoPreviewInputFrameDelta
        let shouldSeek = timelineNavigationSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval,
            minimumPreviewFrameDelta: minimumFrameDelta
        )
        let exactSeek = PlaybackSeekPolicy.timelineScrubRequiresExactSeek(finished: finished)
        #if DEBUG
        editingLatencyScrubSeekDecisionCount += 1
        #endif
        if !shouldSeek {
            timelineNavigationCoalescedPreviewCount += 1
        }
        #if DEBUG
        let skipsIntermediatePlayerSeek =
            !finished && TimelineScrubDebugPolicy.skipsIntermediatePlayerSeek
        #else
        let skipsIntermediatePlayerSeek = false
        #endif
        // Opt-in release-seek priming (`AISS_RELEASE_SEEK_PRIMING`, default
        // off). The primer only reads the drag's own tick cadence; with the
        // flag off it answers false and this stays the existing code path.
        // A prime never replaces the release: it pre-issues the exact frame the
        // release is predicted to land on, so the terminal seek can reuse a
        // finished decode instead of starting a 210-240 ms one at finger-up.
        let primesTerminalScrubSeek: Bool
        if finished {
            timelineReleaseSeekPrimer.reset()
            primesTerminalScrubSeek = false
        } else if beginsTimelineScrub {
            timelineReleaseSeekPrimer.reset()
            primesTerminalScrubSeek = timelineReleaseSeekPrimer.recordInput(
                frame: targetFrame,
                now: now
            )
        } else {
            primesTerminalScrubSeek = timelineReleaseSeekPrimer.recordInput(
                frame: targetFrame,
                now: now
            )
        }
        let didPerformSeek =
            (shouldSeek || primesTerminalScrubSeek)
            && !skipsIntermediatePlayerSeek
        var releaseSeekCoalescedPreviewCount: Int?
        #if DEBUG
        if measuresScrubStages {
            scrubStageSeekDecisionEnded = CACurrentMediaTime()
        }
        #endif
        #if DEBUG
        if didPerformSeek {
            editingLatencyScrubSeekCompletionCount += 1
        }
        #endif
        if didPerformSeek {
            let coalescedPreviewCount = timelineNavigationCoalescedPreviewCount
            timelineNavigationCoalescedPreviewCount = 0
            if finished {
                releaseSeekCoalescedPreviewCount = coalescedPreviewCount
            }
            seek(
                toFrame: targetFrame,
                exact: exactSeek,
                clearsSelection: false,
                usesScrubCoalescing: !finished,
                finishesScrubCoalescing: finished,
                primesTerminalScrubSeek: primesTerminalScrubSeek,
                preparedTargetState: preparedTargetState,
                completionHandler: seekCompletionHandler
            )
            if !finished {
                timelineNavigationScrubTelemetry.recordIntermediateSeek()
            }
        } else {
            seekCompletionHandler?(false)
        }
        #if DEBUG
        if measuresScrubStages {
            scrubStageSeekDispatchEnded = CACurrentMediaTime()
        }
        #endif
        // Every intermediate navigation tick keeps the root selection stable.
        // The leaf visual transaction above updates the video subtitle,
        // timeline highlight, playhead badge and subtitle editor immediately;
        // release commits the exact final selection once.
        if finished {
            syncTimelineNavigationSelection(
                targetFrame: targetFrame,
                allowEdgeFallback: !avoidEdgeSubtitleSelection
            )
            publishTimelineScrubVisualTransactionEnded(
                currentFrame: targetFrame,
                source: usesGlobalCanvasOverviewSeekThrottle ? .globalCanvas : .timelineTrackpad
            )
        }
        if finished {
            scheduleTimelineScrubReleaseDiagnostics(
                rawFrame: rawFrame,
                targetFrame: targetFrame,
                timelineIsExpanded: timelineIsExpanded,
                bypassesVADSnapping: bypassesVADSnapping,
                exactSeek: exactSeek,
                minimumPreviewInterval: interval,
                minimumFrameDelta: minimumFrameDelta,
                usesGlobalCanvasOverviewSeekThrottle: usesGlobalCanvasOverviewSeekThrottle,
                seekCoalescedPreviewCount: releaseSeekCoalescedPreviewCount,
                completedScrubTelemetry: completedScrubTelemetry
            )
        }
        #if DEBUG
        if measuresScrubStages {
            let finishedUptime = CACurrentMediaTime()
            editingLatencyScrubStageProbe.record(
                preflight: max(0, scrubStagePreflightEnded - scrubStageStarted) * 1_000,
                liveSurface: max(0, scrubStageLiveSurfaceEnded - scrubStagePreflightEnded) * 1_000,
                seekDecision: max(0, scrubStageSeekDecisionEnded - scrubStageLiveSurfaceEnded) * 1_000,
                seekDispatch: max(0, scrubStageSeekDispatchEnded - scrubStageSeekDecisionEnded) * 1_000,
                finalization: max(0, finishedUptime - scrubStageSeekDispatchEnded) * 1_000,
                total: max(0, finishedUptime - scrubStageStarted) * 1_000
            )
        }
        #endif
    }

    /// Performance-critical input-frame fan-out.
    ///
    /// IMPORTANT!! This synchronous call is the sole owner of the current drag
    /// project frame for ruler, waveform, clips, subtitle blocks/text, active
    /// editor and selection/highlight. `scrubTimelineNavigation` immediately
    /// hands the same `targetFrame` to the AVPlayer scrub queue before returning
    /// from this input callback. Never split either side into release-only work.
    private func presentTimelineLiveSurfaceFrame(
        targetFrame: Int,
        finished: Bool,
        beginsTimelineScrub: Bool,
        source: ActiveSubtitleVisualTransactionSource
    ) -> VideoPresentationState {
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        let activeSubtitleIDBeforePresentation = lastPlaybackActiveSubtitleID
        let targetState = previewTimelinePosition(toFrame: targetFrame)
        guard beginsTimelineScrub else { return targetState }
        let boundaryTransactionAlreadyPublished =
            activeSubtitleIDBeforePresentation != lastPlaybackActiveSubtitleID
        guard !boundaryTransactionAlreadyPublished else {
            // The exact input frame already published the lightweight
            // boundary overlay through syncPlaybackActiveSubtitleIfNeeded.
            // Publishing a second "started" row here made selection/highlight
            // process the same finger sample twice.
            return targetState
        }

        // UIKit sends `.began` before the first moving `.changed` frame. When
        // touch-down remains inside the current subtitle, the boundary sync
        // emits no transaction, so pre-arm the lightweight dynamic overlay.
        publishTimelineScrubVisualTransactionStarted(
            currentFrame: targetFrame,
            source: source
        )
        return targetState
    }

    /// Release diagnostics are not part of the visible commit. Queue their
    /// dictionary construction after the exact final frame, selection and
    /// retained-surface transaction return from the input callback so they do
    /// not consume the 240 Hz Tier-A budget.
    private func scheduleTimelineScrubReleaseDiagnostics(
        rawFrame: Int,
        targetFrame: Int,
        timelineIsExpanded: Bool,
        bypassesVADSnapping: Bool,
        exactSeek: Bool,
        minimumPreviewInterval: TimeInterval,
        minimumFrameDelta: Int,
        usesGlobalCanvasOverviewSeekThrottle: Bool,
        seekCoalescedPreviewCount: Int?,
        completedScrubTelemetry: TimelineScrubTelemetrySummary?
    ) {
        guard shouldEmitAutomationLog else { return }
        let logger = automationLogger
        DispatchQueue.main.async {
            let previewSeekProfile = usesGlobalCanvasOverviewSeekThrottle
                ? "global_canvas_overview"
                : "default"
            let minimumPreviewIntervalMS = Int(
                (minimumPreviewInterval * 1_000).rounded()
            )
            if let seekCoalescedPreviewCount {
                logger(
                    "timeline_drag_preview_updated",
                    [
                        "raw_frame": .int(rawFrame),
                        "target_frame": .int(targetFrame),
                        "finished": .bool(true),
                        "timeline_is_expanded": .bool(timelineIsExpanded),
                        "bypasses_vad_snapping": .bool(bypassesVADSnapping),
                        "preview_frame_active": .bool(false),
                        "will_seek": .bool(true),
                        "seek_coalesced": .bool(false),
                        "coalesced_preview_count": .int(seekCoalescedPreviewCount),
                        "exact_seek": .bool(exactSeek),
                        "minimum_preview_interval_ms": .int(minimumPreviewIntervalMS),
                        "minimum_preview_frame_delta": .int(minimumFrameDelta),
                        "preview_seek_profile": .string(previewSeekProfile),
                        "document_commit_count": .int(0),
                        "autosave_count": .int(0),
                        "undo_record_count": .int(0),
                        "index_rebuild_count": .int(0),
                        "video_decode_count": .int(0),
                        "cut_analysis_count": .int(0)
                    ]
                )
                logger(
                    "timeline_drag_seek_performed",
                    [
                        "target_frame": .int(targetFrame),
                        "finished": .bool(true),
                        "exact_seek": .bool(exactSeek),
                        "bypasses_vad_snapping": .bool(bypassesVADSnapping),
                        "coalesced_preview_count": .int(seekCoalescedPreviewCount),
                        "minimum_preview_interval_ms": .int(minimumPreviewIntervalMS),
                        "minimum_preview_frame_delta": .int(minimumFrameDelta),
                        "preview_seek_profile": .string(previewSeekProfile)
                    ]
                )
            }
            if let completedScrubTelemetry {
                logger(
                    "timeline_drag_preview_batch_flushed",
                    [
                        "intermediate_tick_count": .int(completedScrubTelemetry.intermediateTickCount),
                        "intermediate_seek_count": .int(completedScrubTelemetry.intermediateSeekCount),
                        "intermediate_coalesced_count": .int(completedScrubTelemetry.intermediateCoalescedCount),
                        "first_target_frame": .int(completedScrubTelemetry.firstTargetFrame),
                        "last_target_frame": .int(completedScrubTelemetry.lastTargetFrame),
                        "minimum_target_frame": .int(completedScrubTelemetry.minimumTargetFrame),
                        "maximum_target_frame": .int(completedScrubTelemetry.maximumTargetFrame),
                        "final_target_frame": .int(completedScrubTelemetry.finalTargetFrame),
                        "replaced_diagnostic_record_count": .int(
                            completedScrubTelemetry.replacedDiagnosticRecordCount
                        ),
                        "document_commit_count": .int(0),
                        "autosave_count": .int(0),
                        "undo_record_count": .int(0)
                    ]
                )
            }
            logger(
                "timeline_navigation_scrubbed",
                ["target_frame": .int(targetFrame)]
            )
        }
    }

    private func snapPlayheadFrameToVAD(_ frame: Int, timelineIsExpanded: Bool) -> Int {
        guard editorInterfaceSettings.enableMagnetSnapping else {
            if isPlayheadSnapped {
                isPlayheadSnapped = false
            }
            return frame
        }
        let fps = videoState.totalFrames > 0 ? videoState.normalizedFPS : 30
        let threshold = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: fps,
            timelineIsExpanded: timelineIsExpanded,
            totalFrames: editableTimelineTotalFrames,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )

        let bestSnapFrame = cachedPlayheadSnapCandidateIndex(fps: fps)
            .nearestFrame(to: frame, threshold: threshold)
            ?? frame

        let snapped = (bestSnapFrame != frame)
        if snapped,
           !isPlayheadSnapped,
           editorInterfaceSettings.trackpadHapticsEnabled {
            // The shared prepared generator fires in this exact input callback;
            // an async freshly allocated generator lagged behind the magnetic
            // frame and often produced no perceptible tick on device.
            EditorHaptics.triggerMediumFeedback()
        }
        if isPlayheadSnapped != snapped {
            isPlayheadSnapped = snapped
        }
        return bestSnapFrame
    }

    private func cachedPlayheadSnapCandidateIndex(fps: Double) -> PlayheadSnapCandidateIndex {
        flushDeferredPlayheadSnapCandidateRefreshIfNeeded(reason: "snap_candidate_lookup")
        let signature = PlayheadSnapCandidateIndex.Signature(
            subtitleFingerprint: subtitleSourceRevision,
            speechRangeFingerprint: waveformSpeechRangesRevision,
            clipBoundaryFingerprint: nleTimelineClipsRevision,
            cutCandidateFingerprint: timelineCutBoundaryCandidatesRevision,
            transitionFingerprint: nleClipTransitionsRevision,
            fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        )
        if let cached = playheadSnapCandidateCache,
           cached.signature == signature {
            return cached.index
        }
        let magneticCutCandidates = timelineMagneticCutBoundaryCandidates()
        let index = PlayheadSnapCandidateIndex.make(
            speechRanges: waveformSpeechRanges,
            subtitles: subtitles,
            // Projected clip starts/ends are part of the ephemeral transition
            // candidate store. Passing canonical clips here would reintroduce
            // stale pre-dissolve boundaries after the project shortens.
            nleClips: nleClipTransitions.isEmpty ? nleTimelineClips : [],
            cutCandidates: magneticCutCandidates.candidates,
            fps: fps
        )
        playheadSnapCandidateCache = PlayheadSnapCandidateCache(
            signature: signature,
            index: index
        )
        return index
    }

    func prewarmPlayheadSnapCandidateCacheForProjectLoad() {
        _ = cachedPlayheadSnapCandidateIndex(fps: videoState.normalizedFPS)
    }

    /// Touch-down barrier for timeline navigation. Every immutable lookup used
    /// by a drag is built before the first movement sample, then retained by
    /// the view model for the entire gesture. Waveform peaks are already held
    /// by `waveformPeaks`; this prepares subtitle, clip, and snap indexes.
    func prepareTimelineNavigationMemorySnapshot() {
        let timeline = timelineDerivedState()
        _ = timeline.displayedSubtitleFrameIndex
        _ = timeline.timelineSubtitleFrameIndex
        _ = timeline.timelineSubtitles
        if nleTimelineClips.count > 1, nleSyncedClipIndex == nil {
            nleSyncedClipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(
                clips: nleTimelineDrawnClips
            )
        }
        if editorInterfaceSettings.enableMagnetSnapping {
            _ = cachedPlayheadSnapCandidateIndex(fps: videoState.normalizedFPS)
        }
    }

}
