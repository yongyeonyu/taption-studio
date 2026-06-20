import Foundation
import AVFoundation
import UIKit

extension ContentViewModel {
    func togglePlayback(preservingSubtitleSelection: Bool = false) {
        guard player != nil else { return }
        if isPlaying {
            preservesSelectedSubtitleDuringPlaybackSync = false
            preservesSelectedSubtitleAfterPlaybackStopsUntil = 0
            playbackController.pause()
            setPlaybackActive(false)
        } else {
            // A stale scrub preview frame can pin the timeline even after playback resumes.
            activeTimelineScrubPreviewFrame = nil
            preservesSelectedSubtitleDuringPlaybackSync = false
            preservesSelectedSubtitleAfterPlaybackStopsUntil = 0
            pendingPlaybackSelectionOverride = nil
            selectedSubtitleID = nil
            playbackController.play()
            setPlaybackActive(true)
        }
        logAutomation(
            "video_playback_toggled",
            fields: [
                "is_playing": .bool(isPlaying),
                "requested_preserves_selected_subtitle": .bool(preservingSubtitleSelection),
                "preserves_selected_subtitle": .bool(preservesSelectedSubtitleDuringPlaybackSync)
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
        playbackController.pause()
        setPlaybackActive(false)
        logAutomation(
            "video_playback_paused_for_timeline_interaction",
            fields: ["display_fps": .int(PlaybackRefreshClock.supportedDisplayFPS())]
        )
    }

    func seekZero() {
        seek(to: 0, exact: true)
        logAutomation("video_seek_zero", fields: ["target_sec": .double(0)])
    }

    func scrubWaveform(
        toFrame frame: Int,
        finished: Bool,
        timelineIsExpanded: Bool = false,
        preservesSubtitleSelection: Bool = false
    ) {
        guard editableTimelineTotalFrames > 0 else { return }
        let rawFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        let targetFrame = snapPlayheadFrameToVAD(rawFrame, timelineIsExpanded: timelineIsExpanded)
        guard targetFrame != videoState.currentFrame || finished else { return }
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        if !preservesSubtitleSelection {
            selectedSubtitleID = nil
        }
        previewTimelinePosition(
            toFrame: targetFrame,
            preservesSubtitleSelection: preservesSubtitleSelection
        )
        let now = ProcessInfo.processInfo.systemUptime
        let interval = timelineIsExpanded
            ? TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
                videoDuration: videoState.durationFrameTime,
                isTimelineExpanded: timelineIsExpanded
            )
            : 0
        guard waveformSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        ) else {
            return
        }
        seek(
            toFrame: targetFrame,
            exact: PlaybackSeekPolicy.timelineScrubRequiresExactSeek(finished: finished),
            clearsSelection: !preservesSubtitleSelection,
            preservesSubtitleSelection: preservesSubtitleSelection
        )
        if finished {
            logAutomation(
                "timeline_waveform_scrubbed",
                fields: [
                    "target_frame": .int(targetFrame),
                    "preserves_subtitle_selection": .bool(preservesSubtitleSelection)
                ]
            )
        }
    }

    func focusTimelineNavigation(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
            frame: targetFrame,
            fps: videoState.normalizedFPS
        ) else {
            selectedSubtitleID = nil
            return
        }

        guard let focusedSubtitle = subtitles.first(where: { $0.id == focusedSubtitleID }) else {
            selectedSubtitleID = focusedSubtitleID
            return
        }

        let segmentStartFrame = FrameClockSync.segmentFrameRange(
            for: focusedSubtitle,
            fps: videoState.normalizedFPS
        ).lowerBound

        if selectedSubtitleID != focusedSubtitleID || videoState.currentFrame != segmentStartFrame {
            selectSubtitleAndSyncPlayback(focusedSubtitleID)
            return
        }

