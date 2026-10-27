import Foundation

// MARK: - Subtitle Import Correction & Repair Extension
extension ContentViewModel {
    func makeManualAIReviewBundle(
        sourceRuntime: String = "FINALiER Auto Caption"
    ) throws -> AIReviewBundle {
        try AIReviewBundleBuilder.build(
            segments: subtitles,
            mediaDuration: max(0, videoState.duration),
            languageIdentifier: editorInterfaceSettings.voiceInputLocaleIdentifier ?? "und",
            sourceRuntime: sourceRuntime,
            userEditedSegmentIDs: unsavedSubtitleChanges.textChangedIDs
                .union(unsavedSubtitleChanges.timingChangedIDs)
        )
    }

    func validateManualAIReviewSRTImport(
        _ reviewedSRT: String,
        projectChecksum: String,
        manifest: AIReviewBundleManifest
    ) -> AIReviewImportValidationResult {
        AIReviewImportValidator.validateTextOnlySRT(
            reviewedSRT,
            projectChecksum: projectChecksum,
            manifest: manifest,
            originalSegments: subtitles
        )
    }

    func dismissSubtitleImportRepairInfo() {
        dismissedSubtitleImportRepairFingerprint = Self.timelineSourceFingerprint(for: subtitles)
        subtitleImportRepairPrompt = nil
    }

    /// Confirm the subtitle-import repair prompt and persist the corrected
    /// subtitles (owner: "자막 수정을 했다고 창이 뜨면 그 상태에서 자막을 저장해줘"), so the
    /// auto-repaired timing survives a reopen instead of re-triggering the repair
    /// prompt each time. Saves through the same FCPXML save-action path as the
    /// manual Save button.
    func confirmSubtitleImportRepairAndSave() {
        dismissSubtitleImportRepairInfo()
        Task { @MainActor [weak self] in
            _ = await self?.saveCurrentProjectAsFCPXMLForSaveAction(
                reason: "subtitle_import_repair"
            )
        }
    }

    /// The subtitles an export writes.
    ///
    /// Two corrections, in this order, because they answer two different
    /// questions. The fps pass quantizes boundaries so adjacent captions do not
    /// overlap by a frame. The projection then maps those times onto the drawn
    /// timeline, which is shorter whenever a clip is hidden (FEAT-027).
    ///
    /// The projection lives here rather than at the call sites for the same
    /// reason `nleWaveformTimelineClips` exists: roughly twenty export, save and
    /// report paths ask this one question, and a path that forgot to project
    /// would write stored times into a file whose composition no longer has the
    /// hole. Nothing is hidden in the ordinary case, and
    /// `NLETimelineDisplay.projectedSubtitles` returns its argument unchanged
    /// when nothing is, so this is the identity for every project without a
    /// delete.
    func correctedSubtitlesForCurrentFPS() -> [SubtitleSegment] {
        nleTimelineDisplay.projectedSubtitles(correctedStoredSubtitlesForCurrentFPS())
    }

    /// The stored list with only the fps quantization correction applied.
    ///
    /// Separate from `correctedSubtitlesForCurrentFPS()` because the caller that
    /// writes the result back over `subtitles` must not project: projecting
    /// would delete the rows a restore needs and slide the survivors left, so a
    /// hide would quietly become permanent the first time a project loaded at a
    /// fractional fps. Only the write-back and the "is there anything to save"
    /// gate use this.
    func correctedStoredSubtitlesForCurrentFPS() -> [SubtitleSegment] {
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
        // The stored list on purpose: this one is written back over `subtitles`.
        let corrected = correctedStoredSubtitlesForCurrentFPS()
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

    func exactSubtitleAlignmentCutFrames(
        additionalFrames: Set<Int> = []
    ) -> Set<Int> {
        let magneticCutFrames = timelineMagneticCutBoundaryCandidates()
            .subtitleAutoSnapFrames
        return magneticCutFrames
            .union(additionalFrames)
    }

    func subtitleCutGapAlignment(
        for source: [SubtitleSegment],
        additionalExactCutFrames: Set<Int> = [],
        alignsNearbyCutEdges: Bool = true
    ) -> SubtitleCutGapAlignmentResult {
        let fps = currentImportedSubtitleNormalizationFPS
        let threeSecondSnapThreshold = max(
            1,
            FrameClockSync.frame(for: 3.0, fps: fps, mode: .floor)
        )
        return SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: max(
                videoState.totalFrames,
                nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
            ),
            exactCutFrames: exactSubtitleAlignmentCutFrames(
                additionalFrames: additionalExactCutFrames
            ),
            speechRanges: waveformSpeechRanges,
            nearbyCutSnapThresholdFrames: threeSecondSnapThreshold,
            alignsNearbyCutEdges: alignsNearbyCutEdges
        )
    }

