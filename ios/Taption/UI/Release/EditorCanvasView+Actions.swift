import SwiftUI

extension EditorCanvasView {
    func selectSubtitleFromEditor(_ segmentID: UUID) {
        cancelVoiceInputPanels()
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .editorSelection
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = "editor-select:\(segmentID.uuidString):\(UUID().uuidString)"
        onSelectSubtitleWithPlayhead(segmentID, nil)
    }

    func scrubGlobalCanvasTimelineNavigation(toFrame frame: Int, finished: Bool) {
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .globalCanvas
        // CORE UX: global canvas drag and touch-widget drag must stay on the same navigation path.
        // 삭제 금지 - touching on this surface should also keep playhead and selection synchronized,
        // with edge behavior matching touch-widget playhead scrubs.
        timelineSelectionFocusToken = nil
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            false,
            false
        )
    }

    func scrubTrackpadPlayheadTimelineNavigation(toFrame frame: Int, finished: Bool) {
        timelineNavigationFocusFrame = frame
        subtitleEditorScrollFollowSource = .timelineTrackpad
        // 삭제 금지: 현재 터치 위젯 드래그 시나리오는 이 경로가 정답이다.
        // 드래그 중에는 플레이헤드가 따라오고, 사용자가 기대하는 현재 iPad UX와 일치한다.
        onScrubTimelineNavigationToFrame(
            frame,
            finished,
            !timelineZoomState.isFitToView,
            true,
            true
        )
    }

    func handleTimelineUserNavigationStarted() {
        timelineSelectionFocusToken = nil
        timelineSelectionFollowBehavior = .center
        timelineNavigationFocusFrame = nil
        subtitleEditorScrollFollowSource = .none
        onPausePlaybackForTimelineInteraction()
    }

    func updateTrackpadSliceVisualOffset(_ offsetY: CGFloat) {
        let nextOffsetY = offsetY
        if nextOffsetY != 0, trackpadSliceVisualOffsetY == 0 {
            handleTimelineUserNavigationStarted()
            onPausePlaybackForTimelineInteraction()
        }
        trackpadSliceVisualOffsetY = nextOffsetY
        
        let isActive = nextOffsetY != 0
        isPlayheadSliceDragActive = isActive
        isPlayheadMovementVisualActive = isActive
    }

    func cancelPendingSliceDraftInteractions() {
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        trackpadSliceVisualOffsetY = 0
        isPlayheadSliceDragActive = false
        isPlayheadMovementVisualActive = false
    }

    func requestTrackpadTwoFingerSlice() {
        guard isVideoLoaded, timelineTotalFrames > 0 else { return }
        if trackpadSliceVisualOffsetY <= -34 {
            let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
            if let targets = resolvePlayheadSliceTargets(
                timelineSubtitles: timelineSubtitles,
                playheadFrame: playheadFrame,
                fps: videoState.normalizedFPS
            ) {
                if let slice = targets.slice {
                    requestSubtitleDelete(segmentID: slice.segmentID)
                } else if let silence = targets.silence {
                    requestSubtitleDelete(segmentID: silence.silenceSegment.id)
                }
            }
            trackpadSliceVisualOffsetY = 0
            isPlayheadSliceDragActive = false
            isPlayheadMovementVisualActive = false
            return
        }

        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: timelineTotalFrames)
        guard let targets = resolvePlayheadSliceTargets(
            timelineSubtitles: timelineSubtitles,
            playheadFrame: playheadFrame,
            fps: videoState.normalizedFPS
        ) else {
            return
        }
        onPausePlaybackForTimelineInteraction()
        if let slice = targets.slice {
            requestSubtitleSplit(segmentID: slice.segmentID, splitFrame: slice.splitFrame)
        } else if let silence = targets.silence {
            requestSilencePlayheadAdd(
                silence: silence.silenceSegment,
                playheadFrame: silence.playheadFrame
            )
        }
    }

    func requestSubtitleSplit(segmentID: UUID, splitFrame: Int) {
        guard let segment = timelineSubtitles.first(where: { $0.id == segmentID && !$0.isGap }) else { return }
        handleTimelineUserNavigationStarted()
        cancelVoiceInputPanels()
        onSelectSubtitle(segmentID)
        timelineSelectionFocusToken = nil
        editorMode = .normal(selectedID: segmentID)
        pendingVideoFrameJumpDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleSplitDraft = SubtitleSplitDraftState(
            segment: segment,
            splitFrame: splitFrame,
            fps: videoState.normalizedFPS
        )
    }

    func requestSubtitleDelete(segmentID: UUID) {
        if timelineSubtitles.contains(where: { $0.id == segmentID && $0.isGap }) {
            onDeleteSubtitleRow(segmentID)
            return
        }
        guard let selectedSubtitleID, selectedSubtitleID == segmentID else { return }
        onDeleteSubtitleRow(segmentID)
    }
}
