import Foundation

extension ContentViewModel {
    func currentNLETimelineEditSnapshot() -> NLETimelineEditSnapshot {
        NLETimelineEditSnapshot(
            nleTimelineClips: nleTimelineClips,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            waveformSpeechRanges: waveformSpeechRanges
        )
    }

    func restoreNLETimelineEditSnapshot(_ snapshot: NLETimelineEditSnapshot, reason: String) {
        // Undo/redo restores document and clip topology, not transport intent.
        // Preserve the frame the owner is currently inspecting instead of
        // jumping forward/back to the restored selected clip's start.
        let preservedPlayheadFrame = videoState.currentFrame
        let previousClips = nleTimelineClips
        nleTimelinePrimaryFPS = FrameClockSync.normalizeFPS(snapshot.nleTimelinePrimaryFPS)
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: snapshot.nleTimelineClips)
        nleTimelineClips = snapshot.nleTimelineClips
        selectedNLEClipID = snapshot.selectedNLEClipID
        waveformSpeechRanges = snapshot.waveformSpeechRanges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = snapshot.waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: snapshot.waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        let restoredTotalFrames = max(0, snapshot.nleTimelineClips.map(\.timelineEndFrame).max() ?? 0)
        let focusFrame = min(max(0, preservedPlayheadFrame), restoredTotalFrames)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: focusFrame,
            sourceName: snapshot.selectedNLEClipID.flatMap { clipID in
                snapshot.nleTimelineClips.first(where: { $0.id == clipID })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: reason,
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true
        )
    }

    func focusedNLEClipDeletionTargetResolution() -> NLEClipDeletionTargetResolution {
        let selectedClipIsValid = selectedNLEClipID.map { selectedID in
            nleTimelineClips.contains { $0.id == selectedID }
        } ?? false
        let playheadSyncedClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: videoState.currentFrame,
            in: nleTimelineClips
        )
        let targetClipID = selectedClipIsValid ? selectedNLEClipID : playheadSyncedClipID
        let resolution = selectedClipIsValid
            ? "selected_clip"
            : (playheadSyncedClipID == nil ? "none" : "playhead_synced_clip")
        return NLEClipDeletionTargetResolution(
            clip: targetClipID.flatMap { id in
                nleTimelineClips.first(where: { $0.id == id })
            },
            playheadSyncedClipID: playheadSyncedClipID,
            resolution: resolution
        )
    }

    func nleTimelineDeletionTiming(for clip: AISSProjectMappedClip) -> NLETimelineDeletionTiming {
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let startTime = FrameClockSync.time(for: max(0, clip.timelineStartFrame), fps: fps)
        let endTime = FrameClockSync.time(
            for: max(clip.timelineStartFrame, clip.timelineEndFrame),
            fps: fps
        )
        let duration = max(0, endTime - startTime)
        return NLETimelineDeletionTiming(start: startTime, end: endTime, duration: duration)
    }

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
        guard deletingEndTime > deletingStartTime else {
            return (currentSubtitles, 0, 0)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0
        // Ripple surviving subtitles in the frame domain so the shift lands on
        // the clip frame grid instead of preserving sub-frame seconds offsets.
        let fps = canvasVideoState.normalizedFPS
        let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        for segment in currentSubtitles {
            if segment.end <= deletingStartTime {
                updated.append(segment)
            } else if segment.start >= deletingEndTime {
                let shiftedStartFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
                let shiftedEndFrame = max(shiftedStartFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
                updated.append(segment.updatingTiming(startFrame: shiftedStartFrame, endFrame: shiftedEndFrame, fps: fps))
                shiftedSubtitleCount += 1
            } else if !segment.isGap {
                removedRealSubtitleCount += 1
            }
        }
        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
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
        guard deletingEndTime > deletingStartTime else {
            return (currentRanges, 0, 0)
        }
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0
        for range in currentRanges {
            if range.end <= deletingStartTime {
                updated.append(range)
            } else if range.start >= deletingEndTime {
                updated.append(
                    WaveformSpeechRange(
                        start: range.start - removedDuration,
                        end: range.end - removedDuration
                    )
                )
                shiftedSpeechRangeCount += 1
            } else {
                removedSpeechRangeCount += 1
            }
        }
        return (updated, removedSpeechRangeCount, shiftedSpeechRangeCount)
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

    @discardableResult
    func applyNLESelectedClipGapSnapCleanup(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval
    ) -> NLETimelineGapCleanupResult {
        let subtitleResult = recalculatedSubtitlesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: subtitles
        )
        let speechRangeResult = recalculatedSpeechRangesAfterClosingSelectedClipGap(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration,
            from: waveformSpeechRanges
        )
        let subtitleCountBeforeGapClose = subtitles.count
        subtitles = subtitleResult.segments
        logNLESubtitleMutation(reason: "selected_clip_gap_close", before: subtitleCountBeforeGapClose)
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

    func recalculatedSubtitlesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentSubtitles: [SubtitleSegment]
    ) -> (segments: [SubtitleSegment], removedRealSubtitleCount: Int, shiftedSubtitleCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentSubtitles, 0, 0)
        }
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(currentSubtitles.count)
        var removedRealSubtitleCount = 0
        var shiftedSubtitleCount = 0
        // Ripple surviving subtitles in the frame domain so the gap-close shift
        // lands on the clip frame grid instead of preserving sub-frame offsets.
        let fps = canvasVideoState.normalizedFPS
        let removedFrames = FrameClockSync.frame(for: removedDuration, fps: fps, mode: .nearest)
        for segment in currentSubtitles {
            if segment.end > gapStartTime, segment.start < gapEndTime {
                if !segment.isGap {
                    removedRealSubtitleCount += 1
                }
                continue
            }
            if segment.start >= selectedOriginalStartTime,
               segment.end <= selectedOriginalEndTime {
                let shiftedStartFrame = max(0, FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest) - removedFrames)
                let shiftedEndFrame = max(shiftedStartFrame + 1, FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest) - removedFrames)
                updated.append(segment.updatingTiming(startFrame: shiftedStartFrame, endFrame: shiftedEndFrame, fps: fps))
                shiftedSubtitleCount += 1
            } else {
                updated.append(segment)
            }
        }
        return (
            SubtitleTimelineRows.renumber(updated),
            removedRealSubtitleCount,
            shiftedSubtitleCount
        )
    }

    func recalculatedSpeechRangesAfterClosingSelectedClipGap(
        gapStartTime: TimeInterval,
        gapEndTime: TimeInterval,
        selectedOriginalStartTime: TimeInterval,
        selectedOriginalEndTime: TimeInterval,
        removedDuration: TimeInterval,
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard gapEndTime > gapStartTime, removedDuration > 0 else {
            return (currentRanges, 0, 0)
        }
        var updated: [WaveformSpeechRange] = []
        updated.reserveCapacity(currentRanges.count)
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0
        for range in currentRanges {
            if range.end > gapStartTime, range.start < gapEndTime {
                removedSpeechRangeCount += 1
                continue
            }
            if range.start >= selectedOriginalStartTime,
               range.end <= selectedOriginalEndTime {
                updated.append(
                    WaveformSpeechRange(
                        start: range.start - removedDuration,
                        end: range.end - removedDuration
                    )
                )
                shiftedSpeechRangeCount += 1
            } else {
                updated.append(range)
            }
        }
        return (updated, removedSpeechRangeCount, shiftedSpeechRangeCount)
    }

    func remappedSpeechRangesAfterNLETimelineClipMapping(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        from currentRanges: [WaveformSpeechRange]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        guard !currentRanges.isEmpty else {
            return ([], 0, 0)
        }
        let previousOrderedClips = previousClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedOrderedClips = updatedClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame == rhs.timelineStartFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        let updatedClipsByID = Dictionary(grouping: updatedOrderedClips, by: \.id)
        let updatedClipCoverage = updatedOrderedClips.map { clip in
            (
                start: nleTimelineTime(for: clip.timelineStartFrame),
                end: nleTimelineTime(for: clip.timelineEndFrame)
            )
        }
        var remappedRanges: [WaveformSpeechRange] = []
        var removedSpeechRangeCount = 0
        var shiftedSpeechRangeCount = 0

        for range in currentRanges {
            let rangeStart = max(0, range.start)
            let rangeEnd = max(rangeStart, range.end)
            guard rangeEnd > rangeStart else {
                removedSpeechRangeCount += 1
                continue
            }
            var rangePieces: [WaveformSpeechRange] = []
            var oldClipCoverage: [(start: TimeInterval, end: TimeInterval)] = []

            for previousClip in previousOrderedClips {
                let previousStart = nleTimelineTime(for: previousClip.timelineStartFrame)
                let previousEnd = nleTimelineTime(for: previousClip.timelineEndFrame)
                let overlapStart = max(rangeStart, previousStart)
                let overlapEnd = min(rangeEnd, previousEnd)
                guard overlapEnd > overlapStart else { continue }
                oldClipCoverage.append((overlapStart, overlapEnd))

                let sourceOverlapStart = previousClip.sourceStart + (overlapStart - previousStart)
                let sourceOverlapEnd = previousClip.sourceStart + (overlapEnd - previousStart)
                let sameIDUpdatedClips = updatedClipsByID[previousClip.id] ?? []
                let candidateUpdatedClips = sameIDUpdatedClips.isEmpty
                    ? updatedOrderedClips.filter { nleClipsShareSpeechRangeSource(previousClip, $0) }
                    : sameIDUpdatedClips
                for updatedClip in candidateUpdatedClips {
                    let mappedSourceStart = max(sourceOverlapStart, updatedClip.sourceStart)
                    let mappedSourceEnd = min(sourceOverlapEnd, updatedClip.sourceEnd)
                    guard mappedSourceEnd > mappedSourceStart else { continue }
                    let updatedStart = nleTimelineTime(for: updatedClip.timelineStartFrame)
                    rangePieces.append(
                        WaveformSpeechRange(
                            start: updatedStart + (mappedSourceStart - updatedClip.sourceStart),
                            end: updatedStart + (mappedSourceEnd - updatedClip.sourceStart)
                        )
                    )
                }
            }

            let oldGapSegments = subtractNLETimeSegments(
                [(start: rangeStart, end: rangeEnd)],
                removing: oldClipCoverage
            )
            for gapSegment in oldGapSegments {
                let retainedGapSegments = subtractNLETimeSegments([gapSegment], removing: updatedClipCoverage)
                for retained in retainedGapSegments where retained.end > retained.start {
                    rangePieces.append(WaveformSpeechRange(start: retained.start, end: retained.end))
                }
            }

            let normalizedPieces = snapAndMergeSpeechRanges(
                from: rangePieces,
                fps: nleTimelinePrimaryFPS
            )
            if normalizedPieces.isEmpty {
                removedSpeechRangeCount += 1
            } else {
                let unchanged = normalizedPieces.count == 1
                    && abs(normalizedPieces[0].start - range.start) < 0.001
                    && abs(normalizedPieces[0].end - range.end) < 0.001
                if !unchanged {
                    shiftedSpeechRangeCount += 1
                }
                remappedRanges.append(contentsOf: normalizedPieces)
            }
        }

        return (
            snapAndMergeSpeechRanges(from: remappedRanges, fps: nleTimelinePrimaryFPS),
            removedSpeechRangeCount,
            shiftedSpeechRangeCount
        )
    }

    @discardableResult
    func applyNLETimelineSpeechRangeRemap(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) -> (ranges: [WaveformSpeechRange], removedSpeechRangeCount: Int, shiftedSpeechRangeCount: Int) {
        let speechRangeRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: previousClips,
            updatedClips: updatedClips,
            from: waveformSpeechRanges
        )
        waveformSpeechRanges = speechRangeRemap.ranges
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        return speechRangeRemap
    }

    func nleClipsShareSpeechRangeSource(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.kind == rhs.kind &&
            lhs.timelineTrackID == rhs.timelineTrackID &&
            lhs.timelineTrackType == rhs.timelineTrackType &&
            lhs.timelineTrackOrder == rhs.timelineTrackOrder &&
            lhs.sourceURL == rhs.sourceURL &&
            lhs.displayName == rhs.displayName &&
            lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount &&
            FrameClockSync.normalizeFPS(lhs.fps) == FrameClockSync.normalizeFPS(rhs.fps)
    }

    func nleTimelineTime(for frame: Int) -> TimeInterval {
        FrameClockSync.time(for: max(0, frame), fps: nleTimelinePrimaryFPS)
    }

    func subtractNLETimeSegments(
        _ segments: [(start: TimeInterval, end: TimeInterval)],
        removing removals: [(start: TimeInterval, end: TimeInterval)]
    ) -> [(start: TimeInterval, end: TimeInterval)] {
        var remaining = segments
        for removal in removals where removal.end > removal.start {
            remaining = remaining.flatMap { segment -> [(start: TimeInterval, end: TimeInterval)] in
                guard removal.end > segment.start, removal.start < segment.end else {
                    return [segment]
                }
                var pieces: [(start: TimeInterval, end: TimeInterval)] = []
                let leadingEnd = min(removal.start, segment.end)
                if leadingEnd > segment.start {
                    pieces.append((segment.start, leadingEnd))
                }
                let trailingStart = max(removal.end, segment.start)
                if trailingStart < segment.end {
                    pieces.append((trailingStart, segment.end))
                }
                return pieces
            }
        }
        return remaining.filter { $0.end - $0.start > 0.0005 }
    }

    @discardableResult
    func splitWaveformSpeechRanges(atTimelineFrame splitFrame: Int) -> Int {
        guard !waveformSpeechRanges.isEmpty else { return 0 }
        let splitTime = FrameClockSync.time(for: splitFrame, fps: nleTimelinePrimaryFPS)
        let minimumDuration = 1.0 / max(FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS), 1)
        var splitRanges: [WaveformSpeechRange] = []
        splitRanges.reserveCapacity(waveformSpeechRanges.count + 1)
        for range in waveformSpeechRanges {
            guard range.start + minimumDuration < splitTime,
                  splitTime + minimumDuration < range.end else {
                splitRanges.append(range)
                continue
            }
            splitRanges.append(WaveformSpeechRange(start: range.start, end: splitTime))
            splitRanges.append(WaveformSpeechRange(start: splitTime, end: range.end))
        }
        waveformSpeechRanges = splitRanges
        waveformSpeechRegionLoadState = splitRanges.isEmpty
            ? .idle
            : .loaded(requestID: UUID(), rangeCount: splitRanges.count, detectorLabel: "Reused VAD")
        return splitRanges.count
    }

    @discardableResult
    func closeSelectedNLEClipPreviousGap(source: String) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        guard let selectedNLEClipID,
              let result = NLEMulticlipTimelinePlanner.snappingClipToPreviousGap(
                clipID: selectedNLEClipID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_gap_snap_ignored",
                fields: [
                    "source": .string(source),
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "clip_count": .int(nleTimelineClips.count),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let gapStartTime = FrameClockSync.time(for: result.removedGapStartFrame, fps: fps)
        let gapEndTime = FrameClockSync.time(for: result.removedGapEndFrame, fps: fps)
        let selectedOriginalStartTime = FrameClockSync.time(for: result.originalTimelineStartFrame, fps: fps)
        let selectedOriginalEndTime = FrameClockSync.time(for: result.originalTimelineEndFrame, fps: fps)
        let removedDuration = max(0, gapEndTime - gapStartTime)
        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let subtitlesBefore = subtitles
        let previousClips = nleTimelineClips
        let subtitleCountBefore = subtitles.count
        let speechRangeCountBefore = waveformSpeechRanges.count
        let cleanup = applyNLESelectedClipGapSnapCleanup(
            gapStartTime: gapStartTime,
            gapEndTime: gapEndTime,
            selectedOriginalStartTime: selectedOriginalStartTime,
            selectedOriginalEndTime: selectedOriginalEndTime,
            removedDuration: removedDuration
        )
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        self.selectedNLEClipID = result.clipID
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: subtitlesBefore)
        refreshNLETimelineUnsavedChanges()
        refreshNLETimelinePresentation(
            focusFrame: result.timelineStartFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: result.timelineStartFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_gap_snap",
            focusFrame: result.timelineStartFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_gap_snapped",
            fields: [
                "source": .string(source),
                "clip_id": .string(result.clipID),
                "previous_clip_id": .string(result.previousClipID),
                "removed_gap_start_frame": .int(result.removedGapStartFrame),
                "removed_gap_end_frame": .int(result.removedGapEndFrame),
                "removed_gap_frame_count": .int(result.removedGapFrameCount),
                "removed_duration_ms": .int(max(0, Int((removedDuration * 1000).rounded()))),
                "original_timeline_start_frame": .int(result.originalTimelineStartFrame),
                "original_timeline_end_frame": .int(result.originalTimelineEndFrame),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "subtitle_count_before": .int(subtitleCountBefore),
                "subtitle_count_after": .int(subtitles.count),
                "deleted_subtitle_count": .int(cleanup.removedRealSubtitleCount),
                "shifted_subtitle_count": .int(cleanup.shiftedSubtitleCount),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(cleanup.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(cleanup.shiftedSpeechRangeCount),
                "vad_reused": .bool(true),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_gap_snap_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private struct NLEClipBoundarySnapResolution {
        let frameDelta: Int
        let snapFrame: Int?
        let snapKind: String?

        var didSnap: Bool {
            snapFrame != nil
        }
    }

    @discardableResult
    func adjustSelectedNLEClip(
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        frameDelta: Int,
        minimumFrameCount: Int = 1
    ) -> Bool {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        let selectedClip = selectedNLEClipID.flatMap { selectedID in
            nleTimelineClips.first(where: { $0.id == selectedID })
        }
        let selectedAvailability = selectedNLEClipID.flatMap { selectedID in
            NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: selectedID,
                in: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                minimumFrameCount: minimumFrameCount
            )
        }
        let snapResolution: NLEClipBoundarySnapResolution
        if let selectedClip, let selectedAvailability {
            snapResolution = resolvedNLEClipBoundarySnap(
                clip: selectedClip,
                availability: selectedAvailability,
                edge: edge,
                direction: direction,
                requestedFrameDelta: frameDelta,
                minimumFrameCount: minimumFrameCount
            )
        } else {
            snapResolution = NLEClipBoundarySnapResolution(
                frameDelta: frameDelta,
                snapFrame: nil,
                snapKind: nil
            )
        }

        guard let selectedNLEClipID,
              case let .success(.trimmed(result)) = NLESingleVideoTrackEditor.apply(
                .trim(
                    clipID: selectedNLEClipID,
                    edge: edge,
                    direction: direction,
                    frameDelta: snapResolution.frameDelta,
                    minimumFrameCount: minimumFrameCount
                ),
                to: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS
              ) else {
            logAutomation(
                "nle_clip_adjustment_ignored",
                fields: [
                    "clip_id": .string(selectedNLEClipID ?? ""),
                    "edge": .string("\(edge)"),
                    "direction": .string("\(direction)"),
                    "frame_delta": .int(frameDelta),
                    "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let editSnapshotBefore = currentNLETimelineEditSnapshot()
        let previousClips = nleTimelineClips
        let previousSubtitles = subtitles
        let speechRangeCountBefore = waveformSpeechRanges.count
        reconcileNLERuntimeAssets(previousClips: previousClips, updatedClips: result.clips)
        nleTimelineClips = result.clips
        let previousSelectedClipIndex = previousClips.firstIndex {
            $0.id == result.clipID
        }
        let previousFollowingClip = previousSelectedClipIndex.flatMap { selectedIndex in
            let followingIndex = previousClips.index(after: selectedIndex)
            return followingIndex < previousClips.endIndex
                ? previousClips[followingIndex]
                : nil
        }
        let updatedSelectedClip = result.clips.first { $0.id == result.clipID }
        let updatedFollowingClip = previousFollowingClip.flatMap { followingClip in
            result.clips.first { $0.id == followingClip.id }
        }
        let selectedToFollowingGapFrames = updatedSelectedClip.flatMap { selectedClip in
            updatedFollowingClip.map { followingClip in
                followingClip.timelineStartFrame - selectedClip.timelineEndFrame
            }
        }
        let followingClipShiftedFrameDelta = previousFollowingClip.flatMap { previousFollowingClip in
            updatedFollowingClip.map { followingClip in
                previousFollowingClip.timelineStartFrame - followingClip.timelineStartFrame
            }
        }
        let subtitleCountBeforeTrimSync = subtitles.count
        let subtitleSyncOutcome: String
        let removedSubtitleCount: Int
        let shiftedSubtitleCount: Int
        let speechRangeRemap: (
            ranges: [WaveformSpeechRange],
            removedSpeechRangeCount: Int,
            shiftedSpeechRangeCount: Int
        )
        if direction == .shorten, let selectedClip {
            let deletingStartFrame: Int
            let deletingEndFrame: Int
            switch edge {
            case .leading:
                deletingStartFrame = selectedClip.timelineStartFrame
                deletingEndFrame = selectedClip.timelineStartFrame + result.appliedFrameDelta
            case .trailing:
                deletingStartFrame = selectedClip.timelineEndFrame - result.appliedFrameDelta
                deletingEndFrame = selectedClip.timelineEndFrame
            }
            let rippleResult = recalculatedSubtitlesAfterRippleTrimmingTimelineRange(
                deletingStartFrame: deletingStartFrame,
                deletingEndFrame: deletingEndFrame,
                from: previousSubtitles,
                minimumFrameCount: minimumFrameCount
            )
            subtitles = rippleResult.segments
            removedSubtitleCount = rippleResult.removedRealSubtitleCount
            shiftedSubtitleCount = rippleResult.shiftedSubtitleCount
            subtitleSyncOutcome = "ripple"
            speechRangeRemap = recalculatedSpeechRangesAfterRippleTrimmingTimelineRange(
                deletingStartFrame: deletingStartFrame,
                deletingEndFrame: deletingEndFrame,
                from: waveformSpeechRanges
            )
            waveformSpeechRanges = speechRangeRemap.ranges
            waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
                ? .idle
                : .loaded(
                    requestID: UUID(),
                    rangeCount: waveformSpeechRanges.count,
                    detectorLabel: "Reused VAD"
                )
            if let selectedSubtitleID,
               !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
                self.selectedSubtitleID = nil
            }
        } else {
            let updatedSelectedClip = result.clips.first(where: { $0.id == result.clipID })
            let subtitleSync: NLEClipBoundarySubtitleSync.Result
            if let selectedClip, let updatedSelectedClip {
                subtitleSync = NLEClipBoundarySubtitleSync.applying(
                    previousClip: selectedClip,
                    updatedClip: updatedSelectedClip,
                    edge: edge,
                    subtitles: previousSubtitles,
                    fps: nleTimelinePrimaryFPS,
                    minimumFrameCount: minimumFrameCount
                )
            } else {
                subtitleSync = NLEClipBoundarySubtitleSync.Result(
                    subtitles: previousSubtitles,
                    outcome: .unchanged
                )
            }
            subtitles = subtitleSync.subtitles
            removedSubtitleCount = subtitleSync.subtitles.count < previousSubtitles.count
                ? previousSubtitles.count - subtitleSync.subtitles.count
                : 0
            shiftedSubtitleCount = subtitleSync.outcome == .unchanged ? 0 : 1
            subtitleSyncOutcome = "\(subtitleSync.outcome)"
            speechRangeRemap = applyNLETimelineSpeechRangeRemap(
                previousClips: previousClips,
                updatedClips: result.clips
            )
        }
        logNLESubtitleMutation(
            reason: direction == .shorten ? "clip_trim_ripple" : "clip_trim_sync",
            before: subtitleCountBeforeTrimSync
        )
        self.selectedNLEClipID = result.clipID
        // Pass the pre-trim subtitles so undo restores them (the default would
        // capture the already-recomputed value, losing the subtitle change).
        registerNLETimelineEdit(before: editSnapshotBefore, beforeSubtitles: previousSubtitles)
        refreshNLETimelineUnsavedChanges()
        let focusedFrame = min(
            max(videoState.currentFrame, result.timelineStartFrame),
            max(result.timelineStartFrame, result.timelineEndFrame - 1)
        )
        refreshNLETimelinePresentation(
            focusFrame: focusedFrame,
            sourceName: result.clips.first(where: { $0.id == result.clipID })?.displayName ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: focusedFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: "clip_adjust",
            focusFrame: focusedFrame,
            preservesExistingSpeechRanges: true
        )
        logAutomation(
            "nle_clip_adjusted",
            fields: [
                "clip_id": .string(result.clipID),
                "edge": .string("\(result.edge)"),
                "direction": .string("\(result.direction)"),
                "requested_frame_delta": .int(frameDelta),
                "applied_frame_delta": .int(result.appliedFrameDelta),
                "clip_boundary_snapped": .bool(snapResolution.didSnap),
                "clip_boundary_snap_frame": .int(snapResolution.snapFrame ?? -1),
                "clip_boundary_snap_kind": .string(snapResolution.snapKind ?? ""),
                "subtitle_boundary_sync_outcome": .string(subtitleSyncOutcome),
                "deleted_subtitle_count": .int(removedSubtitleCount),
                "shifted_subtitle_count": .int(shiftedSubtitleCount),
                "timeline_start_frame": .int(result.timelineStartFrame),
                "timeline_end_frame": .int(result.timelineEndFrame),
                "timeline_total_frames": .int(result.timelineTotalFrames),
                "following_clip_id": .string(updatedFollowingClip?.id ?? ""),
                "following_clip_start_frame": .int(updatedFollowingClip?.timelineStartFrame ?? -1),
                "following_clip_shifted_frame_delta": .int(followingClipShiftedFrameDelta ?? 0),
                "selected_to_following_gap_frames": .int(selectedToFollowingGapFrames ?? -1),
                "vad_reused": .bool(true),
                "speech_range_count_before": .int(speechRangeCountBefore),
                "speech_range_count_after": .int(waveformSpeechRanges.count),
                "deleted_speech_range_count": .int(speechRangeRemap.removedSpeechRangeCount),
                "shifted_speech_range_count": .int(speechRangeRemap.shiftedSpeechRangeCount),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "clip_trim_adjust_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func resolvedNLEClipBoundarySnap(
        clip: AISSProjectMappedClip,
        availability: NLEMulticlipTimelinePlanner.ClipAdjustmentAvailability,
        edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
        direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
        requestedFrameDelta: Int,
        minimumFrameCount: Int
    ) -> NLEClipBoundarySnapResolution {
        let fallback = NLEClipBoundarySnapResolution(
            frameDelta: requestedFrameDelta,
            snapFrame: nil,
            snapKind: nil
        )
        guard requestedFrameDelta > 0,
              editorInterfaceSettings.enableMagnetSnapping else {
            return fallback
        }

        let currentStart = clip.timelineStartFrame
        let currentEnd = clip.timelineEndFrame
        let minimumFrames = max(1, minimumFrameCount)
        let normalizedFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let boundaryRange: ClosedRange<Int>
        let requestedBoundaryFrame: Int

        switch (edge, direction) {
        case (.leading, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart + requestedDelta
            boundaryRange = (currentStart + 1)...(currentEnd - minimumFrames)
        case (.trailing, .shorten):
            let maximumDelta = max(0, currentEnd - currentStart - minimumFrames)
            let requestedDelta = min(requestedFrameDelta, maximumDelta)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd - requestedDelta
            boundaryRange = (currentStart + minimumFrames)...(currentEnd - 1)
        case (.leading, .lengthen):
            let movableGapFrames = max(0, availability.previousGapFrames)
            guard movableGapFrames > 0 else { return fallback }
            // A request larger than the movable gap must keep the planner's
            // insert+ripple lengthen; clamping it to the gap here would silently
            // shrink the requested delta.
            guard requestedFrameDelta <= movableGapFrames else { return fallback }
            let requestedDelta = requestedFrameDelta
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentStart - requestedDelta
            boundaryRange = (currentStart - movableGapFrames)...(currentStart - 1)
        case (.trailing, .lengthen):
            let sourceAvailableFrames = nleTimelineFrameCount(
                sourceFrameCount: max(0, clip.sourceMediaFrameCount - clip.sourceEndFrame),
                sourceFPS: clip.fps,
                timelineFPS: normalizedFPS
            )
            guard sourceAvailableFrames > 0 else { return fallback }
            let requestedDelta = min(requestedFrameDelta, sourceAvailableFrames)
            guard requestedDelta > 0 else { return fallback }
            requestedBoundaryFrame = currentEnd + requestedDelta
            boundaryRange = (currentEnd + 1)...(currentEnd + sourceAvailableFrames)
        }

        let totalFrames = max(
            videoState.totalFrames,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            boundaryRange.upperBound
        )
        // Track C cross-track polish: clip-trim snapping considers the same
        // candidate classes as subtitle-boundary drags — subtitle edges, cut
        // and clip boundaries, plus the playhead and VAD speech edges. The
        // moving clip's own current edges stay excluded below so the drag can
        // always escape its origin.
        let candidates = SubtitleBoundarySnapping.clipTrimCandidates(
            subtitles: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            playheadFrame: max(0, videoState.currentFrame),
            speechRanges: waveformSpeechRanges,
            cutCandidates: timelineCutBoundaryCandidates
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedBoundaryFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: boundaryRange.lowerBound,
            maximumFrame: boundaryRange.upperBound,
            excludedOriginalFrames: Set([currentStart, currentEnd]),
            enableMagnetSnapping: editorInterfaceSettings.enableMagnetSnapping,
            magnetSnappingStrengthStep: editorInterfaceSettings.magnetSnappingStrengthStep
        )
        guard result.didSnap else {
            return fallback
        }

        let snappedDelta: Int
        switch (edge, direction) {
        case (.leading, .shorten):
            snappedDelta = result.snappedFrame - currentStart
        case (.trailing, .shorten):
            snappedDelta = currentEnd - result.snappedFrame
        case (.leading, .lengthen):
            snappedDelta = currentStart - result.snappedFrame
        case (.trailing, .lengthen):
            snappedDelta = result.snappedFrame - currentEnd
        }
        guard snappedDelta > 0 else {
            return fallback
        }
        return NLEClipBoundarySnapResolution(
            frameDelta: snappedDelta,
            snapFrame: result.snappedFrame,
            snapKind: result.candidate?.kind
        )
    }

    func nleTimelineFrameCount(
        sourceFrameCount: Int,
        sourceFPS: Double,
        timelineFPS: Double
    ) -> Int {
        let sourceDuration = FrameClockSync.time(
            for: max(0, sourceFrameCount),
            fps: FrameClockSync.normalizeFPS(sourceFPS)
        )
        return max(
            0,
            FrameClockSync.frameCount(
                duration: sourceDuration,
                fps: FrameClockSync.normalizeFPS(timelineFPS)
            )
        )
    }

}