    func automaticallyAlignedImportedSubtitles(
        _ source: [SubtitleSegment],
        context: String
    ) -> [SubtitleSegment] {
        // Import is deterministic regardless of the live Clip Analysis toggle:
        // existing authoritative cuts and sub-second gaps are part of the import
        // normalization contract. The toggle controls progressive callbacks
        // and explicit OFF-to-ON alignment of the completed document.
        guard videoState.totalFrames > 0 else {
            return source
        }
        let result = subtitleCutGapAlignment(for: source)
        logSubtitleCutGapAlignment(
            result,
            context: context,
            mode: "automatic_import"
        )
        return result.subtitles
    }

    @discardableResult
    func alignCurrentSubtitlesToCutsAndGaps() -> Bool {
        let realSubtitleCount = subtitles.filter { !$0.isGap }.count
        guard realSubtitleCount > 0, videoState.totalFrames > 0 else {
            statusMessage = AppUIStrings.subtitleCutsAndGapsUnavailableMessage
            logAutomation(
                "subtitle_cuts_and_gaps_alignment_completed",
                fields: [
                    "mode": .string("explicit_auto_caption_menu"),
                    "real_subtitle_count": .int(realSubtitleCount),
                    "status": .string("unavailable")
                ]
            )
            return false
        }

        let before = subtitles
        let result = subtitleCutGapAlignment(for: before)
        logSubtitleCutGapAlignment(
            result,
            context: "auto_caption_menu",
            mode: "explicit_auto_caption_menu"
        )
        guard result.didChange else {
            statusMessage = AppUIStrings.subtitleCutsAndGapsAlreadyAlignedMessage
            return false
        }

        subtitles = result.subtitles
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleCutsAndGapsAlignedMessage(
            edgeCount: result.changedEdgeCount,
            gapCount: result.closedGapCount
        )
        return true
    }

    var appliesAutoCaptionCutBoundaryMagnetNow: Bool {
        autoCaptionRunAlignsCutsAndGaps
            && !autoCaptionDefersCutAlignmentUntilBothComplete
    }

    /// Waits for the exact Cut Analysis request captured by this Auto Caption
    /// run. Confirmed boundaries and clip splits are already visible; unlocking
    /// here lets the final Auto Caption packet perform the only timing mutation.
    func awaitConcurrentCutAnalysisForFinalAutoCaptionPublication(
        task: Task<Void, Never>?,
        cutRequestID: UUID?,
        recognitionRequestID: UUID,
        sourceRevision: UUID
    ) async {
        guard autoCaptionDefersCutAlignmentUntilBothComplete else { return }
        guard let task,
              let cutRequestID,
              autoCaptionDeferredCutAnalysisRequestID == cutRequestID else {
            autoCaptionRunAlignsCutsAndGaps = false
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            autoCaptionDeferredCutAnalysisRequestID = nil
            logAutomation(
                "auto_caption_cut_alignment_readiness",
                fields: [
                    "recognition_request_id": .string(recognitionRequestID.uuidString),
                    "reason": .string("cut_analysis_not_started"),
                    "status": .string("not_ready")
                ]
            )
            return
        }

        await task.value
        let recognitionIsCurrent = isCurrentWhisperRecognitionRequest(
            recognitionRequestID
        )
        let sourceIsCurrent = metadataRequestID == sourceRevision
        let cutRequestSucceeded = cutBoundaryDetectionLastTerminalRequestID == cutRequestID
            && (cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_ok")
                || cutBoundaryDetectionLastStatus.hasPrefix("clip_analysis_empty"))
        guard recognitionIsCurrent, sourceIsCurrent, cutRequestSucceeded else {
            autoCaptionRunAlignsCutsAndGaps = false
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            autoCaptionDeferredCutAnalysisRequestID = nil
            logAutomation(
                "auto_caption_cut_alignment_readiness",
                fields: [
                    "recognition_request_id": .string(recognitionRequestID.uuidString),
                    "cut_request_id": .string(cutRequestID.uuidString),
                    "recognition_is_current": .bool(recognitionIsCurrent),
                    "source_is_current": .bool(sourceIsCurrent),
                    "cut_request_succeeded": .bool(cutRequestSucceeded),
                    "cut_status": .string(cutBoundaryDetectionLastStatus),
                    "status": .string("not_ready")
                ]
            )
            return
        }

        autoCaptionDefersCutAlignmentUntilBothComplete = false
        autoCaptionDeferredCutAnalysisRequestID = nil
        logAutomation(
            "auto_caption_cut_alignment_readiness",
            fields: [
                "recognition_request_id": .string(recognitionRequestID.uuidString),
                "cut_request_id": .string(cutRequestID.uuidString),
                "alignment_enabled": .bool(autoCaptionRunAlignsCutsAndGaps),
                "status": .string("both_complete")
            ]
        )
    }