        selectedSubtitleID = focusedSubtitleID
    }

    // 삭제 금지: 터치위젯 자막 스크롤에서는 선택 상태만 갱신하고 재생 프레임은 유지해
    // 플레이해드를 가운데 기준으로 고정한다.
    func focusTimelineNavigationWithSelectionOnly(atFrame frame: Int) {
        guard editableTimelineTotalFrames > 0 else { return }
        let targetFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        guard let focusedSubtitleID = SubtitleTimelineNavigationFocus.focusedSubtitleID(
            in: subtitles,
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
        isTrackpadPlayheadScrub: Bool = false,
        preservesSubtitleSelection: Bool = false
    ) {
        guard editableTimelineTotalFrames > 0 else { return }
        let rawFrame = FrameClockSync.clampedFrame(frame, totalFrames: editableTimelineTotalFrames)
        if isTrackpadPlayheadScrub {
            isPlayheadSnapped = false
        }
        let targetFrame = isTrackpadPlayheadScrub ? rawFrame : snapPlayheadFrameToVAD(rawFrame, timelineIsExpanded: timelineIsExpanded)
        activeTimelineScrubPreviewFrame = finished ? nil : targetFrame
        previewTimelinePosition(
            toFrame: targetFrame,
            preservesSubtitleSelection: preservesSubtitleSelection
        )

        let now = ProcessInfo.processInfo.systemUptime
        let interval = TimelineScrubSeekPerformancePolicy.minimumPreviewInterval(
            videoDuration: videoState.durationFrameTime,
            isTimelineExpanded: timelineIsExpanded
        )
        let shouldSeek = timelineNavigationSeekCoalescer.shouldSeek(
            frame: targetFrame,
            finished: finished,
            now: now,
            minimumPreviewInterval: interval
        )
        if shouldSeek {
            seek(
                toFrame: targetFrame,
                exact: PlaybackSeekPolicy.timelineScrubRequiresExactSeek(finished: finished),
                clearsSelection: false,
                preservesSubtitleSelection: preservesSubtitleSelection
            )
        }
        if !preservesSubtitleSelection {
            syncTimelineNavigationSelection(
                targetFrame: targetFrame,
                allowEdgeFallback: !avoidEdgeSubtitleSelection
            )
        }
        if finished {
            logAutomation(
                "timeline_navigation_scrubbed",
                fields: [
                    "target_frame": .int(targetFrame),
                    "preserves_subtitle_selection": .bool(preservesSubtitleSelection)
                ]
            )
        }
    }

    private func snapPlayheadFrameToVAD(_ frame: Int, timelineIsExpanded: Bool) -> Int {
        guard editorInterfaceSettings.enableMagnetSnapping else {
            isPlayheadSnapped = false
            return frame
        }
        let fps = videoState.totalFrames > 0 ? videoState.normalizedFPS : 30
        let threshold = SubtitleBoundarySnapping.playheadSnapThresholdFrames(
            fps: fps,
            timelineIsExpanded: timelineIsExpanded,
            totalFrames: editableTimelineTotalFrames,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )

        var bestSnapFrame = frame
        var bestDistance = Int.max

        for range in waveformSpeechRanges {
            let startFrame = FrameClockSync.frame(for: range.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: range.end, fps: fps, mode: .nearest)

            let distToStart = abs(frame - startFrame)
            if distToStart <= threshold && distToStart < bestDistance {
                bestSnapFrame = startFrame
                bestDistance = distToStart
            }

            let distToEnd = abs(frame - endFrame)
            if distToEnd <= threshold && distToEnd < bestDistance {
                bestSnapFrame = endFrame
                bestDistance = distToEnd
            }
        }

        for sub in subtitles {
            let startFrame = FrameClockSync.frame(for: sub.start, fps: fps, mode: .nearest)
            let endFrame = FrameClockSync.frame(for: sub.end, fps: fps, mode: .nearest)

            let distToStart = abs(frame - startFrame)
            if distToStart <= threshold && distToStart < bestDistance {
                bestSnapFrame = startFrame
                bestDistance = distToStart
            }

            let distToEnd = abs(frame - endFrame)
            if distToEnd <= threshold && distToEnd < bestDistance {
                bestSnapFrame = endFrame
                bestDistance = distToEnd
            }
        }

        if bestSnapFrame != frame && bestSnapFrame != videoState.currentFrame {
            DispatchQueue.main.async {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            }
        }

        isPlayheadSnapped = (bestSnapFrame != frame)
        return bestSnapFrame
    }
}
