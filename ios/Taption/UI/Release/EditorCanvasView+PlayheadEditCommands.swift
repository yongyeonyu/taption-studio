import Foundation
import TaptionCoreEngine

nonisolated enum NLEClipKeyboardEditPolicy {
    nonisolated struct TrimResolution: Equatable, Sendable {
        let edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
        let frameDelta: Int
    }

    static func trimResolution(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        playheadFrame: Int,
        clipStartFrame: Int,
        clipEndFrame: Int
    ) -> TrimResolution? {
        let boundaryFrame: Int
        let direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection
        switch edge {
        case .leading:
            guard playheadFrame < clipEndFrame else { return nil }
            boundaryFrame = clipStartFrame
            direction = playheadFrame > boundaryFrame ? .shorten : .lengthen
        case .trailing:
            guard playheadFrame > clipStartFrame else { return nil }
            boundaryFrame = clipEndFrame
            direction = playheadFrame < boundaryFrame ? .shorten : .lengthen
        }
        let frameDelta = abs(playheadFrame - boundaryFrame)
        guard frameDelta > 0 else { return nil }
        return TrimResolution(
            edge: edge,
            direction: direction,
            frameDelta: frameDelta
        )
    }

    static func moveTargetIndex(
        sourceIndex: Int,
        clipCount: Int,
        offset: Int
    ) -> Int? {
        let targetIndex = sourceIndex + offset
        return (0..<clipCount).contains(targetIndex) ? targetIndex : nil
    }
}

extension EditorCanvasView {
    var playheadExactClipMergeFrame: Int? {
        guard timelineSliceEditTarget == .clip else {
            return nil
        }
        return NLEClipCutBoundaryMergeDisplayPolicy.exactMergeEligibleSeamFrame(
            at: videoState.currentFrame,
            clips: nleTimelineClips,
            transitions: nleClipTransitions
        )
    }

    // Owner feature: transport "scissors" button. Cuts at the playhead — an NLE
    // clip or a subtitle segment — from the selected lane.
    var playheadSliceEnabled: Bool {
        if timelineSliceEditTarget == .clip,
           playheadTransitionPair != nil {
            return false
        }
        if playheadExactClipMergeFrame != nil {
            return true
        }
        return EditorPlayheadSliceActionPolicy.resolve(
            configuredTarget: timelineSliceEditTarget,
            isVideoLoaded: isVideoLoaded,
            hasClipAtPlayhead: nleClipID(spanningPlayhead: videoState.currentFrame) != nil,
            hasSubtitleAtPlayhead: subtitleID(spanningPlayhead: videoState.currentFrame) != nil
                || playheadVacancy(forSplit: true) != nil
        ).isEnabled
    }

    func performPlayheadSlice() {
        // Review A2: the split scrim leaves the transport hittable — a
        // scissors press must not replace the open draft or cut under the
        // modal (the keyboard shortcut already guards exactly this).
        guard pendingSubtitleSplitDraft == nil else { return }
        let frame = videoState.currentFrame
        HelpPracticeSignalLedger.shared.recordEdit(source: "transport_scissors")
        switch timelineSliceEditTarget {
        case .clip:
            guard playheadTransitionPair == nil else { return }
            if let mergeFrame = playheadExactClipMergeFrame {
                deleteNLEClipCutBoundary(atSeamFrame: mergeFrame, toleranceFrames: 0)
                return
            }
            guard let clipID = nleClipID(spanningPlayhead: frame) else { return }
            _ = requestNLEClipSplitFromPlayhead(
                clipID: clipID,
                playheadFrame: frame,
                source: "transport_scissors"
            )
        case .subtitle:
            if let segmentID = subtitleID(spanningPlayhead: frame) {
                requestSubtitleSplit(segmentID: segmentID, splitFrame: frame)
            } else if let gap = playheadVacancy(forSplit: true) {
                requestSilencePlayheadAdd(silence: gap, playheadFrame: frame)
            }
        }
    }

    // Owner 2026-07-25: transport "eraser" menu right of the scissors. Deletes
    // the segment the playhead is on — an NLE clip segment or a subtitle
    // segment — by wiring the existing delete commands only
    // (ContentViewModel+NLEClipDeletion via onDeleteNLEClipFromVideoPlayer,
    // and the existing subtitle row delete via requestSubtitleDelete).
    var playheadEraseResolution: EditorPlayheadEraseActionPolicy.Resolution {
        EditorPlayheadEraseActionPolicy.resolve(
            isVideoLoaded: isVideoLoaded,
            clipCount: nleTimelineClips.count,
            hasClipAtPlayhead: nleClipID(spanningPlayhead: videoState.currentFrame) != nil,
            hasSubtitleAtPlayhead: subtitleID(spanningPlayhead: videoState.currentFrame) != nil
                || playheadVacancy(forSplit: false) != nil
        )
    }

    var playheadTransitionPair: NLEClipTransitionPair? {
        nleClipTransitionPair(at: videoState.currentFrame)
    }

    func nleClipTransitionPair(at frame: Int) -> NLEClipTransitionPair? {
        nleClipTransitionProjection?.overlaps.first(where: {
            $0.timelineStartFrame <= frame
                && frame < $0.timelineEndFrame
        })?.transition.pair
    }

