import Foundation

extension ContentViewModel {
    func nleTimelineGapCleanupPreview(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    @discardableResult
    func applyNLETimelineGapCleanup(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterDeletingTimelineRange(
            deletingStartTime: deletingStartTime,
            deletingEndTime: deletingEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        let subtitleCountBeforeRangeDelete = subtitles.count
        subtitles = subtitleResult.segments
        logNLESubtitleMutation(reason: "timeline_range_delete", before: subtitleCountBeforeRangeDelete)
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        waveformSpeechRanges = speechRangeResult.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return NLETimelineGapCleanupResult(
            removedRealSubtitleCount: subtitleResult.removedRealSubtitleCount,
            shiftedSubtitleCount: subtitleResult.shiftedSubtitleCount,
            removedSpeechRangeCount: speechRangeResult.removedSpeechRangeCount,
            shiftedSpeechRangeCount: speechRangeResult.shiftedSpeechRangeCount
        )
    }

    func recalculatedSubtitlesAfterDeletingTimelineRange(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentSubtitles: [SubtitleSegment]
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        guard deletingEndTime > deletingStartTime, removedDuration > 0 else {
            return (currentSubtitles, 0, 0)
        }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let deletingStartFrame = max(
            0,
            FrameClockSync.frame(for: deletingStartTime, fps: fps, mode: .nearest)
        )
        let removedFrames = max(
            1,
            FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        )
        // Use the duration-derived end so seconds rounding cannot make subtitle
        // cleanup disagree with the exact clip interval that is collapsed.
        return recalculatedSubtitlesAfterRippleTrimmingTimelineRange(
            deletingStartFrame: deletingStartFrame,
            deletingEndFrame: deletingStartFrame + removedFrames,
            from: currentSubtitles
        )
    }

    func recalculatedSubtitlesAfterRippleTrimmingTimelineRange(
        deletingStartFrame: Int,
        deletingEndFrame: Int,
        from currentSubtitles: [SubtitleSegment],
        minimumFrameCount: Int = 1
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        let removedFrames = max(0, deletingEndFrame - deletingStartFrame)
        guard removedFrames > 0 else {
            return (currentSubtitles, 0, 0)
        }

        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let minimumFrames = max(1, minimumFrameCount)
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0

        for segment in currentSubtitles {
            let startFrame = max(
                0,
                FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            )
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            )

            if endFrame <= deletingStartFrame {
                updated.append(segment)
                continue
            }

            if startFrame >= deletingEndFrame {
                updated.append(
                    segment.updatingTiming(
                        startFrame: max(0, startFrame - removedFrames),
                        endFrame: max(1, endFrame - removedFrames),
                        fps: fps
                    )
                )
                shiftedSubtitleCount += 1
                continue
            }

            // Collapse the removed timeline interval. A subtitle wholly inside
            // it disappears; a subtitle crossing either edge keeps only the
            // surviving duration, and a subtitle spanning both edges shortens
            // by exactly the removed frame count.
            let retainedStartFrame = startFrame < deletingStartFrame
                ? startFrame
                : deletingStartFrame
            let retainedEndFrame = endFrame > deletingEndFrame
                ? endFrame - removedFrames
                : deletingStartFrame
            guard retainedEndFrame - retainedStartFrame >= minimumFrames else {
                if !segment.isGap {
                    removedRealSubtitleCount += 1
                }
                continue
            }

            updated.append(
                segment.updatingTiming(
                    startFrame: retainedStartFrame,
                    endFrame: retainedEndFrame,
                    fps: fps
                )
            )
            shiftedSubtitleCount += 1
        }

        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
        )
    }

    func recalculatedSpeechRangesAfterDeletingTimelineRange(
        deletingStartTime: TimeInterval,
        deletingEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard deletingEndTime > deletingStartTime, removedDuration > 0 else {
            return (currentRanges, 0, 0)
        }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let deletingStartFrame = max(
            0,
            FrameClockSync.frame(for: deletingStartTime, fps: fps, mode: .nearest)
        )
        let removedFrames = max(
            1,
            FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        )
        return recalculatedSpeechRangesAfterRippleTrimmingTimelineRange(
            deletingStartFrame: deletingStartFrame,
            deletingEndFrame: deletingStartFrame + removedFrames,
            from: currentRanges
        )
    }

    func recalculatedSpeechRangesAfterRippleTrimmingTimelineRange(
        deletingStartFrame: Int,
        deletingEndFrame: Int,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        let removedFrames = max(0, deletingEndFrame - deletingStartFrame)
        guard removedFrames > 0 else {
            return (currentRanges, 0, 0)
        }

        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0

        for range in currentRanges {
            let startFrame = max(
                0,
                FrameClockSync.frame(for: range.start, fps: fps, mode: .nearest)
            )
            let endFrame = max(
                startFrame + 1,
                FrameClockSync.frame(for: range.end, fps: fps, mode: .nearest)
            )

            if endFrame <= deletingStartFrame {
                updated.append(range)
                continue
            }

            if startFrame >= deletingEndFrame {
                updated.append(
                    WaveformSpeechRange(
                        start: FrameClockSync.time(for: startFrame - removedFrames, fps: fps),
                        end: FrameClockSync.time(for: endFrame - removedFrames, fps: fps)
                    )
                )
                shiftedSpeechRangeCount += 1
                continue
            }

            let retainedStartFrame = startFrame < deletingStartFrame
                ? startFrame
                : deletingStartFrame
            let retainedEndFrame = endFrame > deletingEndFrame
                ? endFrame - removedFrames
                : deletingStartFrame
            guard retainedEndFrame > retainedStartFrame else {
                removedSpeechRangeCount += 1
                continue
            }

            updated.append(
                WaveformSpeechRange(
                    start: FrameClockSync.time(for: retainedStartFrame, fps: fps),
                    end: FrameClockSync.time(for: retainedEndFrame, fps: fps)
                )
            )
            shiftedSpeechRangeCount += 1
        }

        return (
            snapAndMergeSpeechRanges(from: updated, fps: fps),
            removedSpeechRangeCount,
            shiftedSpeechRangeCount
        )
    }
}