    func cancelAutoCaptionCutBoundaryMagnetArm() {
        autoCaptionRunAlignsCutsAndGaps = false
        if cutBoundaryDetectionTask == nil {
            autoCaptionDefersCutAlignmentUntilBothComplete = false
            autoCaptionDeferredCutAnalysisRequestID = nil
        }
    }

    /// Clears the run-scoped cut-magnet arm after the final snapshot has already
    /// passed through `DL -> cut magnet -> publish`. Completion must not run a
    /// second document alignment pass, because that would move published timing
    /// again and violate the one-pass Auto Caption pipeline.
    @discardableResult
    func consumeAutoCaptionCutBoundaryMagnetArm() -> Bool {
        let wasArmed = autoCaptionRunAlignsCutsAndGaps
        autoCaptionRunAlignsCutsAndGaps = false
        autoCaptionDefersCutAlignmentUntilBothComplete = false
        autoCaptionDeferredCutAnalysisRequestID = nil
        return wasArmed
    }

    func logSubtitleCutGapAlignment(
        _ result: SubtitleCutGapAlignmentResult,
        context: String,
        mode: String
    ) {
        logAutomation(
            "subtitle_cuts_and_gaps_alignment_completed",
            fields: [
                "context": .string(context),
                "mode": .string(mode),
                "changed_edge_count": .int(result.changedEdgeCount),
                "nearby_cut_snapped_edge_count": .int(result.nearbyCutSnappedEdgeCount),
                "closed_gap_count": .int(result.closedGapCount),
                "repaired_overlap_count": .int(result.repairedOverlapCount),
                "reconciled_silence_count": .int(result.reconciledSilenceCount),
                "cut_exact_gap_count": .int(result.cutAlignedGapCount),
                "vad_gap_count": .int(result.vadAlignedGapCount),
                "midpoint_gap_count": .int(result.midpointAlignedGapCount),
                "priority": .string("cut_exact>vad>midpoint"),
                "maximum_gap_ms": .int(
                    Int((SubtitleCutGapAlignmentPolicy.maximumShortGapSeconds * 1_000).rounded())
                ),
                "status": .string(result.didChange ? "aligned" : "unchanged")
            ]
        )
    }

    private struct ImportedSubtitleFrameSegment {
        let segment: SubtitleSegment
        let startFrame: Int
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
                speakerAvatarLinePerformances: item.segment.speakerAvatarLinePerformances,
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
            return SubtitleTimelineRows.renumber(sorted)
        } else {
            let normalized = importedSubtitleFrameSegments(from: segments, fps: normalizedFPS)
            return SubtitleTimelineRows.renumber(
                subtitleSegments(from: normalized, fps: normalizedFPS)
            )
        }
    }

    func repairedImportedSubtitleErrors(
        in segments: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let minimumDuration = FrameTimeQuantizer.frameDurationSeconds(fps: normalizedFPS)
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
                            speakerAvatarLinePerformances: next.speakerAvatarLinePerformances,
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
                        speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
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