    func performPlayheadEraseClip() {
        // Same modal guard as the scissors: the split scrim leaves the
        // transport hittable, so an erase must not fire under the modal.
        guard pendingSubtitleSplitDraft == nil else { return }
        HelpPracticeSignalLedger.shared.recordEdit(source: "transport_eraser_clip")
        if let pair = playheadTransitionPair {
            selectedNLEClipTransitionPair = nil
            onDeleteNLEClipTransition(pair)
            return
        }
        let frame = videoState.currentFrame
        guard playheadEraseResolution.isClipDeleteEnabled,
              nleClipID(spanningPlayhead: frame) != nil else { return }
        // Focus + select the playhead-synced clip first so the reused focused
        // deletion command (ContentViewModel+NLEClipDeletion) targets the clip
        // the playhead is on, never a stale selection elsewhere.
        focusClipSliceEditTarget(playheadFrame: frame, source: "transport_eraser_clip")
        onDeleteNLEClipFromVideoPlayer()
    }

    func performPlayheadEraseSubtitle() {
        guard pendingSubtitleSplitDraft == nil else { return }
        HelpPracticeSignalLedger.shared.recordEdit(source: "transport_eraser_subtitle")
        let frame = videoState.currentFrame
        guard playheadEraseResolution.isSubtitleDeleteEnabled else { return }
        guard let segmentID = subtitleID(spanningPlayhead: frame) else {
            if let gap = playheadVacancy(forSplit: false) {
                focusSubtitleSliceEditTarget(source: "transport_eraser_subtitle")
                onDeleteSilenceSegment(gap)
            }
            return
        }
        // Mirror the existing trackpad subtitle-delete flow exactly.
        focusSubtitleSliceEditTarget(source: "transport_eraser_subtitle")
        requestSubtitleDelete(
            segmentID: segmentID,
            source: "transport_eraser",
            requiresSelection: false
        )
    }

    func handleNLEClipKeyboardCommand(_ command: NLEClipKeyboardCommand) {
        guard pendingSubtitleSplitDraft == nil,
              pendingSubtitleMergeProposal == nil,
              pendingNLEClipMergeProposal == nil,
              isVideoLoaded,
              timelineTotalFrames > 0 else {
            return
        }

        let playheadFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: timelineTotalFrames
        )
        switch command {
        case .splitAtPlayhead:
            _ = performPlayheadSliceGestureAction(
                .clipSplit,
                playheadFrame: playheadFrame,
                source: "hardware_keyboard_command_b"
            )
        case .trimLeadingToPlayhead:
            trimSelectedNLEClipEdgeToPlayhead(
                .leading,
                playheadFrame: playheadFrame
            )
        case .trimTrailingToPlayhead:
            trimSelectedNLEClipEdgeToPlayhead(
                .trailing,
                playheadFrame: playheadFrame
            )
        case .movePrevious:
            moveSelectedNLEClipByKeyboard(offset: -1)
        case .moveNext:
            moveSelectedNLEClipByKeyboard(offset: 1)
        }
    }

    private func trimSelectedNLEClipEdgeToPlayhead(
        _ edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        playheadFrame: Int
    ) {
        guard let selectedNLEClipID,
              let clip = nleTimelineClips.first(where: { $0.id == selectedNLEClipID }) else {
            return
        }
        guard let resolution = NLEClipKeyboardEditPolicy.trimResolution(
            edge: edge,
            playheadFrame: playheadFrame,
            clipStartFrame: clip.timelineStartFrame,
            clipEndFrame: clip.timelineEndFrame
        ) else { return }
        _ = requestSelectedNLEClipAdjustment(
            edge: resolution.edge,
            direction: resolution.direction,
            frameDelta: resolution.frameDelta
        )
    }

    private func moveSelectedNLEClipByKeyboard(offset: Int) {
        guard let selectedNLEClipID else { return }
        let sameTrack = nleTimelineClips
            .filter { $0.kind == .video || $0.timelineTrackType == "video" }
            .sorted {
                if $0.timelineStartFrame == $1.timelineStartFrame {
                    return $0.order < $1.order
                }
                return $0.timelineStartFrame < $1.timelineStartFrame
            }
        guard let sourceIndex = sameTrack.firstIndex(where: { $0.id == selectedNLEClipID }) else {
            return
        }
        guard let targetIndex = NLEClipKeyboardEditPolicy.moveTargetIndex(
            sourceIndex: sourceIndex,
            clipCount: sameTrack.count,
            offset: offset
        ) else { return }
        _ = onMoveNLEClip(selectedNLEClipID, targetIndex)
    }

    private func nleClipID(spanningPlayhead frame: Int) -> String? {
        guard !nleClipTransitions.isEmpty else {
            return nleTimelineClips.first {
                $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame
            }?.id
        }
        return nleClipTransitionProjection?.clips.first {
            $0.timelineStartFrame <= frame && frame < $0.timelineEndFrame
        }?.clip.id
    }

    private func playheadVacancy(forSplit: Bool) -> SubtitleSegment? {
        EditorPlayheadEraseActionPolicy.vacancy(
            in: timelineSubtitles, frame: videoState.currentFrame,
            fps: videoState.normalizedFPS, forSplit: forSplit
        )
    }

    private func subtitleID(spanningPlayhead frame: Int) -> UUID? {
        let fps = videoState.normalizedFPS
        return timelineSubtitles.first { segment in
            guard !segment.isGap else { return false }
            let start = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let end = max(start + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest))
            return start <= frame && frame < end
        }?.id
    }
}
