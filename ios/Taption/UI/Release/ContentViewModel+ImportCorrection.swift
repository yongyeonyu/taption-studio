import Foundation

// MARK: - Subtitle Import Correction & Repair Extension
extension ContentViewModel {
    func confirmSubtitleImportRepair() {
        let repaired = repairedImportedSubtitleErrors(
            in: subtitles,
            fps: currentImportedSubtitleNormalizationFPS
        )
        subtitleImportRepairPrompt = nil
        dismissedSubtitleImportRepairFingerprint = nil
        guard repaired != subtitles else { return }
        subtitles = repaired
        applyFrameQuantizationOverlapCorrectionIfNeeded(context: "subtitle_import_repair")
        resetSubtitleEditHistory()
        resetSubtitleSaveBaseline()
        statusMessage = AppUIStrings.subtitleImportRepairAppliedMessage
        refreshSubtitleImportRepairPromptIfNeeded()
    }

    func cancelSubtitleImportRepairPrompt() {
        dismissedSubtitleImportRepairFingerprint = Self.timelineSourceFingerprint(for: subtitles)
        subtitleImportRepairPrompt = nil
    }

    func dismissSubtitleImportRepairInfo() {
        dismissedSubtitleImportRepairFingerprint = Self.timelineSourceFingerprint(for: subtitles)
        subtitleImportRepairPrompt = nil
    }

