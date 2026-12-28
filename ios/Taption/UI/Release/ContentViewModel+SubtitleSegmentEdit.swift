import Foundation

nonisolated struct SubtitleTimingEditPreviewDraft: Equatable, Sendable {
    let segmentID: UUID
    let startFrame: Int
    let endFrame: Int
}

nonisolated struct SubtitleTimingPreviewPresentation: Equatable, Sendable {
    let fillerState: TaptionTimelineFillerState
    let clips: [AISSProjectMappedClip]
    let speechRanges: [WaveformSpeechRange]
    let cutBoundaryCandidates: TimelineCutBoundaryCandidateStore
    let markers: [TimelineMarker]
    let leadingTranslationFrames: Int
    let totalFrames: Int
    let revision: Int
    var projectedSubtitles: [SubtitleSegment]? = nil
}

private struct SubtitleTimingEditResolution {
    let subtitles: [SubtitleSegment]
    let changedRange: Range<Int>
    let shiftsPreviousSegments: Bool
    let shiftsFollowingSegments: Bool
    let fillerPlan: TaptionTimelineFillerExtensionPlan
}

// MARK: - Subtitle Segment Edit Extension
extension ContentViewModel {
    func presentSubtitleWarningDetails(
        segmentID: UUID,
        displayIndex: Int,
        warningMessages: [String]
    ) {
        guard let message = SubtitleEditorRowWarningPresentation.statusMessage(
            displayIndex: displayIndex,
            warningMessages: warningMessages
        ) else {
            return
        }

        statusMessage = message
        logAutomation(
            "subtitle_warning_details_presented",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "display_index": .int(displayIndex),
                "warning_count": .int(warningMessages.count),
                "status": .string("ok")
            ]
        )
    }

    /// `isComposing`: the text view still holds IME marked text (a Hangul
    /// syllable in progress). Such commits stay live but fold into one undo
    /// step with the following commit of the same row, so undo never restores
    /// a half-composed syllable.
    func updateSubtitleText(for segmentID: UUID, to newText: String, isComposing: Bool = false) {
        let diagnosticStartedAt = DiagnosticsClock.now()
        let diagnosticBeforeRevision = subtitleSourceRevision
        var diagnosticOutcome = "target_missing"
        var diagnosticPreviousUTF16Length = -1
        var diagnosticResolvedSegmentID = segmentID
        defer {
            logAutomation(
                "subtitle_text_edit_result",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "resolved_segment_id": .string(diagnosticResolvedSegmentID.uuidString),
                    "outcome": .string(diagnosticOutcome),
                    "is_composing": .bool(isComposing),
                    "previous_utf16_length": .int(diagnosticPreviousUTF16Length),
                    "requested_utf16_length": .int((newText as NSString).length),
                    "before_subtitles_revision": .int(diagnosticBeforeRevision),
                    "subtitles_revision": .int(subtitleSourceRevision),
                    "mutation_id": .string(diagnosticBeforeRevision == subtitleSourceRevision
                        ? "" : "subtitle-r\(subtitleSourceRevision)"),
                    "current_frame": .int(videoState.currentFrame),
                    "selected_segment_id": .string(selectedSubtitleID?.uuidString ?? ""),
                    "undo_count": .int(subtitleEditHistory.undoCount),
                    "elapsed_ms": .double(DiagnosticsClock.elapsedMilliseconds(since: diagnosticStartedAt))
                ]
            )
        }
        guard let current = subtitle(for: segmentID) else { return }
        diagnosticPreviousUTF16Length = (current.text as NSString).length

        if current.isGap {
            diagnosticOutcome = "empty_gap"
            guard !isComposing, !SubtitleSegment.isVacant(newText) else {
                return
            }
            diagnosticOutcome = "gap_conversion_rejected"
            guard let createdID = convertSilenceSegmentToSubtitle(current, text: newText) else {
                return
            }
            diagnosticResolvedSegmentID = createdID
            diagnosticOutcome = "gap_converted"
            markWhisperProgressiveInteractiveEditActive()
            statusMessage = AppUIStrings.subtitleTextEditedMessage
            logAutomation(
                "subtitle_text_edited",
                fields: [
                    "action": .string("edit_text"),
                    "surface": .string("subtitle_editor_text"),
                    "segment_id": .string(segmentID.uuidString),
                    "created_segment_id": .string(createdID.uuidString),
                    "index": .int(subtitles.first(where: { $0.id == createdID })?.index ?? current.index),
                    "text_length": .int(newText.count),
                    "was_gap_conversion": .bool(true),
                    "status": .string("ok")
                ]
            )
            return
        }

        diagnosticOutcome = "index_missing"
        guard let index = subtitleIndex(for: segmentID) else { return }
        diagnosticOutcome = "unchanged"
        guard current.text != newText else {
            // Unmarking a completed syllable need not change the string.
            if !isComposing, subtitleEditHistory.compositionEntrySegmentID == segmentID {
                subtitleEditHistory.setCompositionEntrySegmentID(nil)
            }
            return
        }

        if SubtitleSegment.isVacant(newText) {
            // The text views retain an empty/marked draft until the user
            // commits. A role change needs a structural cache + undo update.
            guard !isComposing else { return }
            let before = subtitles
            var updated = before
            updated[index] = current.updatingText("")
            let range = index..<(index + 1)
            subtitleEditHistory.setCompositionEntrySegmentID(nil)
            whisperLowConfidenceSegmentIDs.remove(segmentID)
            commitSubtitles(updated, replacingBeforeRange: range)
            registerSubtitleEdit(before: before, beforeRange: range, afterRange: range)
            markWhisperProgressiveInteractiveEditActive()
            diagnosticOutcome = "cleared_to_gap"
            return
        }

        let preEditRevision = subtitleSourceRevision
        let previousTimelineCache = timelineCache
        let previousPlaybackTimelineCache = playbackTimelineCacheSnapshot
        let previousScriptCache = scriptEditableSegmentsCache
        let previousSubtitleIndexCache = subtitleIndexByIDCache
        let previousSnapCandidateCache = playheadSnapCandidateCache
        let updatedRow = preanalyzingSpeakerAvatarPerformance(
            in: current.updatingText(newText)
        )
        pendingSubtitleTimelineEditScript = .textOnly(offset: index)
        subtitles[index] = updatedRow
        // R5 — a user edit supersedes the recognizer's confidence, so clear the
        // low-confidence review highlight for this row.
        whisperLowConfidenceSegmentIDs.remove(segmentID)
        installTextOnlyCaches(
            segmentID: segmentID,
            text: newText,
            previousTimelineCache: previousTimelineCache,
            previousPlaybackTimelineCache: previousPlaybackTimelineCache,
            previousScriptCache: previousScriptCache,
            previousSubtitleIndexCache: previousSubtitleIndexCache,
            previousSnapCandidateCache: previousSnapCandidateCache
        )
        if selectedSubtitleID != segmentID {
            selectedSubtitleID = segmentID
        }
        registerSingleRowTextEdit(
            index: index,
            previousRow: current,
            updatedRow: updatedRow,
            preEditSubtitleSourceRevision: preEditRevision,
            foldsIntoCompositionEntry: true
        )
        subtitleEditHistory.setCompositionEntrySegmentID(isComposing ? segmentID : nil)
        if !suppressCorrectionSuggestionRecording, let edited = subtitle(for: segmentID) {
            wordCorrectionLearning.stage(edited)
        }
        markWhisperProgressiveInteractiveEditActive()
        if statusMessage != AppUIStrings.subtitleTextEditedMessage {
            statusMessage = AppUIStrings.subtitleTextEditedMessage
        }
        diagnosticOutcome = "applied"
        logAutomation(
            "subtitle_text_edited",
            fields: [
                "action": .string("edit_text"),
                "surface": .string("subtitle_editor_text"),
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "text_length": .int(newText.count),
                "was_gap_conversion": .bool(false),
                "status": .string("ok")
            ]
        )
    }

    private func installTextOnlyCaches(
        segmentID: UUID,
        text: String,
        previousTimelineCache: TimelineCache?,
        previousPlaybackTimelineCache: TimelineCache?,
        previousScriptCache: ScriptEditableSegmentsCache?,
        previousSubtitleIndexCache: SubtitleIndexByIDCache?,
        previousSnapCandidateCache: PlayheadSnapCandidateCache?
    ) {
        // The commit-side `.textOnly` splice already installed the identical
        // patch from the same pre-edit cache under this revision. Re-patching
        // would copy the displayed/editor/timeline row arrays a second time for
        // a bit-identical result.
        let timelineCacheAlreadyPatchedByCommitSplice =
            timelineCache?.signature.sourceFingerprint == subtitleSourceRevision
        if !timelineCacheAlreadyPatchedByCommitSplice,
           let previousTimelineCache,
           let patched = previousTimelineCache.replacingText(
                segmentID: segmentID,
                text: text,
                sourceFingerprint: subtitleSourceRevision
           ) {
            timelineCache = patched
        }
        if let previousPlaybackTimelineCache,
           let patched = previousPlaybackTimelineCache.replacingText(
                segmentID: segmentID,
                text: text,
                sourceFingerprint: subtitleSourceRevision
           ) {
            playbackTimelineCacheSnapshot = patched
            playbackHasDeferredTimelineCacheInvalidation = false
            lastPlaybackActiveSubtitleProjection = nil
        }
        if let previousScriptCache,
           let index = previousScriptCache.indexByID[segmentID],
           previousScriptCache.segments.indices.contains(index) {
            var segments = previousScriptCache.segments
            segments[index] = segments[index].updatingText(text)
            scriptEditableSegmentsCache = ScriptEditableSegmentsCache(
                signature: subtitleSourceRevision,
                segments: segments,
                indexByID: previousScriptCache.indexByID
            )
        }
        // A text-only edit cannot reorder rows, so the previous id -> offset map is
        // still valid — but the revision has advanced, so re-stamp it (same pattern
        // as the script cache above). Without this the map would look stale and be
        // rebuilt on the next lookup.
        subtitleIndexByIDCache = previousSubtitleIndexCache.map {
            SubtitleIndexByIDCache(signature: subtitleSourceRevision, indexByID: $0.indexByID)
        }
        if let previousSnapCandidateCache {
            let previousSignature = previousSnapCandidateCache.signature
            playheadSnapCandidateCache = PlayheadSnapCandidateCache(
                signature: PlayheadSnapCandidateIndex.Signature(
                    subtitleFingerprint: subtitleSourceRevision,
                    speechRangeFingerprint: previousSignature.speechRangeFingerprint,
                    clipBoundaryFingerprint: previousSignature.clipBoundaryFingerprint,
                    cutCandidateFingerprint: previousSignature.cutCandidateFingerprint,
                    transitionFingerprint: previousSignature.transitionFingerprint,
                    fpsMilliframe: previousSignature.fpsMilliframe
                ),
                index: previousSnapCandidateCache.index
            )
            playbackHasDeferredPlayheadSnapCandidateRefresh = false
        }
    }

    func updateSubtitleTiming(
        for segmentID: UUID,
        startText: String,
        endText: String
    ) {
        let fps = videoState.normalizedFPS
        guard let newStart = SubtitleTimeEditing.parse(startText, fps: fps),
              let newEnd = SubtitleTimeEditing.parse(endText, fps: fps) else {
            statusMessage = AppUIStrings.subtitleTimingUpdateFailedMessage
            logAutomation(
                "subtitle_timing_update_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "status": .string("invalid_input")
                ]
            )
            return
        }
        updateSubtitleTimingFrames(
            for: segmentID,
            startFrame: SubtitleTimeEditing.signedFrame(
                for: newStart,
                fps: fps
            ),
            endFrame: SubtitleTimeEditing.signedFrame(
                for: newEnd,
                fps: fps
            )
        )
    }

    func previewSubtitleTimingFrames(
        for segmentID: UUID,
        startFrame: Int,
        endFrame: Int,
        movesPreviousSubtitles: Bool = false,
        movesFollowingSubtitles: Bool = true
    ) {
        let resolvedEndFrame = max(startFrame + 1, endFrame)
        guard let preview = subtitleTimingEditResult(
            source: subtitles,
            segmentID: segmentID,
            startFrame: startFrame,
            endFrame: resolvedEndFrame,
            movesPreviousSubtitles: movesPreviousSubtitles,
            movesFollowingSubtitles: movesFollowingSubtitles
        ) else {
            cancelSubtitleTimingPreview()
            return
        }
        subtitleTimingEditPreviewDraft = SubtitleTimingEditPreviewDraft(
            segmentID: segmentID,
            startFrame: startFrame,
            endFrame: resolvedEndFrame
        )
        let fps = FrameClockSync.normalizeFPS(videoState.normalizedFPS)
        let totalFrames = max(
            1,
            canvasVideoState.totalFrames,
            preview.fillerPlan.state.totalFrames,
            preview.subtitles.compactMap {
                SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
            }.max() ?? 0
        )
        let leadingTranslationFrames = preview.fillerPlan.leadingTranslationFrames
        let previewTimelineCache = Self.buildTimelineCache(
            sourceSubtitles: preview.subtitles,
            signature: TimelineCacheSignature(
                sourceFingerprint: Self.timelineSourceFingerprint(for: preview.subtitles),
                fpsMilliframe: Int((fps * 1_000).rounded()),
                totalFrames: totalFrames
            ),
            normalizedFPS: fps,
            rawCanvasTotalFrames: canvasVideoState.totalFrames,
            storedVideoTotalFrames: storedVideoEnvelopeTotalFrames + leadingTranslationFrames,
            // An intentional overlap is editor data, not an import rounding
            // artifact. Keep it intact so the existing error chrome appears.
            quantizationCorrectionFPS: nil
        )
        let previewClips = TaptionTimelineFillerPlanner.translating(
            clips: nleTimelineClips,
            by: leadingTranslationFrames,
            timelineFPS: fps
        )
        let previewSpeechRanges = TaptionTimelineFillerPlanner.translating(
            speechRanges: waveformSpeechRanges,
            by: leadingTranslationFrames,
            timelineFPS: fps
        )
        let previewMarkers = timelineMarkers.markers.map { marker in
            TimelineMarker(
                id: marker.id,
                frame: marker.frame + leadingTranslationFrames,
                label: marker.label,
                colorHex: marker.colorHex,
                chapterTitle: marker.chapterTitle,
                kind: marker.kind
            )
        }
        let previewCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: timelineCutBoundaryCandidates.candidates.map { candidate in
                TimelineCutBoundaryCandidate(
                    frame: candidate.frame + leadingTranslationFrames,
                    kind: candidate.kind
                )
            },
            totalFrames: totalFrames
        )
        subtitleTimingPreviewTimelineCache = previewTimelineCache
        let previewDisplay = NLETimelineDisplay(clips: previewClips, fps: fps)
        if previewDisplay.isCompressed {
            let presentedClips = previewDisplay.projectedClips(previewClips)
            let presentedSpeechRanges = previewDisplay.projectedSpeechRanges(previewSpeechRanges)
            let presentedSubtitles = previewDisplay.projectedSubtitles(previewTimelineCache.timelineSubtitles)
            let projectedTail = presentedSubtitles.compactMap {
                SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
            }.max() ?? 0
            let presentedTotalFrames = max(1, previewDisplay.displayFrameCount, projectedTail)
            subtitleTimingPreviewPresentation = SubtitleTimingPreviewPresentation(
                fillerState: preview.fillerPlan.state,
                clips: presentedClips,
                speechRanges: presentedSpeechRanges,
                cutBoundaryCandidates: previewCutBoundaryCandidates,
                markers: previewMarkers,
                leadingTranslationFrames: leadingTranslationFrames,
                totalFrames: presentedTotalFrames,
                revision: previewTimelineCache.signature.sourceFingerprint,
                projectedSubtitles: presentedSubtitles
            )
        } else {
            subtitleTimingPreviewPresentation = SubtitleTimingPreviewPresentation(
                fillerState: preview.fillerPlan.state,
                clips: previewClips,
                speechRanges: previewSpeechRanges,
                cutBoundaryCandidates: previewCutBoundaryCandidates,
                markers: previewMarkers,
                leadingTranslationFrames: leadingTranslationFrames,
                totalFrames: totalFrames,
                revision: previewTimelineCache.signature.sourceFingerprint
            )
        }
    }

    func cancelSubtitleTimingPreview() {
        subtitleTimingPreviewTimelineCache = nil
        subtitleTimingPreviewPresentation = nil
        subtitleTimingEditPreviewDraft = nil
    }

    func updateSubtitleTimingFrames(
        for segmentID: UUID,
        startFrame: Int,
        endFrame: Int,
        movesPreviousSubtitles: Bool = false,
        movesFollowingSubtitles: Bool = true
    ) {
        // Apply owns the submitted popup state. The preview cache can trail the
        // final stepper input by one SwiftUI update and must never override the
        // values delivered by the Apply action.
        let finalDraft = SubtitleTimingEditPreviewDraft(
            segmentID: segmentID,
            startFrame: startFrame,
            endFrame: max(startFrame + 1, endFrame)
        )
        guard let index = subtitleIndex(for: segmentID) else {
            subtitleTimingPreviewTimelineCache = nil
            subtitleTimingPreviewPresentation = nil
            subtitleTimingEditPreviewDraft = nil
            logAutomation(
                "subtitle_timing_update_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "status": .string("segment_not_found")
                ]
            )
            return
        }
        guard let resolution = subtitleTimingEditResult(
                source: subtitles,
                segmentID: segmentID,
                startFrame: finalDraft.startFrame,
                endFrame: finalDraft.endFrame,
                movesPreviousSubtitles: movesPreviousSubtitles,
                movesFollowingSubtitles: movesFollowingSubtitles
              ) else {
            subtitleTimingPreviewTimelineCache = nil
            subtitleTimingPreviewPresentation = nil
            subtitleTimingEditPreviewDraft = nil
            logAutomation(
                "subtitle_timing_update_failed",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "status": .string("draft_resolution_failed")
                ]
            )
            return
        }
        // SEGEDT1130: a typed time may reach into a stored silence row; the
        // silence row gives way. An overlap with another subtitle is still
        // committed as typed and warned about.
        let updated: [SubtitleSegment]
        if let fitted = SubtitleTimelineRows.fittingStoredSilenceRows(
            in: resolution.subtitles,
            fps: videoState.normalizedFPS
        ) {
            updated = fitted
        } else {
            updated = resolution.subtitles
        }
        let editedRow = updated.first(where: { $0.id == segmentID }) ?? subtitles[index]
        guard updated != subtitles else {
            subtitleTimingPreviewTimelineCache = nil
            subtitleTimingPreviewPresentation = nil
            subtitleTimingEditPreviewDraft = nil
            logAutomation(
                "subtitle_timing_edit_noop",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "start_frame": .int(finalDraft.startFrame),
                    "end_frame": .int(finalDraft.endFrame),
                    "status": .string("unchanged")
                ]
            )
            return
        }
        let before = subtitles
        let beforeNLE = currentNLETimelineEditSnapshot()
        let leadingTranslationFrames = resolution.fillerPlan.leadingTranslationFrames
        let focusFrame = max(0, videoState.currentFrame + leadingTranslationFrames)
        let presentationSourceName = videoState.sourceName
        let presentationResolution = videoState.resolution
        let presentationDetails = videoState.details
        let presentationSourceTimecode = videoState.sourceTimecode
        let cutBoundariesBefore = currentProjectCutBoundariesForPersistence()
        let markersBefore = currentProjectMarkersForPersistence()
        var cutBoundariesAfter = cutBoundariesBefore
        subtitleTimingPreviewTimelineCache = nil
        subtitleTimingPreviewPresentation = nil
        subtitleTimingEditPreviewDraft = nil
        pendingSubtitleTimelineEditScript = .unsupported
        subtitles = updated
        if leadingTranslationFrames > 0 {
            let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
            nleTimelineClips = TaptionTimelineFillerPlanner.translating(
                clips: nleTimelineClips,
                by: leadingTranslationFrames,
                timelineFPS: fps
            )
            waveformSpeechRanges = TaptionTimelineFillerPlanner.translating(
                speechRanges: waveformSpeechRanges,
                by: leadingTranslationFrames,
                timelineFPS: fps
            )
            applyLoadedProjectMarkers(
                TaptionTimelineFillerPlanner.translating(
                    markers: markersBefore,
                    by: leadingTranslationFrames,
                    timelineFPS: fps
                )
            )
            cutBoundariesAfter = TaptionTimelineFillerPlanner.translating(
                cutBoundaries: cutBoundariesBefore,
                by: leadingTranslationFrames,
                timelineFPS: fps
            )
        }
        timelineFillerState = resolution.fillerPlan.state
        if timelineFillerState != beforeNLE.timelineFillerState
            || leadingTranslationFrames > 0 {
            refreshNLETimelinePresentation(
                focusFrame: focusFrame,
                sourceName: presentationSourceName,
                resolution: presentationResolution,
                details: presentationDetails,
                sourceTimecode: presentationSourceTimecode
            )
            timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
                clips: nleTimelineClips,
                cutBoundaries: cutBoundariesAfter,
                totalFrames: max(
                    timelineFillerState.totalFrames,
                    nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
                    cutBoundariesAfter.map(\.frame).max() ?? 0
                )
            )
        }
        selectedSubtitleID = segmentID
        if usesSourceSubtitleStructure {
            let sourceWriteBack = applySourceSubtitleWriteBackIfNeeded(before: before)
            registerSubtitleEditAfterSourceWriteBack(
                before: before,
                overlayCommit: sourceWriteBack?.overlayCommit,
                beforeNLE: beforeNLE,
                afterNLE: currentNLETimelineEditSnapshot()
            )
        } else {
            registerNLETimelineEdit(before: beforeNLE, beforeSubtitles: before)
        }
        statusMessage = AppUIStrings.subtitleTimingEditedMessage
        logAutomation(
            "subtitle_timing_edited",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(before[index].index),
                "start_frame": .int(SubtitleTimeEditing.signedFrame(
                    for: editedRow.start,
                    fps: videoState.normalizedFPS
                )),
                "end_frame": .int(SubtitleTimeEditing.signedFrame(
                    for: editedRow.end,
                    fps: videoState.normalizedFPS
                )),
                "ripple_shift_applied": .bool(resolution.shiftsFollowingSegments),
                "previous_shift_applied": .bool(resolution.shiftsPreviousSegments),
                "status": .string("ok")
            ]
        )
        scheduleNLEMultisourcePlayerRebuild(
            reason: "subtitle_timing_tail_changed",
            focusFrame: focusFrame,
            preservesExistingSpeechRanges: true,
            preservesExistingWaveform: true
        )
        scheduleAutosaveBackupIfNeeded()
    }

    private func subtitleTimingEditResult(
        source: [SubtitleSegment],
        segmentID: UUID,
        startFrame: Int,
        endFrame: Int,
        movesPreviousSubtitles: Bool,
        movesFollowingSubtitles: Bool
    ) -> SubtitleTimingEditResolution? {
        guard let index = source.firstIndex(where: { $0.id == segmentID }) else {
            return nil
        }
        let fps = FrameClockSync.normalizeFPS(videoState.normalizedFPS)
        let requestedEndFrame = max(startFrame + 1, endFrame)
        let originalStart = SubtitleTimeEditing.signedFrame(
            for: source[index].start,
            fps: fps
        )
        let originalEnd = max(
            originalStart + 1,
            SubtitleTimeEditing.signedFrame(for: source[index].end, fps: fps)
        )
        let startDelta = startFrame - originalStart
        let endDelta = requestedEndFrame - originalEnd
        let isWholeSegmentMove = startDelta != 0 && startDelta == endDelta
        let shiftsPreviousSegments = isWholeSegmentMove && movesPreviousSubtitles
        let shiftsFollowingSegments = isWholeSegmentMove && movesFollowingSubtitles
        var result = source
        guard isWholeSegmentMove else {
            result[index] = source[index].updatingSignedTiming(
                startFrame: startFrame,
                endFrame: requestedEndFrame,
                fps: fps
            )
            return subtitleTimingEditResolution(
                movedSubtitles: result,
                changedRange: index..<(index + 1),
                shiftsPreviousSegments: false,
                shiftsFollowingSegments: false,
                fps: fps,
                allowsTimelineExtension: false
            )
        }

        if !shiftsPreviousSegments, shiftsFollowingSegments, index > source.startIndex {
            let previousEnd = SubtitleTimeEditing.signedFrame(
                for: source[index - 1].end,
                fps: fps
            )
            guard startFrame >= previousEnd else { return nil }
        }
        if shiftsPreviousSegments, !shiftsFollowingSegments, index < source.index(before: source.endIndex) {
            let nextStart = SubtitleTimeEditing.signedFrame(
                for: source[index + 1].start,
                fps: fps
            )
            guard requestedEndFrame <= nextStart else { return nil }
        }
        let lowerBound = shiftsPreviousSegments ? source.startIndex : index
        let upperBound = shiftsFollowingSegments ? source.endIndex : index + 1
        for offset in lowerBound..<upperBound {
            let rowStart = SubtitleTimeEditing.signedFrame(
                for: source[offset].start,
                fps: fps
            )
            let rowEnd = max(
                rowStart + 1,
                SubtitleTimeEditing.signedFrame(for: source[offset].end, fps: fps)
            )
            result[offset] = source[offset].updatingSignedTiming(
                startFrame: rowStart + startDelta,
                endFrame: rowEnd + startDelta,
                fps: fps
            )
        }
        return subtitleTimingEditResolution(
            movedSubtitles: result,
            changedRange: lowerBound..<upperBound,
            shiftsPreviousSegments: shiftsPreviousSegments,
            shiftsFollowingSegments: shiftsFollowingSegments,
            fps: fps,
            allowsTimelineExtension: true
        )
    }

    private func subtitleTimingEditResolution(
        movedSubtitles: [SubtitleSegment],
        changedRange: Range<Int>,
        shiftsPreviousSegments: Bool,
        shiftsFollowingSegments: Bool,
        fps: Double,
        allowsTimelineExtension: Bool
    ) -> SubtitleTimingEditResolution {
        guard allowsTimelineExtension else {
            return SubtitleTimingEditResolution(
                subtitles: movedSubtitles,
                changedRange: changedRange,
                shiftsPreviousSegments: shiftsPreviousSegments,
                shiftsFollowingSegments: shiftsFollowingSegments,
                fillerPlan: TaptionTimelineFillerExtensionPlan(
                    state: timelineFillerState,
                    leadingTranslationFrames: 0,
                    trailingExtensionFrames: 0
                )
            )
        }
        let movedRows = movedSubtitles[changedRange]
        let minimumStartFrame = movedRows.map {
            SubtitleTimeEditing.signedFrame(for: $0.start, fps: fps)
        }.min() ?? 0
        let maximumEndFrame = movedRows.map {
            SubtitleTimeEditing.signedFrame(for: $0.end, fps: fps)
        }.max() ?? 0
        let canvas = canvasVideoState.resolution
        let plan = TaptionTimelineFillerPlanner.extensionPlan(
            existing: timelineFillerState,
            currentTimelineEndFrame: max(
                canvasVideoState.totalFrames,
                nleTimelineTotalFrames
            ),
            requestedMinimumSubtitleStartFrame: minimumStartFrame,
            requestedMaximumSubtitleEndFrame: maximumEndFrame,
            fps: fps,
            canvasWidth: Int(canvas.width.rounded()),
            canvasHeight: Int(canvas.height.rounded())
        )
        guard plan.leadingTranslationFrames > 0 else {
            return SubtitleTimingEditResolution(
                subtitles: movedSubtitles,
                changedRange: changedRange,
                shiftsPreviousSegments: shiftsPreviousSegments,
                shiftsFollowingSegments: shiftsFollowingSegments,
                fillerPlan: plan
            )
        }
        let translated = movedSubtitles.map { subtitle in
            let rowStart = SubtitleTimeEditing.signedFrame(
                for: subtitle.start,
                fps: fps
            )
            let rowEnd = max(
                rowStart + 1,
                SubtitleTimeEditing.signedFrame(for: subtitle.end, fps: fps)
            )
            return subtitle.updatingSignedTiming(
                startFrame: rowStart + plan.leadingTranslationFrames,
                endFrame: rowEnd + plan.leadingTranslationFrames,
                fps: fps
            )
        }
        return SubtitleTimingEditResolution(
            subtitles: translated,
            changedRange: translated.indices,
            shiftsPreviousSegments: shiftsPreviousSegments,
            shiftsFollowingSegments: shiftsFollowingSegments,
            fillerPlan: plan
        )
    }

    func addSubtitleRow() {
        let before = subtitles
        let nextIndex = nextSubtitlePersistentIndex(in: before)
        // Build the new row on the clip frame grid (preserving the prior 0.1 s
        // gap and 1.0 s default length as whole-frame counts) so the fabricated
        // timing does not persist off-grid seconds.
        let fps = canvasVideoState.normalizedFPS
        let prevEndFrame = subtitles.last.map {
            FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest)
        } ?? 0
        let gapFrames = subtitles.isEmpty
            ? 0
            : max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .nearest))
        let defaultLengthFrames = max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .nearest))
        let startFrame = prevEndFrame + gapFrames
        let endFrame = startFrame + defaultLengthFrames
        let start = FrameClockSync.time(for: startFrame, fps: fps)
        let end = FrameClockSync.time(for: endFrame, fps: fps)
        let newSegment = SubtitleSegment(
            index: nextIndex,
            start: start,
            end: end,
            text: "",
            isGap: true,
            source: SubtitleSegment.manualAddRowSource
        )
        subtitles.append(newSegment)
        selectedSubtitleID = newSegment.id
        registerSubtitleEdit(
            before: before,
            beforeRange: before.count..<before.count,
            afterRange: before.count..<(before.count + 1)
        )
        statusMessage = AppUIStrings.subtitleRowAddedMessage
        logAutomation(
            "subtitle_row_added",
            fields: [
                "index": .int(newSegment.index),
                "start_sec": .double(newSegment.start),
                "end_sec": .double(newSegment.end),
                "text_length": .int(newSegment.text.count),
                "status": .string("ok")
            ]
        )
    }

    func deleteSubtitleRow(for segmentID: UUID) {
        guard let targetSegment = subtitle(for: segmentID) else { return }

        if targetSegment.isGap {
            deleteSilenceSegment(targetSegment)
            return
        }

        guard let index = subtitleIndex(for: segmentID) else { return }

        let before = subtitles
        let deletedIndex = before[index].index
        var updated = before
        // Owner-approved commercial-NLE UX candidate: ripple-delete (opt-in,
        // delete-only). Shift following segments earlier by the deleted span
        // *before* removing it so the hole closes; default-off contract keeps
        // the legacy simple remove.
        var rippleApplied = false
        if TimelineRippleEditPolicy.usesRippleOnDelete,
           let delta = TimelineRippleEditPolicy.deleteRippleDelta(
               deletedStart: targetSegment.start,
               deletedEnd: targetSegment.end
           ) {
            applyRippleShift(
                toFollowingSegments: &updated,
                startingAfterIndex: index,
                delta: delta
            )
            rippleApplied = true
        }
        updated.remove(at: index)
        let beforeRange = rippleApplied
            ? index..<before.count
            : index..<(index + 1)
        if rippleApplied {
            subtitles = updated
        } else {
            commitSubtitles(
                updated,
                replacingBeforeRange: beforeRange
            )
        }
        clearSubtitleTransientState(for: segmentID)
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            afterRange: rippleApplied
                ? index..<subtitles.count
                : index..<index
        )
        statusMessage = AppUIStrings.subtitleRowDeletedMessage
        logAutomation(
            "subtitle_row_deleted",
            fields: [
                "index": .int(deletedIndex),
                "remaining_count": .int(subtitles.count),
                "ripple_applied": .bool(rippleApplied),
                "status": .string("ok")
            ]
        )
    }

    func assignNextSpeaker(to segmentID: UUID, lineIndex: Int? = nil, lineCount: Int? = nil) {
        guard let index = subtitleIndex(for: segmentID),
              let current = editableSubtitle(for: segmentID) else { return }
        let updated: SubtitleSegment
        let assignedSpeaker: String?

        if let lineIndex, let lineCount {
            let currentAssignments = current.resolvedSpeakerLineAssignments(lineCount: lineCount)
            let currentLineSpeaker = currentAssignments.indices.contains(lineIndex)
                ? currentAssignments[lineIndex]
                : nil
            let nextSpeaker = SpeakerPresentation.nextLineSpeakerID(after: currentLineSpeaker)
            assignedSpeaker = nextSpeaker
            updated = current.updatingSpeakerLineAssignment(
                nextSpeaker,
                at: lineIndex,
                visibleLineCount: lineCount
            )
        } else {
            let nextSpeaker = SpeakerPresentation.nextSpeakerID(after: current.speaker)
            assignedSpeaker = nextSpeaker
            updated = current.updatingSpeaker(nextSpeaker)
        }
        guard updated != current else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
        statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
        logAutomation(
            "subtitle_speaker_assigned",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "speaker": .string(assignedSpeaker ?? "none"),
                "line_index": .int(lineIndex ?? -1),
                "status": .string("ok")
            ]
        )
    }

    /// Owner (07-26): direct speaker assignment from the subtitle editor row's
    /// speaker badge picker. Sets exactly the picked speaker (or none) on the
    /// one targeted row — subtitle timing, text and row count never change —
    /// and records the change through the same undo history as the cycling
    /// `assignNextSpeaker` path.
    func assignSpeaker(
        _ speakerID: String?,
        to segmentID: UUID,
        lineIndex: Int? = nil,
        lineCount: Int? = nil
    ) {
        guard let index = subtitleIndex(for: segmentID),
              let current = editableSubtitle(for: segmentID) else { return }
        let normalizedSpeaker = SpeakerPresentation.normalizedStoredSpeaker(speakerID)
        let updated: SubtitleSegment
        if let lineIndex, let lineCount {
            // Semantic no-op guard: re-picking the line's current speaker must
            // not materialize the line-assignment array into a fake undo entry.
            let currentAssignments = current.resolvedSpeakerLineAssignments(lineCount: lineCount)
            let currentLineSpeaker = currentAssignments.indices.contains(lineIndex)
                ? currentAssignments[lineIndex]
                : nil
            guard SpeakerPresentation.normalizedStoredSpeaker(currentLineSpeaker) != normalizedSpeaker else {
                return
            }
            updated = current.updatingSpeakerLineAssignment(
                normalizedSpeaker,
                at: lineIndex,
                visibleLineCount: lineCount
            )
        } else {
            updated = current.updatingSpeaker(normalizedSpeaker)
        }
        guard updated != current else { return }

        let before = subtitles
        subtitles[index] = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<(index + 1),
            afterRange: index..<(index + 1)
        )
        statusMessage = AppUIStrings.subtitleSpeakerAssignedMessage
        logAutomation(
            "subtitle_speaker_assigned",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "speaker": .string(normalizedSpeaker ?? "none"),
                "line_index": .int(lineIndex ?? -1),
                "source": .string("speaker_picker"),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func applySubtitleDurationWithRipple(for segmentID: UUID, newDuration: TimeInterval) -> Bool {
        guard let index = subtitleIndex(for: segmentID),
              let current = subtitle(for: segmentID),
              !current.isGap else { return false }
        let minimumDuration = max(0.1, 1.0 / max(canvasVideoState.normalizedFPS, 1))
        let resolvedDuration = max(
            minimumDuration,
            newDuration.isFinite ? newDuration : minimumDuration
        )
        // PROPTS1130: the edit is made in whole frames. In seconds, 0.1 s is
        // not a frame multiple at 59.94/29.97/23.976 fps, so the rows after
        // this one left the frame grid and were reported as overlapping; and
        // a row already shorter than 0.1 s pushed the rows after it by less
        // than it grew.
        let fps = canvasVideoState.normalizedFPS
        let currentRange = FrameClockSync.segmentFrameRange(for: current, fps: fps)
        let minimumFrames = max(1, FrameClockSync.frame(for: minimumDuration, fps: fps, mode: .ceil))
        let resolvedFrames = max(
            minimumFrames,
            FrameClockSync.frame(for: resolvedDuration, fps: fps, mode: .nearest)
        )
        let deltaFrames = resolvedFrames - (currentRange.upperBound - currentRange.lowerBound)
        guard deltaFrames != 0 else { return false }
        let delta = FrameClockSync.time(for: abs(deltaFrames), fps: fps) * (deltaFrames < 0 ? -1 : 1)

        let before = subtitles
        let updatedCurrent = current.updatingTiming(
            startFrame: currentRange.lowerBound,
            endFrame: currentRange.lowerBound + resolvedFrames,
            fps: fps
        )
        var updated = subtitles
        updated[index] = updatedCurrent

        applyRippleShift(
            toFollowingSegments: &updated,
            startingAfterIndex: index,
            delta: delta
        )

        subtitles = updated
        selectedSubtitleID = segmentID
        registerSubtitleEdit(
            before: before,
            beforeRange: index..<before.count,
            afterRange: index..<subtitles.count
        )
        statusMessage = AppUIStrings.subtitleTimingEditedMessage
        logAutomation(
            "subtitle_duration_ripple_applied",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(current.index),
                "delta_sec": .double(delta),
                "new_duration_sec": .double(resolvedDuration),
                "status": .string("ok")
            ]
        )
        return true
    }

    func splitSubtitleSegment(
        segmentID: UUID,
        splitFrame requestedSplitFrame: Int,
        leftText rawLeftText: String,
        rightText rawRightText: String
    ) {
        guard let index = subtitleIndex(for: segmentID),
              subtitles.indices.contains(index),
              !subtitles[index].isGap else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }

        let fps = canvasVideoState.normalizedFPS
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        let current = subtitles[index]
        let startFrame = FrameTimeQuantizer.frame(for: current.start, rate: frameRate, mode: .nearest)
        let endFrame = max(
            startFrame + 1,
            FrameTimeQuantizer.frame(for: current.end, rate: frameRate, mode: .nearest)
        )
        let minimumFrames = max(
            1,
            FrameTimeQuantizer.frame(for: 0.1, rate: frameRate, mode: .ceil)
        )
        let isAlreadyNormalizedSingleLine = !rawLeftText.isEmpty
            && !rawLeftText.contains("\r")
            && !rawLeftText.contains("\n")
            && rawLeftText.first?.isWhitespace == false
            && rawLeftText.last?.isWhitespace == false
            && !rawLeftText.hasPrefix("-")
        let leftText = isAlreadyNormalizedSingleLine
            ? rawLeftText
            : splitTextWithoutLeadingDash(rawLeftText)
        let sharesRawText = rawRightText == rawLeftText
        let rightText = sharesRawText
            ? leftText
            : splitTextWithoutLeadingDash(rawRightText)
        guard !leftText.isEmpty || !rightText.isEmpty,
              let split = SubtitleSegmentInteractionEngineAdapter.splitRange(
                SubtitleBoundaryFrameRange(startFrame: startFrame, endFrame: endFrame),
                at: requestedSplitFrame,
                minimumSideFrames: minimumFrames,
                leadingIsSilence: leftText.isEmpty,
                trailingIsSilence: rightText.isEmpty
              ) else {
            statusMessage = AppUIStrings.subtitleSplitUnavailableMessage
            return
        }
        let splitFrame = split.leading.endFrame

        if leftText.isEmpty {
            let nextPersistentIndex = nextSubtitlePersistentIndex()
            let silence = SubtitleTimelineRows.silenceSegment(
                startFrame: startFrame,
                endFrame: splitFrame,
                fps: fps,
                index: current.index
            )
            let right = preanalyzingSpeakerAvatarPerformance(in: SubtitleSegment(
                index: nextPersistentIndex,
                start: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
                end: FrameTimeQuantizer.time(for: endFrame, rate: frameRate),
                text: rawRightText,
                speaker: current.speaker,
                speakerLineAssignments: current.speakerLineAssignments,
                speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
                isGap: false,
                source: current.source
            ))

            let before = subtitles
            var updated = before
            updated[index] = silence
            updated.insert(right, at: index + 1)
            commitSubtitles(
                updated,
                replacingBeforeRange: index..<(index + 1)
            )
            selectedSubtitleID = right.id
            registerSubtitleEdit(
                before: before,
                beforeRange: index..<(index + 1),
                afterRange: index..<(index + 2)
            )
            statusMessage = AppUIStrings.subtitleSplitMessage
            logAutomation(
                "subtitle_segment_split_with_leading_silence",
                fields: [
                    "segment_id": .string(segmentID.uuidString),
                    "start_frame": .int(startFrame),
                    "split_frame": .int(splitFrame),
                    "end_frame": .int(endFrame),
                    "status": .string("ok")
                ]
            )
            return
        }

        let before = subtitles
        let nextPersistentIndex = nextSubtitlePersistentIndex()
        let rawLeft = SubtitleSegment(
            id: current.id,
            index: current.index,
            start: FrameTimeQuantizer.time(for: startFrame, rate: frameRate),
            end: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
            text: leftText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: false,
            source: current.source
        )
        // An empty text half is silence at the same requested frame. Never
        // redistribute the duration or invent a third caption on confirmation.
        let rawRight = rightText.isEmpty ? SubtitleTimelineRows.silenceSegment(
            startFrame: splitFrame,
            endFrame: endFrame,
            fps: fps,
            index: nextPersistentIndex
        ) : SubtitleSegment(
            index: nextPersistentIndex,
            start: FrameTimeQuantizer.time(for: splitFrame, rate: frameRate),
            end: FrameTimeQuantizer.time(for: endFrame, rate: frameRate),
            text: rightText,
            speaker: current.speaker,
            speakerLineAssignments: current.speakerLineAssignments,
            speakerAvatarLinePerformances: current.speakerAvatarLinePerformances,
            isGap: false,
            source: current.source
        )
        // Reusing identical text keeps the already-computed avatar line
        // performance exact and removes analysis work from the input frame.
        // Text-changing splits retain the previous semantic behavior.
        let left = leftText == current.text
            ? rawLeft
            : preanalyzingSpeakerAvatarPerformance(in: rawLeft)
        let right = rawRight.isGap || rightText == current.text
            ? rawRight
            : preanalyzingSpeakerAvatarPerformance(in: rawRight)
        // Build the count-changing document once at its final capacity. Copying
        // `before`, mutating one element and then inserting into an exact-size
        // COW buffer moved the 1,000-caption tail twice on the split callback.
        var updated: [SubtitleSegment] = []
        updated.reserveCapacity(before.count + 1)
        updated.append(contentsOf: before[..<index])
        updated.append(left)
        updated.append(right)
        updated.append(contentsOf: before[(index + 1)..<before.endIndex])
        let beforeRange = index..<(index + 1)
        commitSubtitles(updated, replacingBeforeRange: beforeRange)
        // The model now owns the committed array. Release this function's
        // second full reference before history/dirty-state publication; only
        // the exact replacement rows are needed from here.
        updated.removeAll(keepingCapacity: false)
        selectedSubtitleID = right.isGap ? left.id : right.id
        registerSubtitleEdit(
            before: before,
            beforeRange: beforeRange,
            inserted: [left, right]
        )
        if statusMessage != AppUIStrings.subtitleSplitMessage {
            statusMessage = AppUIStrings.subtitleSplitMessage
        }
        // `subtitles` already published the ordered, revision-stamped
        // `subtitle_committed_presentation_published` record. Do not enqueue a
        // second split-only diagnostic from this input callback: Dispatch work
        // allocation occasionally made an otherwise bounded split miss the
        // 240 Hz tail budget. The committed packet retains the exact resulting
        // frame ranges and is the canonical cross-surface evidence.
    }
}
