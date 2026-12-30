import Foundation
import Combine

// MARK: - Subtitle Edit & Undo & Autosave Extension
extension ContentViewModel {
    /// Resolves the id -> offset map for `subtitles`, keyed on `subtitleSourceRevision`.
    ///
    /// This used to key on `timelineSourceFingerprint`, an O(N) 5-field-per-segment
    /// hash computed BEFORE the cache lookup — so the "hit" path was O(N) and every
    /// `subtitle(for:)` in the app paid a full-document hash. `subtitles.didSet`
    /// already advances `subtitleSourceRevision` and nils this cache, so the content
    /// hash was re-deriving a fact the revision counter already carries. The revision
    /// is strictly more conservative (it advances on every mutation), so it can never
    /// serve a stale map. This matches every sibling cache (see the
    /// `ScriptEditableSegmentsCache` construction in `ContentViewModel+SubtitleSegmentEdit`).
    ///
    /// Takes no array parameter on purpose: the signature describes `self.subtitles`,
    /// so accepting an arbitrary array could stamp self's revision onto a map built
    /// from a different array.
    func resolvedSubtitleIndexByIDCache() -> SubtitleIndexByIDCache {
        if let cache = subtitleIndexByIDCache,
           cache.signature == subtitleSourceRevision {
            return cache
        }

        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(subtitles.count)
        for (index, segment) in subtitles.enumerated() {
            indexByID[segment.id] = index
        }
        let cache = SubtitleIndexByIDCache(signature: subtitleSourceRevision, indexByID: indexByID)
        subtitleIndexByIDCache = cache
        return cache
    }