    func correctedSubtitlesForCurrentFPS() -> [SubtitleSegment] {
        guard let quantizationCorrectionFPS else {
            return subtitles
        }
        return SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: subtitles,
            fps: quantizationCorrectionFPS
        )
    }

    func applyFrameQuantizationOverlapCorrectionIfNeeded(context: String) {
        // CORE UX FEATURE: do not trim imported subtitle edges until the real
        // timeline fps exists. The empty-state fallback fps must never cut
        // tightly spaced captions during SRT-only loads.
        // 삭제 금지: this guard prevents 1-2 frame subtitle boundaries from
        // being shortened before video metadata resolves the actual fps.
        guard quantizationCorrectionFPS != nil else { return }
        let corrected = correctedSubtitlesForCurrentFPS()
        let correctedCount = zip(subtitles, corrected).filter { $0 != $1 }.count
        guard correctedCount > 0 else { return }
        subtitles = corrected
        logAutomation(
            "subtitle_quantization_overlap_corrected",
            fields: [
                "context": .string(context),
                "corrected_count": .int(correctedCount),
                "fps": .double(canvasVideoState.normalizedFPS),
                "status": .string("ok")
            ]
        )
    }

    var currentImportedSubtitleNormalizationFPS: Double {
        FrameClockSync.normalizeFPS(videoState.totalFrames > 0 ? videoState.normalizedFPS : 30)
    }

    private struct ImportedSubtitleFrameSegment {
        let segment: SubtitleSegment
        var startFrame: Int
        var endFrame: Int
    }

    private func importedSubtitleFrameSegments(
        from segments: [SubtitleSegment],
        fps: Double
    ) -> [ImportedSubtitleFrameSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return segments
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }
            .map { segment in
                let startFrame = FrameClockSync.frame(for: segment.start, fps: normalizedFPS, mode: .nearest)
                let endFrame = max(
                    startFrame + 1,
                    FrameClockSync.frame(for: segment.end, fps: normalizedFPS, mode: .nearest)
                )
                return ImportedSubtitleFrameSegment(
                    segment: segment,
                    startFrame: startFrame,
                    endFrame: endFrame
                )
            }
    }

    private func subtitleSegments(
        from frameSegments: [ImportedSubtitleFrameSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return frameSegments.map { item in
            SubtitleSegment(
                id: item.segment.id,
                index: item.segment.index,
                start: FrameClockSync.time(for: item.startFrame, fps: normalizedFPS),
                end: FrameClockSync.time(for: item.endFrame, fps: normalizedFPS),
                text: item.segment.text,
                speaker: item.segment.speaker,
                speakerLineAssignments: item.segment.speakerLineAssignments,
                isGap: item.segment.isGap,
                source: item.segment.source
            )
        }
    }

    func quantizeSubtitleSegments(_ segments: [SubtitleSegment], fps: Double) -> [SubtitleSegment] {
        subtitleSegments(
            from: importedSubtitleFrameSegments(from: segments, fps: fps),
            fps: fps
        )
    }

    func normalizedImportedSubtitles(
        _ importedSegments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let prepared = speakerPreviewSegmentsIfNeeded(
            trimmedSegmentsForAutomationIfNeeded(importedSegments)
        )
        if videoState.totalFrames > 0 {
            // CORE UX: Run quantization overlap correction on the RAW (unquantized)
            // segments BEFORE quantizing them, so that sub-frame quantization overlaps
            // are correctly resolved, while keeping frame-aligned overlaps intact.
            let correctedRaw = SubtitleTimelineRows.correctingQuantizationOverlaps(
                for: prepared,
                fps: fps
            )
            return absorbingShortImportedSilenceGaps(in: correctedRaw, fps: fps)
        } else {
            return absorbingShortImportedSilenceGaps(in: prepared, fps: fps)
        }
    }

    func absorbingShortImportedSilenceGaps(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        guard !segments.isEmpty else { return segments }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        if videoState.totalFrames == 0 {
            let sorted = segments
                .filter { !$0.isGap }
                .sorted { lhs, rhs in
                    if lhs.start != rhs.start { return lhs.start < rhs.start }
                    if lhs.end != rhs.end { return lhs.end < rhs.end }
                    return lhs.index < rhs.index
                }
            return SubtitleTimelineRows.renumber(
                absorbingShortImportedSilenceGapsInRawSegments(sorted, fps: normalizedFPS)
            )
        } else {
            let normalized = absorbingShortImportedSilenceGapsInFrameSegments(
                importedSubtitleFrameSegments(from: segments, fps: normalizedFPS)
            )
            return SubtitleTimelineRows.renumber(
                subtitleSegments(from: normalized, fps: normalizedFPS)
            )
        }
    }

    private func absorbingShortImportedSilenceGapsInRawSegments(
        _ sortedSegments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        guard sortedSegments.count > 1 else { return sortedSegments }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        var adjusted = sortedSegments
        for index in adjusted.indices.dropFirst() {
            let previousIndex = adjusted.index(before: index)
            let previousEndFrame = FrameClockSync.frame(
                for: adjusted[previousIndex].end,
                fps: normalizedFPS,
                mode: .nearest
            )
            let currentStartFrame = FrameClockSync.frame(
                for: adjusted[index].start,
                fps: normalizedFPS,
                mode: .nearest
            )
            guard let attachment = shortImportedSilenceGapAttachment(forGapFrames: currentStartFrame - previousEndFrame) else {
                continue
            }

            let newPreviousEndFrame = previousEndFrame + attachment.leftFrames
            let newCurrentStartFrame = currentStartFrame - attachment.rightFrames
            adjusted[previousIndex] = replacingImportedSegmentTiming(
                adjusted[previousIndex],
                start: adjusted[previousIndex].start,
                end: FrameClockSync.time(for: newPreviousEndFrame, fps: normalizedFPS)
            )
            adjusted[index] = replacingImportedSegmentTiming(
                adjusted[index],
                start: FrameClockSync.time(for: newCurrentStartFrame, fps: normalizedFPS),
                end: adjusted[index].end
            )
        }
        return adjusted
    }

    private func absorbingShortImportedSilenceGapsInFrameSegments(
        _ frameSegments: [ImportedSubtitleFrameSegment]
    ) -> [ImportedSubtitleFrameSegment] {
        guard frameSegments.count > 1 else { return frameSegments }

        var adjusted = frameSegments
        for index in adjusted.indices.dropFirst() {
            let previousIndex = adjusted.index(before: index)
            guard let attachment = shortImportedSilenceGapAttachment(
                forGapFrames: adjusted[index].startFrame - adjusted[previousIndex].endFrame
            ) else {
                continue
            }
            adjusted[previousIndex].endFrame += attachment.leftFrames
            adjusted[index].startFrame -= attachment.rightFrames
        }
        return adjusted
    }

    private func shortImportedSilenceGapAttachment(
        forGapFrames gapFrames: Int
    ) -> (leftFrames: Int, rightFrames: Int)? {
        guard gapFrames > 0, gapFrames <= 4 else { return nil }
        let leftFrames = min(2, (gapFrames + 1) / 2)
        let rightFrames = min(2, gapFrames - leftFrames)
        return (leftFrames, rightFrames)
    }

    private func replacingImportedSegmentTiming(
        _ segment: SubtitleSegment,
        start: TimeInterval,
        end: TimeInterval
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: segment.id,
            index: segment.index,
            start: max(0, start.isFinite ? start : 0),
            end: max(0, end.isFinite ? end : 0),
            text: segment.text,
            speaker: segment.speaker,
            speakerLineAssignments: segment.speakerLineAssignments,
            isGap: segment.isGap,
            source: segment.source
        )
    }

    func repairedImportedSubtitleErrors(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let minimumDuration = 1.0 / normalizedFPS
        let sameStartTolerance = minimumDuration * 0.5
        func sortForRepair(_ items: [SubtitleSegment]) -> [SubtitleSegment] {
            items.sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                if lhs.index != rhs.index { return lhs.index < rhs.index }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
        var repaired = sortForRepair(segments.filter { !$0.isGap })

        guard repaired.count > 1 else { return SubtitleTimelineRows.renumber(repaired) }

        var didChange = true
        var remainingPasses = repaired.count * repaired.count
        while didChange && remainingPasses > 0 {
            didChange = false
            remainingPasses -= 1
            repaired = sortForRepair(repaired)

            for index in 0..<(repaired.count - 1) {
                let current = repaired[index]
                let next = repaired[index + 1]
                guard current.end > next.start else { continue }

                if abs(current.start - next.start) <= sameStartTolerance {
                    let shiftedStart = current.end
                    let shiftedEnd = max(next.end, shiftedStart + minimumDuration)
                    if shiftedStart != next.start || shiftedEnd != next.end {
                        repaired[index + 1] = SubtitleSegment(
                            id: next.id,
                            index: next.index,
                            start: shiftedStart,
                            end: shiftedEnd,
                            text: next.text,
                            speaker: next.speaker,
                            speakerLineAssignments: next.speakerLineAssignments,
                            isGap: next.isGap,
                            source: next.source
                        )
                        didChange = true
                        repaired = sortForRepair(repaired)
                        break
                    }
                    continue
                }

                let candidateEnd = next.start
                let repairedEnd = max(current.start + minimumDuration, candidateEnd)
                if repairedEnd != current.end {
                    repaired[index] = SubtitleSegment(
                        id: current.id,
                        index: current.index,
                        start: current.start,
                        end: repairedEnd,
                        text: current.text,
                        speaker: current.speaker,
                        speakerLineAssignments: current.speakerLineAssignments,
                        isGap: current.isGap,
                        source: current.source
                    )
                    didChange = true
                    repaired = sortForRepair(repaired)
                    break
                }
            }
        }

        return SubtitleTimelineRows.renumber(sortForRepair(repaired))
    }

    @discardableResult
    func autoRepairImportedSubtitleErrorsIfNeeded(context: String) -> Bool {
        let fingerprint = Self.timelineSourceFingerprint(for: subtitles)
        let overlapCount = SubtitleTimelineRows.overlappingSegmentIDs(
            for: subtitles,
            fps: quantizationCorrectionFPS
        ).count

        guard overlapCount > 0 else {
            subtitleImportRepairPrompt = nil
            dismissedSubtitleImportRepairFingerprint = nil
            return false
        }

        guard dismissedSubtitleImportRepairFingerprint != fingerprint else {
            return false
        }

        let repaired = repairedImportedSubtitleErrors(
            in: subtitles,
            fps: currentImportedSubtitleNormalizationFPS
        )
        guard repaired != subtitles else {
            refreshSubtitleImportRepairPromptIfNeeded()
            return false
        }

        let overlapCountAfterRepair = SubtitleTimelineRows.overlappingSegmentIDs(
            for: repaired,
            fps: quantizationCorrectionFPS
        ).count
        let originalByID = Dictionary(uniqueKeysWithValues: subtitles.filter { !$0.isGap }.map { ($0.id, $0) })
        let preservesEditableMetadata = repaired.allSatisfy { segment in
            guard let original = originalByID[segment.id] else { return false }
            return segment.text == original.text
                && segment.speaker == original.speaker
                && segment.speakerLineAssignments == original.speakerLineAssignments
                && segment.source == original.source
        }
        let hasValidTiming = repaired.allSatisfy {
            $0.start.isFinite && $0.end.isFinite && $0.end > $0.start
        }
        guard overlapCountAfterRepair == 0,
              repaired.count == originalByID.count,
              preservesEditableMetadata,
              hasValidTiming else {
            subtitleImportRepairPrompt = nil
            logAutomation(
                "subtitle_import_errors_auto_fix_skipped",
                fields: [
                    "context": .string(context),
                    "overlap_count_before": .int(overlapCount),
                    "overlap_count_after": .int(overlapCountAfterRepair),
                    "segment_count": .int(subtitles.filter { !$0.isGap }.count),
                    "repaired_segment_count": .int(repaired.count),
                    "fps": .double(currentImportedSubtitleNormalizationFPS),
                    "status": .string("unsafe")
                ]
            )
            return false
        }
        subtitles = repaired
        timelineCache = nil
        statusMessage = AppUIStrings.subtitleImportRepairAppliedMessage
        subtitleImportRepairPrompt = SubtitleImportRepairPromptState(
            overlappingSegmentCount: overlapCount
        )
        dismissedSubtitleImportRepairFingerprint = nil
        logAutomation(
            "subtitle_import_errors_auto_fixed",
            fields: [
                "context": .string(context),
                "overlap_count_before": .int(overlapCount),
                "overlap_count_after": .int(overlapCountAfterRepair),
                "segment_count": .int(repaired.count),
                "fps": .double(currentImportedSubtitleNormalizationFPS),
                "status": .string("ok")
            ]
        )
        return true
    }

    func refreshSubtitleImportRepairPromptIfNeeded() {
        let fingerprint = Self.timelineSourceFingerprint(for: subtitles)
        let overlapCount = SubtitleTimelineRows.overlappingSegmentIDs(
            for: subtitles,
            fps: quantizationCorrectionFPS
        ).count

        guard overlapCount > 0 else {
            subtitleImportRepairPrompt = nil
            dismissedSubtitleImportRepairFingerprint = nil
            return
        }

        guard dismissedSubtitleImportRepairFingerprint != fingerprint else {
            return
        }

        subtitleImportRepairPrompt = SubtitleImportRepairPromptState(
            overlappingSegmentCount: overlapCount
        )
    }
}