    /// Pays bounded O(subtitles + clips) preparation during project loading so
    /// the first edit, drag, snap, play, and playhead lookup reuse hot memory.
    ///
    /// Original media frames are deliberately excluded. Waveform loading keeps
    /// using its existing memory/disk pyramid cache, while this method retains
    /// only compact indexes and immutable timeline snapshots.
    @discardableResult
    func prewarmLoadedProjectEditingRuntime(
        source: String
    ) -> [String: AutomationLogValue] {
        // Source-subtitle structure: the displayed caption lane is a pure
        // projection, so derive it before the caches below are built from it.
        // Guarded inside: a store with no content for the timeline's sources
        // (domains not hydrated yet) never wipes a loaded document.
        if usesSourceSubtitleStructure {
            reprojectSourceSubtitles(reason: "project_open_prewarm")
        }
        let started = ProcessInfo.processInfo.systemUptime
        guard !subtitles.isEmpty || !nleTimelineClips.isEmpty else {
            let fields: [String: AutomationLogValue] = [
                "source": .string(source),
                "status": .string("skipped_empty_project")
            ]
            logAutomation("project_editing_runtime_prewarm_skipped", fields: fields)
            return fields
        }

        let subtitleIndex = resolvedSubtitleIndexByIDCache()
        let timeline = timelineDerivedState()
        let tabTimingLookupContext = resolvedTabTimingLookupContext(
            fps: canvasVideoState.normalizedFPS,
            totalFrames: timeline.timelineTotalFrames
        ).context
        playbackTimelineCacheSnapshot = timeline
        prewarmPlayheadSnapCandidateCacheForProjectLoad()

        let prewarmsNLEClipIndex = nleTimelineClips.count > 1
        if prewarmsNLEClipIndex {
            _ = syncedNLEClipID(at: videoState.currentFrame)
        }

        let elapsedMilliseconds =
            max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
        let fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "subtitle_count": .int(subtitles.count),
            "subtitle_index_count": .int(subtitleIndex.indexByID.count),
            "tab_timing_lookup_count": .int(tabTimingLookupContext.rows.count),
            "displayed_subtitle_count": .int(timeline.displayedSubtitles.count),
            "timeline_subtitle_count": .int(timeline.timelineSubtitles.count),
            "editor_subtitle_count": .int(timeline.editorSubtitles.count),
            "nle_clip_count": .int(nleTimelineClips.count),
            "playback_snapshot_installed": .bool(true),
            "playhead_snap_index_prewarmed": .bool(true),
            "nle_clip_index_prewarmed": .bool(prewarmsNLEClipIndex),
            "elapsed_ms": .double(elapsedMilliseconds),
            "status": .string("ok")
        ]
        logAutomation(
            "project_editing_runtime_prewarmed",
            fields: fields
        )
        return fields
    }

    func subtitleIndex(for segmentID: UUID) -> Int? {
        if let cache = subtitleIndexByIDCache,
           cache.signature == subtitleSourceRevision {
            return cache.indexByID[segmentID]
        }
        if let timelineCache,
           timelineCache.signature.sourceFingerprint == subtitleSourceRevision,
           let sourceOffset = timelineCache.displayedSubtitleFrameIndex
            .sourceOffset(id: segmentID),
           subtitles.indices.contains(sourceOffset),
           subtitles[sourceOffset].id == segmentID {
            return sourceOffset
        }
        return resolvedSubtitleIndexByIDCache().indexByID[segmentID]
    }

    func subtitle(for segmentID: UUID) -> SubtitleSegment? {
        if let index = subtitleIndex(for: segmentID) {
            return subtitles[index]
        }
        return timelineSubtitles.first(where: { $0.id == segmentID })
    }

    func editableSubtitle(for segmentID: UUID) -> SubtitleSegment? {
        return subtitle(for: segmentID)
    }

    func prioritizeErrorSegmentsForPanelDisplay(
        _ segments: [SubtitleSegment],
        overlappingSubtitleIDs: Set<UUID>
    ) -> [SubtitleSegment] {
        segments.sorted { lhs, rhs in
            if lhs.start != rhs.start {
                return lhs.start < rhs.start
            }
            if lhs.end != rhs.end {
                return lhs.end < rhs.end
            }
            let lhsHasError = !lhs.isGap && overlappingSubtitleIDs.contains(lhs.id)
            let rhsHasError = !rhs.isGap && overlappingSubtitleIDs.contains(rhs.id)
            if lhsHasError != rhsHasError {
                return lhsHasError && !rhsHasError
            }
            if lhs.index != rhs.index {
                return lhs.index < rhs.index
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    @discardableResult
    func undoSubtitleEdit() -> Bool {
        let diagnosticBeforeRevision = subtitleSourceRevision
        wordCorrectionLearning.cancelPending()
        // Owner directive: closing the video / the subtitles is undoable. The
        // close is by construction the most recent action, so LIFO order puts
        // the restore ahead of every per-edit entry — and it must, because a
        // video close tears down the clips those entries' NLE snapshots
        // reference.
        if !closedEditorRestorePoints.isEmpty, restoreClosedEditorSession() {
            return true
        }
        let currentNLE = currentNLETimelineEditSnapshot()
        let markersBeforeRestore = timelineMarkers.markers
        let frameBeforeRestore = videoState.currentFrame
        guard let restore = subtitleEditHistory.undo(
            current: subtitles,
            currentNLE: currentNLE
        ) else {
            canUndoSubtitleEdit = false
            canRedoSubtitleEdit = subtitleEditHistory.canRedo
            subtitleEditHistoryFocusTarget = nil
            statusMessage = AppUIStrings.subtitleUndoUnavailableMessage
            logAutomation("subtitle_edit_undo_unavailable", fields: ["status": .string("empty")])
            return false
        }

        let previousSubtitles = restore.subtitles
        let subtitlesBeforeRestore = subtitles
        if restore.changesSubtitles, let replacement = restore.subtitleReplacement {
            commitSubtitles(previousSubtitles, replacingBeforeRange: replacement.currentRange)
        } else if restore.translationTextEdit == nil {
            subtitles = previousSubtitles
        }
        // A translation-only entry must not republish the source subtitles:
        // that advances the source revision and makes the track stale.
        if let translationTextEdit = restore.translationTextEdit {
            restoreSubtitleTranslationTexts(translationTextEdit)
        }
        if let nleSnapshot = restore.nleSnapshot {
            restoreNLETimelineEditSnapshot(nleSnapshot, reason: "history_undo", restoresPlayback: false)
        }
        if let markers = restore.markers {
            timelineMarkers = TimelineMarkerStore(markers: markers)
            refreshMarkerUnsavedChanges()
        }
        if let subtitleStyle = restore.subtitleStyle {
            subtitleStyleSettings = subtitleStyle.normalized
        }
        if let videoCanvasDisplaySettings = restore.videoCanvasDisplaySettings {
            self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        }
        if let typingEffect = restore.typingEffect {
            subtitleTypingEffect = typingEffect
            refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        }
        if let emphasis = restore.emphasis {
            subtitleEmphasis = emphasis
            refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        }
        if let decorData = restore.decor {
            restoreDecorFromHistory(decorData)
        }
        if usesSourceSubtitleStructure,
           let overlays = restore.sourceOverlays {
            // Undo operates at overlay-revision granularity: restore the
            // overlay table the entry captured, then re-derive the displayed
            // array from projection so the document, the overlay and the clip
            // list agree again (the restored splice and the reprojection must
            // be value-identical; the projection is the truth).
            restoreSourceSubtitleOverlays(overlays)
            reprojectSourceSubtitles(reason: "history_undo")
        }
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        focusAfterSubtitleHistoryRestore(
            restore, before: subtitlesBeforeRestore, beforeNLE: currentNLE,
            beforeMarkers: markersBeforeRestore, fallbackFrame: frameBeforeRestore, reason: "history_undo"
        )
        refreshSubtitleUnsavedChangesAfterHistoryRestore(restore, before: subtitlesBeforeRestore)
        subtitleEditHapticProvider.triggerMediumFeedback()
        statusMessage = AppUIStrings.subtitleUndoAppliedMessage
        logAutomation(
            "subtitle_edit_undone",
            fields: [
                "before_subtitles_revision": .int(diagnosticBeforeRevision),
                "subtitles_revision": .int(subtitleSourceRevision),
                "mutation_id": .string(diagnosticBeforeRevision == subtitleSourceRevision
                    ? "" : "subtitle-r\(subtitleSourceRevision)"),
                "frame_before": .int(frameBeforeRestore),
                "current_frame": .int(videoState.currentFrame),
                "selected_segment_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "segment_count": .int(subtitles.count),
                "nle_clip_count": .int(nleTimelineClips.count),
                "restored_nle_snapshot": .bool(restore.nleSnapshot != nil),
                "remaining_undo_count": .int(subtitleEditHistory.undoCount),
                "remaining_redo_count": .int(subtitleEditHistory.redoCount),
                "status": .string("ok")
            ]
        )
        return true
    }

    @discardableResult
    func redoSubtitleEdit() -> Bool {
        let diagnosticBeforeRevision = subtitleSourceRevision
        wordCorrectionLearning.cancelPending()
        let currentNLE = currentNLETimelineEditSnapshot()
        let markersBeforeRestore = timelineMarkers.markers
        let frameBeforeRestore = videoState.currentFrame
        guard let restore = subtitleEditHistory.redo(
            current: subtitles,
            currentNLE: currentNLE
        ) else {
            canUndoSubtitleEdit = isSubtitleUndoAvailable
            canRedoSubtitleEdit = false
            subtitleEditHistoryFocusTarget = nil
            statusMessage = AppUIStrings.subtitleRedoUnavailableMessage
            logAutomation("subtitle_edit_redo_unavailable", fields: ["status": .string("empty")])
            return false
        }

        let nextSubtitles = restore.subtitles
        let subtitlesBeforeRestore = subtitles
        if restore.changesSubtitles, let replacement = restore.subtitleReplacement {
            commitSubtitles(nextSubtitles, replacingBeforeRange: replacement.currentRange)
        } else if restore.translationTextEdit == nil {
            subtitles = nextSubtitles
        }
        if let translationTextEdit = restore.translationTextEdit {
            restoreSubtitleTranslationTexts(translationTextEdit)
        }
        if let markers = restore.markers {
            timelineMarkers = TimelineMarkerStore(markers: markers)
            refreshMarkerUnsavedChanges()
        }
        if let subtitleStyle = restore.subtitleStyle {
            subtitleStyleSettings = subtitleStyle.normalized
        }
        if let videoCanvasDisplaySettings = restore.videoCanvasDisplaySettings {
            self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        }
        if let typingEffect = restore.typingEffect {
            subtitleTypingEffect = typingEffect
            refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        }
        if let emphasis = restore.emphasis {
            subtitleEmphasis = emphasis
            refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        }
        if let decorData = restore.decor {
            restoreDecorFromHistory(decorData)
        }
        if let nleSnapshot = restore.nleSnapshot {
            restoreNLETimelineEditSnapshot(nleSnapshot, reason: "history_redo", restoresPlayback: false)
        }
        if usesSourceSubtitleStructure,
           let overlays = restore.sourceOverlays {
            restoreSourceSubtitleOverlays(overlays)
            reprojectSourceSubtitles(reason: "history_redo")
        }
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        focusAfterSubtitleHistoryRestore(
            restore, before: subtitlesBeforeRestore, beforeNLE: currentNLE,
            beforeMarkers: markersBeforeRestore, fallbackFrame: frameBeforeRestore, reason: "history_redo"
        )
        refreshSubtitleUnsavedChangesAfterHistoryRestore(restore, before: subtitlesBeforeRestore)
        subtitleEditHapticProvider.triggerMediumFeedback()
        statusMessage = AppUIStrings.subtitleRedoAppliedMessage
        logAutomation(
            "subtitle_edit_redone",
            fields: [
                "before_subtitles_revision": .int(diagnosticBeforeRevision),
                "subtitles_revision": .int(subtitleSourceRevision),
                "mutation_id": .string(diagnosticBeforeRevision == subtitleSourceRevision
                    ? "" : "subtitle-r\(subtitleSourceRevision)"),
                "frame_before": .int(frameBeforeRestore),
                "current_frame": .int(videoState.currentFrame),
                "selected_segment_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "segment_count": .int(subtitles.count),
                "nle_clip_count": .int(nleTimelineClips.count),
                "restored_nle_snapshot": .bool(restore.nleSnapshot != nil),
                "remaining_undo_count": .int(subtitleEditHistory.undoCount),
                "remaining_redo_count": .int(subtitleEditHistory.redoCount),
                "status": .string("ok")
            ]
        )
        return true
    }

    var subtitleHistoryNavigationAnchor: SubtitleEditHistoryNavigationAnchor {
        SubtitleEditHistoryNavigationAnchor(
            frame: videoState.currentFrame, fps: videoState.normalizedFPS,
            selectedSubtitleID: selectedSubtitleID
        )
    }

    private func focusAfterSubtitleHistoryRestore(
        _ restore: SubtitleEditHistoryRestore, before: [SubtitleSegment],
        beforeNLE: NLETimelineEditSnapshot, beforeMarkers: [TimelineMarker],
        fallbackFrame: Int, reason: String
    ) {
        // Resolve after all source-overlay and clip projections have restored
        // canonical UUIDs/frames. Every UI entry point uses this same callback.
        let target = SubtitleEditHistoryFocusResolver.resolveRestore(
            before: before, after: subtitles, selectionRows: timelineSubtitles,
            beforeNLE: beforeNLE, restoredNLE: restore.nleSnapshot,
            beforeMarkers: beforeMarkers, restoredMarkers: restore.markers,
            anchor: restore.navigationAnchor, fallbackFrame: fallbackFrame,
            fps: videoState.normalizedFPS, totalFrames: editableTimelineTotalFrames
        )
        selectedSubtitleID = target.selectedSubtitleID
        seek(toFrame: target.frame, exact: true, clearsSelection: false, seekSettleReason: reason)
        subtitleEditHistoryFocusTarget = target
        if restore.nleSnapshot != nil {
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason, focusFrame: target.frame, preservesExistingSpeechRanges: true
            )
        }
        logAutomation("subtitle_history_focus_applied", fields: [
            "source": .string(reason), "target_frame": .int(target.frame),
            "presented_frame": .int(videoState.currentFrame),
            "selected_subtitle_id": .string(target.selectedSubtitleID?.uuidString ?? ""),
            "has_recorded_anchor": .bool(restore.navigationAnchor != nil)
        ])
    }

    /// Marker document changes ride the same history as subtitle edits so a
    /// marker add/remove/memo is undoable (owner). The subtitle splice is
    /// empty; only the marker snapshots differ.
    func registerMarkerEdit(before: [TimelineMarker]) {
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeMarkers: before,
            afterMarkers: timelineMarkers.markers,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo { canUndoSubtitleEdit = nextCanUndo }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo { canRedoSubtitleEdit = nextCanRedo }
    }

    /// Registers a canvas-only edit in the shared subtitle history. The empty
    /// subtitle splice keeps older history consumers compatible while the
    /// optional canvas snapshots make resolution/aspect/fit and transform
    /// changes reversible as one atomic document action.
    func registerVideoCanvasDisplaySettingsEdit(
        before: VideoCanvasDisplaySettings,
        after: VideoCanvasDisplaySettings
    ) {
        guard before != after else { return }
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeVideoCanvasDisplaySettings: before,
            afterVideoCanvasDisplaySettings: after,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo { canUndoSubtitleEdit = nextCanUndo }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo { canRedoSubtitleEdit = nextCanRedo }
        subtitleEditHistoryFocusTarget = nil
    }

    /// Registers a style-only edit (`STYPRS1104` preset apply) in the shared
    /// history: an empty subtitle splice plus the two style snapshots, so undo
    /// restores the previous look without touching text, timing or speakers.
    func registerSubtitleStyleEdit(
        before: SubtitleStyleSettings,
        after: SubtitleStyleSettings
    ) {
        guard before.normalized != after.normalized else { return }
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            beforeSubtitleStyle: before.normalized,
            afterSubtitleStyle: after.normalized,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo { canUndoSubtitleEdit = nextCanUndo }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo { canRedoSubtitleEdit = nextCanRedo }
        subtitleEditHistoryFocusTarget = nil
    }

    /// Registers a translation-review apply in the shared history: an empty
    /// subtitle splice plus the changed translated texts, so one Undo restores
    /// the previous translation without touching the source subtitles.
    func registerSubtitleTranslationTextEdit(_ edit: SubtitleTranslationTextEdit) {
        guard !edit.changes.isEmpty else { return }
        subtitleEditHistory.registerChange(
            before: subtitles,
            after: subtitles,
            translationTextEdit: edit,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo { canUndoSubtitleEdit = nextCanUndo }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo { canRedoSubtitleEdit = nextCanRedo }
        subtitleEditHistoryFocusTarget = nil
    }

    func registerSubtitleEdit(before: [SubtitleSegment]) {
        // Source-subtitle structure: translate this commit into source-frame
        // overlay revisions, re-derive the displayed array from projection, and
        // let the history entry carry the overlay snapshots so undo restores
        // the overlay (not just the splice). Legacy projects: no-op nil.
        let writeBack = applySourceSubtitleWriteBackIfNeeded(before: before)
        registerSubtitleEditAfterSourceWriteBack(
            before: before,
            overlayCommit: writeBack?.overlayCommit
        )
    }

    /// Completes history exactly once after a caller has translated a staged
    /// timeline edit into source overlays and published the canonical
    /// projection. Gesture releases use this seam to avoid assigning the
    /// transient timeline array before source write-back.
    /// Zero-CoW single-row text edit registration for both legacy and
    /// `.finalier` source-subtitle projects. Falls back cleanly to the full
    /// `registerSubtitleEdit(before:)` path whenever the source projection is
    /// non-authoritative or multiple non-contiguous clips share one source entry.
    func registerSingleRowTextEdit(
        index: Int,
        previousRow: SubtitleSegment,
        updatedRow: SubtitleSegment,
        preEditSubtitleSourceRevision: Int,
        foldsIntoCompositionEntry: Bool = false
    ) {
        let overlayCommit: SourceSubtitleOverlayCommit?
        if usesSourceSubtitleStructure, latestSourceSubtitleProjection != nil {
            guard let writeBack = applySingleRowTextEditSourceSubtitleWriteBackIfPossible(
                previousRow: previousRow,
                updatedRow: updatedRow,
                preEditSubtitleSourceRevision: preEditSubtitleSourceRevision
            ) else {
                var reconstructedBefore = subtitles
                if reconstructedBefore.indices.contains(index) {
                    reconstructedBefore[index] = previousRow
                }
                registerSubtitleEdit(before: reconstructedBefore)
                return
            }
            overlayCommit = writeBack.overlayCommit
        } else {
            overlayCommit = nil
        }

        if latestWhisperProgressiveSnapshot != nil
            || !whisperProgressiveProtectedRanges.isEmpty
            || !whisperProgressiveRecognizingSegmentIDs.isEmpty
            || previousRow.source == Self.whisperProgressiveRecognitionSourceLabel
            || updatedRow.source == Self.whisperProgressiveRecognitionSourceLabel {
            var reconstructedBefore = subtitles
            if reconstructedBefore.indices.contains(index) {
                reconstructedBefore[index] = previousRow
            }
            syncWhisperProgressiveProtectedRanges(afterUserEditFrom: reconstructedBefore)
        }

        let folded = foldsIntoCompositionEntry
            && subtitleEditHistory.foldTextEditIntoNewest(
                previousRow: previousRow,
                updatedRow: updatedRow,
                afterSourceOverlays: overlayCommit?.afterOverlays
            )
        if !folded {
            subtitleEditHistory.registerSingleRowChange(
                index: index,
                previousRow: previousRow,
                updatedRow: updatedRow,
                beforeSourceOverlays: overlayCommit?.beforeOverlays,
                afterSourceOverlays: overlayCommit?.afterOverlays,
                navigationAnchor: subtitleHistoryNavigationAnchor
            )
        }
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo {
            canUndoSubtitleEdit = nextCanUndo
        }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo {
            canRedoSubtitleEdit = nextCanRedo
        }
        if subtitleEditHistoryFocusTarget != nil {
            subtitleEditHistoryFocusTarget = nil
        }
        inheritSubtitleTypingEffect(from: [previousRow], into: [updatedRow])
        inheritSubtitleEmphasis(from: [previousRow], into: [updatedRow])
        let nextChanges = savedSubtitleBaseline.changes(
            from: [previousRow],
            to: [updatedRow],
            updating: unsavedSubtitleChanges,
            beforeRange: 0..<1,
            afterRange: 0..<1
        )
        if unsavedSubtitleChanges != nextChanges {
            unsavedSubtitleChanges = nextChanges
        }
        scheduleAutosaveBackupIfNeeded()
    }

    func registerSubtitleEditAfterSourceWriteBack(
        before: [SubtitleSegment],
        overlayCommit: SourceSubtitleOverlayCommit?,
        beforeNLE: NLETimelineEditSnapshot? = nil,
        afterNLE: NLETimelineEditSnapshot? = nil
    ) {
        syncWhisperProgressiveProtectedRanges(afterUserEditFrom: before)
        subtitleEditHistory.registerChange(
            before: before,
            after: subtitles,
            beforeNLE: beforeNLE,
            afterNLE: afterNLE,
            beforeSourceOverlays: overlayCommit?.beforeOverlays,
            afterSourceOverlays: overlayCommit?.afterOverlays,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo {
            canUndoSubtitleEdit = nextCanUndo
        }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo {
            canRedoSubtitleEdit = nextCanRedo
        }
        if subtitleEditHistoryFocusTarget != nil {
            subtitleEditHistoryFocusTarget = nil
        }
        inheritSubtitleTypingEffect(from: before, into: subtitles)
        inheritSubtitleEmphasis(from: before, into: subtitles)
        refreshSubtitleUnsavedChanges()
    }

    func registerSubtitleEdit(
        before: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>,
        foldsIntoCompositionEntry: Bool = false
    ) {
        // The reprojection can renumber/reorder rows beyond the edited range,
        // so the range-splice fast path is only sound for legacy documents.
        if usesSourceSubtitleStructure,
           latestSourceSubtitleProjection != nil {
            registerSubtitleEdit(before: before)
            return
        }
        syncWhisperProgressiveProtectedRanges(
            afterUserEditFrom: before,
            beforeRange: beforeRange,
            afterRange: afterRange
        )
        let folded = foldsIntoCompositionEntry
            && beforeRange.count == 1
            && afterRange == beforeRange
            && subtitleEditHistory.foldTextEditIntoNewest(
                previousRow: before[beforeRange.lowerBound],
                updatedRow: subtitles[afterRange.lowerBound]
            )
        if !folded {
            subtitleEditHistory.registerChange(
                before: before,
                after: subtitles,
                beforeRange: beforeRange,
                afterRange: afterRange,
                navigationAnchor: subtitleHistoryNavigationAnchor
            )
        }
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo {
            canUndoSubtitleEdit = nextCanUndo
        }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo {
            canRedoSubtitleEdit = nextCanRedo
        }
        if subtitleEditHistoryFocusTarget != nil {
            subtitleEditHistoryFocusTarget = nil
        }
        if beforeRange.upperBound <= before.count, afterRange.upperBound <= subtitles.count {
            inheritSubtitleTypingEffect(from: before[beforeRange], into: subtitles[afterRange])
            inheritSubtitleEmphasis(from: before[beforeRange], into: subtitles[afterRange])
        }
        refreshSubtitleUnsavedChanges(
            before: before,
            beforeRange: beforeRange,
            afterRange: afterRange
        )
    }

    /// Bounded structural registration for callers that already own the exact
    /// replacement rows. Keeping only those rows across the document commit
    /// reduces split/delete live-array ownership without changing undo or dirty
    /// publication semantics.
    func registerSubtitleEdit(
        before: [SubtitleSegment],
        beforeRange: Range<Int>,
        inserted: [SubtitleSegment]
    ) {
        if usesSourceSubtitleStructure,
           latestSourceSubtitleProjection != nil {
            registerSubtitleEdit(before: before)
            return
        }
        let afterRange = beforeRange.lowerBound..<(beforeRange.lowerBound + inserted.count)
        guard beforeRange.lowerBound >= 0,
              beforeRange.upperBound <= before.count,
              afterRange.upperBound <= subtitles.count,
              subtitles[afterRange].elementsEqual(inserted) else {
            registerSubtitleEdit(before: before)
            return
        }
        syncWhisperProgressiveProtectedRanges(
            afterUserEditFrom: before,
            beforeRange: beforeRange,
            afterRange: afterRange
        )
        subtitleEditHistory.registerChange(
            before: before,
            beforeRange: beforeRange,
            inserted: inserted,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        let nextCanUndo = isSubtitleUndoAvailable
        if canUndoSubtitleEdit != nextCanUndo {
            canUndoSubtitleEdit = nextCanUndo
        }
        let nextCanRedo = subtitleEditHistory.canRedo
        if canRedoSubtitleEdit != nextCanRedo {
            canRedoSubtitleEdit = nextCanRedo
        }
        if subtitleEditHistoryFocusTarget != nil {
            subtitleEditHistoryFocusTarget = nil
        }
        inheritSubtitleTypingEffect(from: before[beforeRange], into: inserted)
        inheritSubtitleEmphasis(from: before[beforeRange], into: inserted)
        let nextChanges = savedSubtitleBaseline.changes(
            from: before,
            updating: unsavedSubtitleChanges,
            beforeRange: beforeRange,
            inserted: inserted
        )
        if unsavedSubtitleChanges != nextChanges {
            unsavedSubtitleChanges = nextChanges
        }
        scheduleAutosaveBackupIfNeeded()
    }

    func registerSubtitleEdit(
        before: [SubtitleSegment],
        changedSegmentIDs: Set<UUID>
    ) {
        if usesSourceSubtitleStructure {
            registerSubtitleEdit(before: before)
            return
        }
        syncWhisperProgressiveProtectedRanges(afterUserEditFrom: before)
        subtitleEditHistory.registerChange(before: before, after: subtitles,
                                           navigationAnchor: subtitleHistoryNavigationAnchor)
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleUnsavedChanges(changedSegmentIDs: changedSegmentIDs)
    }

    func registerNLETimelineEdit(
        before: NLETimelineEditSnapshot,
        beforeSubtitles: [SubtitleSegment]? = nil,
        decorTimeEdit: DecorStudioPolicy.TimeEdit? = nil,
        linkedEdit: NLELinkedEdit? = nil
    ) {
        // An edit made while a cut analysis is running becomes its own step
        // between the analysis cuts made before it and those made after.
        let splitsOpenAnalysisBatch = progressiveClipAnalysisEditSnapshot != nil
            && !isCommittingProgressiveClipAnalysisBatch
        if splitsOpenAnalysisBatch {
            commitProgressiveClipAnalysisCutsBeforeUserEdit(
                userEditBefore: before, userEditBeforeSubtitles: beforeSubtitles
            )
        }
        defer {
            if splitsOpenAnalysisBatch {
                rebaseProgressiveClipAnalysisEditBatchAfterUserEdit()
            }
        }
        let persistentIndexBaseline = beforeSubtitles ?? subtitles
        var subtitleSnapshotBefore = persistentIndexBaseline
        var beforeSourceOverlays: [String: NLESourceSubtitleOverlay]?
        var afterSourceOverlays: [String: NLESourceSubtitleOverlay]?
        if usesSourceSubtitleStructure {
            // A clip edit changes captions only through re-projection (simple
            // move/shorten/reveal) plus any intentional deformation already
            // recorded into the overlay (trim-arrow boundary sync). Whatever a
            // legacy co-mutation wrote into `subtitles` is replaced by the
            // projection truth here; the undo entry's before-side is the
            // previous projection truth so the delta chain stays consistent.
            let overlaysBefore = pendingSourceSubtitleOverlaysBeforeClipEdit
                ?? normalizedSourceSubtitleOverlays
            pendingSourceSubtitleOverlaysBeforeClipEdit = nil
            if let projectionTruthBefore = latestSourceSubtitleProjection.map({
                NLESourceSubtitleProjection.subtitleSegments(for: $0)
            }) {
                subtitleSnapshotBefore = preservingSubtitlePersistentIndices(
                    projectionTruthBefore + persistentIndexBaseline.filter(\.isGap),
                    basedOn: persistentIndexBaseline
                )
            }
            if !before.clipLinks.pins.isEmpty {
                let oldLayout = NLEClipLinkLayout(before.nleTimelineClips, fps: before.nleTimelinePrimaryFPS,
                                                  owners: before.clipLinks.trims)
                subtitleSnapshotBefore = before.clipLinks.applyingPins(subtitleSnapshotBefore, in: oldLayout)
            }
            if reprojectSourceSubtitles(reason: "nle_clip_edit_commit") {
                subtitles = preservingSubtitlePersistentIndices(
                    subtitles,
                    basedOn: persistentIndexBaseline
                )
            }
            let overlaysAfter = normalizedSourceSubtitleOverlays
            if overlaysBefore != overlaysAfter {
                beforeSourceOverlays = overlaysBefore
                afterSourceOverlays = overlaysAfter
            }
        }
        if let beforeSubtitles, beforeSubtitles != subtitles {
            syncWhisperProgressiveProtectedRanges(afterUserEditFrom: beforeSubtitles)
        }
        let decorChange: (before: Data, after: Data)?
        if let linkedEdit {
            decorChange = applyLinkedEdit(linkedEdit, from: before)
        } else {
            decorChange = applyDecorTimeEdit(decorTimeEdit)
        }
        subtitleEditHistory.registerChange(
            before: subtitleSnapshotBefore,
            after: subtitles,
            beforeNLE: before,
            afterNLE: currentNLETimelineEditSnapshot(),
            beforeSourceOverlays: beforeSourceOverlays,
            afterSourceOverlays: afterSourceOverlays,
            beforeDecor: decorChange?.before,
            afterDecor: decorChange?.after,
            navigationAnchor: subtitleHistoryNavigationAnchor
        )
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleUnsavedChanges()
    }

    func resetSubtitleSaveBaseline() {
        // Silence rows are save-visible native project state even when they
        // are still deterministically materialized from a real-cue-only SRT.
        // Baseline the displayed row set so a later reorder highlights only
        // the gaps whose frames actually changed, not every untouched gap that
        // was materialized into the canonical transaction for the first time.
        savedSubtitleBaseline = SubtitleSavedChangeBaseline(timelineSubtitles)
        savedSubtitleStyleBaseline = subtitleStyleSettings.normalized
        savedSubtitleTranslationState = subtitleTranslationState
        savedNLETimelineClips = nleTimelineClips
        savedTimelineFillerState = timelineFillerState
        savedClipLinks = clipLinks
        savedNLEClipTransitions = nleClipTransitions
        savedNLEClipTransitionDetails = nleClipTransitionDetails
        savedSelectedNLEClipID = selectedNLEClipID
        savedNLETimelinePrimaryFPS = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        savedCutBoundaries = currentProjectCutBoundariesForPersistence()
        savedMarkers = currentProjectMarkersForPersistence()
        savedVideoCanvasDisplaySettings = videoCanvasDisplaySettings
        savedSubtitleTypingEffect = subtitleTypingEffect
        savedSubtitleEmphasis = subtitleEmphasis
        decor.markSaved(decor.document)
        savedProjectUserSettings = currentProjectUserSettingsAsset
        hasUnpublishedAudioEnhancementAsset = false
        // The baseline above was built from this exact state, so rescanning the
        // full subtitle document immediately can only produce `.empty`. On a
        // 1,000+ cue project that redundant scan was part of the project-open
        // main-actor stall. Recompute only the independent dirty axes.
        unsavedSubtitleChanges = .empty
        hasUnsavedSubtitleStyleChanges = false
        hasUnsavedSubtitleTranslationChanges = false
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        refreshMarkerUnsavedChanges(scheduleAutosave: false)
        refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: false)
        refreshNLETimelineUnsavedChanges(scheduleAutosave: false)
        refreshProjectUserSettingsUnsavedChanges(scheduleAutosave: false)
        // The running durable save still has to publish its group receipt.
        // Rescheduling here would cancel that very task before its proof read.
        if !instantAutosaveCoalescing.isInFlight {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    var currentProjectUserSettingsAsset: TaptionProjectUserSettingsAsset {
        TaptionProjectUserSettingsAsset(
            subtitleStyle: subtitleStyleSettings,
            editorInterfaceSettings: editorInterfaceSettings,
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            clipAnalysisPrecisionStep: clipAnalysisPrecisionStep,
            autoCutBoundaryDuringVADEnabled: autoCutBoundaryDuringVADEnabled,
            subtitleAutoSnapToCutEnabled: subtitleAutoSnapToCutEnabled,
            silenceCutSplitEnabled: silenceCutSplitEnabled,
            silenceCutAutoDeleteEnabled: silenceCutAutoDeleteEnabled,
            silenceCutMinimumSeconds: silenceCutMinimumSeconds,
            silenceCutSpeechGuardSeconds: silenceCutSpeechGuardSeconds,
            autoCaptionAlignsCutsAndGapsOnStart: autoCaptionAlignsCutsAndGapsOnStart,
            trackpadDetailSearchRate: batchCaptionQueueTrackpadRate
                ?? Double(TrackpadPreciseScrubRatePolicy.initialRate),
            speakerDiarizationEngineID: selectedSpeakerDiarizationEngine.rawValue
        )
    }

    /// A subtitle-only legacy restore changes only its bounded splice, so the
    /// dirty set is updated from that range; anything else rescans every axis.
    private func refreshSubtitleUnsavedChangesAfterHistoryRestore(
        _ restore: SubtitleEditHistoryRestore,
        before: [SubtitleSegment]
    ) {
        guard let replacement = restore.subtitleReplacement,
              !usesSourceSubtitleStructure,
              restore.nleSnapshot == nil,
              restore.markers == nil,
              restore.sourceOverlays == nil,
              restore.subtitleStyle == nil,
              restore.videoCanvasDisplaySettings == nil,
              restore.typingEffect == nil,
              restore.emphasis == nil else {
            refreshSubtitleUnsavedChanges()
            return
        }
        refreshSubtitleUnsavedChanges(
            before: before,
            beforeRange: replacement.currentRange,
            afterRange: replacement.restoredRange
        )
    }

    func refreshSubtitleUnsavedChanges() {
        unsavedSubtitleChanges = savedSubtitleBaseline.changes(in: subtitles)
        hasUnsavedSubtitleStyleChanges = subtitleStyleSettings.normalized != savedSubtitleStyleBaseline
        hasUnsavedSubtitleTranslationChanges =
            subtitleTranslationState != savedSubtitleTranslationState
        refreshCutBoundaryUnsavedChanges(scheduleAutosave: false)
        refreshMarkerUnsavedChanges(scheduleAutosave: false)
        refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: false)
        refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        refreshNLETimelineUnsavedChanges(scheduleAutosave: false)
        refreshProjectUserSettingsUnsavedChanges(scheduleAutosave: false)
        scheduleAutosaveBackupIfNeeded()
    }

    private func refreshSubtitleUnsavedChanges(
        changedSegmentIDs: Set<UUID>,
        indexByID: [UUID: Int]? = nil
    ) {
        let nextChanges = savedSubtitleBaseline.changes(
            in: subtitles,
            updating: unsavedSubtitleChanges,
            changedSegmentIDs: changedSegmentIDs,
            indexByID: indexByID
        )
        if unsavedSubtitleChanges != nextChanges {
            unsavedSubtitleChanges = nextChanges
        }
        // A subtitle-only edit cannot change these independent dirty axes.
        // Preserve their already-published values and only reschedule backup.
        scheduleAutosaveBackupIfNeeded()
    }

    private func refreshSubtitleUnsavedChanges(
        before: [SubtitleSegment],
        beforeRange: Range<Int>,
        afterRange: Range<Int>
    ) {
        let nextChanges = savedSubtitleBaseline.changes(
            from: before,
            to: subtitles,
            updating: unsavedSubtitleChanges,
            beforeRange: beforeRange,
            afterRange: afterRange
        )
        if unsavedSubtitleChanges != nextChanges {
            unsavedSubtitleChanges = nextChanges
        }
        scheduleAutosaveBackupIfNeeded()
    }

    func refreshProjectUserSettingsUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedProjectUserSettingsChanges =
            currentProjectUserSettingsAsset != savedProjectUserSettings
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func refreshMarkerUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedMarkerChanges = currentProjectMarkersForPersistence() != savedMarkers
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func refreshNLETimelineUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedNLETimelineChanges =
            nleTimelineClips != savedNLETimelineClips ||
            timelineFillerState != savedTimelineFillerState ||
            clipLinks != savedClipLinks ||
            nleClipTransitions != savedNLEClipTransitions ||
            nleClipTransitionDetails != savedNLEClipTransitionDetails ||
            selectedNLEClipID != savedSelectedNLEClipID ||
            FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS) != savedNLETimelinePrimaryFPS
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func refreshCutBoundaryUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedCutBoundaryChanges = currentProjectCutBoundariesForPersistence() != savedCutBoundaries
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func refreshVideoCanvasDisplaySettingsUnsavedChanges(scheduleAutosave: Bool = true) {
        hasUnsavedVideoCanvasDisplaySettingsChanges =
            videoCanvasDisplaySettings != savedVideoCanvasDisplaySettings
        if scheduleAutosave {
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func renumberSubtitleSegments(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        SubtitleTimelineRows.renumber(segments)
    }

    /// `SubtitleSegment.index` is a persistent identity/order hint while the
    /// document is being edited. Contiguous SRT/FCPXML numbering is produced at
    /// save/export time; interactive insert/delete/split must not rewrite every
    /// unchanged row merely to close an index gap.
    func nextSubtitlePersistentIndex(in segments: [SubtitleSegment]? = nil) -> Int {
        if segments == nil,
           !subtitles.isEmpty,
           let timelineCache,
           timelineCache.signature.sourceFingerprint == subtitleSourceRevision {
            return timelineCache.displayedSubtitleFrameIndex.nextPersistentSegmentIndex()
        }
        let source = segments ?? subtitles
        var maximumIndex = 0
        for segment in source where segment.index > maximumIndex {
            maximumIndex = segment.index
        }
        return maximumIndex + 1
    }

    /// Keeps UUID-backed rows on their existing persistent index while accepting
    /// a newly sorted/merged result from pure timeline policies. New UUIDs receive
    /// monotonically increasing indices. Exporters derive contiguous cue numbers
    /// from array order, so release-time edits no longer rewrite every survivor.
    func preservingSubtitlePersistentIndices(
        _ updated: [SubtitleSegment],
        basedOn before: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        let ordered = SubtitleTimelineRows.ordered(updated)
        var indexByID: [UUID: Int] = [:]
        indexByID.reserveCapacity(before.count)
        var nextIndex = 1
        for segment in before {
            indexByID[segment.id] = segment.index
            nextIndex = max(nextIndex, segment.index + 1)
        }

        var assignedNewIndexByID: [UUID: Int] = [:]
        assignedNewIndexByID.reserveCapacity(max(0, ordered.count - before.count))
        var result = ordered
        for offset in result.indices {
            let segment = result[offset]
            if let existing = indexByID[segment.id] {
                if segment.index != existing {
                    result[offset] = segment.updatingIndex(existing)
                }
                continue
            }
            let assigned = assignedNewIndexByID[segment.id] ?? {
                defer { nextIndex += 1 }
                assignedNewIndexByID[segment.id] = nextIndex
                return nextIndex
            }()
            if segment.index != assigned {
                result[offset] = segment.updatingIndex(assigned)
            }
        }
        return result
    }

    func clearSubtitleTransientState(for segmentID: UUID) {
        if selectedSubtitleID == segmentID {
            selectedSubtitleID = nil
        }
        if voiceScriptState.selectedSegmentID == segmentID {
            voiceScriptState.selectedSegmentID = nil
        }
        voiceScriptState.clearRecording(for: segmentID)
    }

    func selectSubtitle(_ segmentID: UUID) {
        guard subtitle(for: segmentID) != nil else { return }
        // Text-focus acquisition re-routes here with the row already selected. Assigning
        // @Published with an unchanged value still fires objectWillChange before didSet
        // can filter it, re-evaluating the editor tree and re-logging the selection.
        if selectedSubtitleID == segmentID {
            if voiceScriptState.isActive, voiceScriptState.selectedSegmentID != segmentID {
                voiceScriptState.selectedSegmentID = segmentID
            }
            return
        }
        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        logAutomation(
            "subtitle_row_selected",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "status": .string("ok")
            ]
        )
    }

    func selectSubtitleAndSyncPlayback(_ segmentID: UUID, preferredFrame: Int? = nil) {
        let fps = videoState.normalizedFPS
        let segmentRange: ClosedRange<Int>
        let segmentIndex: Int
        if nleTimelineDisplay.isCompressed {
            if let drawnSegment = timelineSubtitleFrameIndexOnDrawnTimeline.segment(id: segmentID)
                ?? timelineSubtitlesOnDrawnTimeline.first(where: { $0.id == segmentID }) {
                segmentRange = FrameClockSync.segmentFrameRange(for: drawnSegment, fps: fps)
                segmentIndex = drawnSegment.index
            } else {
                guard let storedSegment = subtitle(for: segmentID) else { return }
                let rawRange = FrameClockSync.segmentFrameRange(for: storedSegment, fps: fps)
                let drawnStart = nleTimelineDisplay.displayFrame(forTimelineFrame: rawRange.lowerBound)
                let drawnEnd = max(
                    drawnStart + 1,
                    nleTimelineDisplay.displayFrame(forTimelineFrame: rawRange.upperBound)
                )
                segmentRange = drawnStart...drawnEnd
                segmentIndex = storedSegment.index
            }
        } else {
            guard let segment = subtitle(for: segmentID) else { return }
            segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            segmentIndex = segment.index
        }
        let upperPlayableFrame = max(segmentRange.lowerBound, segmentRange.upperBound - 1)
        // v360 (device 20260718-164344): a nil-preferredFrame re-anchor of the
        // already-selected segment (touch-widget relayout / text-focus
        // reacquisition) snapped the playhead from mid-segment to the segment
        // start. PlaybackSelectionSyncFramePolicy keeps the current frame for
        // that case; new-segment selections still land on the segment start.
        let targetFrame = PlaybackSelectionSyncFramePolicy.targetFrame(
            preferredFrame: preferredFrame,
            segmentStartFrame: segmentRange.lowerBound,
            upperPlayableFrame: upperPlayableFrame,
            isReanchorOfSelectedSegment: selectedSubtitleID == segmentID,
            currentFrame: videoState.currentFrame
        )
        synchronizeSelectedNLEClipForSubtitleSelection(
            segmentID: segmentID,
            targetFrame: targetFrame,
            source: "select_subtitle_sync_playback"
        )

        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        armPlaybackSelectionOverride(
            for: segmentID,
            expectedFrameRange: segmentRange.lowerBound...upperPlayableFrame
        )
        seek(toFrame: targetFrame, exact: true, clearsSelection: false)
        selectedSubtitleID = segmentID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = segmentID
        }
        logAutomation(
            "subtitle_selection_playhead_synced",
            fields: [
                "segment_id": .string(segmentID.uuidString),
                "index": .int(segmentIndex),
                "target_frame": .int(targetFrame),
                "status": .string("ok")
            ]
        )
    }

    /// Subtitle focus and clip focus are two views of the same timeline frame.
    /// Never clear the clip selection merely because a subtitle row became
    /// active: that removes the selected outline during live drag. A subtitle
    /// action that also moves the playhead synchronizes the outline to the clip
    /// containing the exact target frame before the seek is published.
    private func synchronizeSelectedNLEClipForSubtitleSelection(
        segmentID: UUID,
        targetFrame: Int,
        source: String
    ) {
        guard !nleTimelineClips.isEmpty else { return }
        let targetClipID = nleTimelineClips.count == 1
            ? nleTimelineClips.first?.id
            : syncedNLEClipID(at: targetFrame)
        guard targetClipID != selectedNLEClipID else { return }
        let previousClipID = selectedNLEClipID
        selectedNLEClipID = targetClipID
        logAutomation(
            "nle_clip_selection_synchronized_for_subtitle_selection",
            fields: [
                "previous_clip_id": .string(previousClipID ?? ""),
                "selected_clip_id": .string(targetClipID ?? ""),
                "target_frame": .int(targetFrame),
                "target_segment_id": .string(segmentID.uuidString),
                "source": .string(source),
                "status": .string(targetClipID == nil ? "timeline_gap" : "selected")
            ]
        )
    }

}
