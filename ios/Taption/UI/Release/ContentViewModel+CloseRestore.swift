import AVFoundation
import Foundation
import TaptionCoreEngine

/// Capture / restore / discard for `EditorCloseRestorePoint`.
///
/// Every field a close path clears is mirrored here. The pairing is deliberate
/// and load-bearing: a field that a close clears but this file does not capture
/// becomes a *partial* restore, which is worse than no restore at all, so
/// `ContentViewModelTests+CloseRestore` asserts the round trip field by field.
extension ContentViewModel {
    // MARK: - Availability

    /// Undo is offered whenever the per-edit stack has something *or* a close
    /// is still reversible. Assign through this instead of
    /// `subtitleEditHistory.canUndo` so a restore point cannot be hidden by an
    /// unrelated availability refresh.
    var isSubtitleUndoAvailable: Bool {
        subtitleEditHistory.canUndo || restorableClosedEditorRestorePointCount > 0
    }

    var canRestoreClosedEditorSession: Bool {
        restorableClosedEditorRestorePointCount > 0
    }

    var restorableClosedEditorRestorePointCount: Int {
        closedEditorRestorePoints.reduce(into: 0) { count, restorePoint in
            if isRestorable(restorePoint) {
                count += 1
            }
        }
    }

    func refreshSubtitleEditHistoryAvailability() {
        let restorableCloseCount = restorableClosedEditorRestorePointCount
        subtitleUndoCount = subtitleEditHistory.undoCount + restorableCloseCount
        subtitleRedoCount = subtitleEditHistory.redoCount
        canUndoSubtitleEdit = subtitleUndoCount > 0
        canRedoSubtitleEdit = subtitleRedoCount > 0
    }

    func establishExplicitSaveHistoryCheckpoint() {
        subtitleEditHistory.reset()
        discardClosedEditorRestorePoint(reason: "explicit_save_checkpoint")
        subtitleEditHistoryFocusTarget = nil
        refreshSubtitleEditHistoryAvailability()
    }

    // MARK: - Install / discard

    /// Arms a snapshot, replacing (and releasing) any earlier one *of the same
    /// kind*. A video snapshot and a subtitle snapshot coexist, so closing both
    /// takes two undos to unwind; two closes of the same surface cannot both be
    /// live, which is what keeps the retained set at two.
    func installClosedEditorRestorePoint(_ restorePoint: EditorCloseRestorePoint?, source: String) {
        guard let restorePoint else {
            canUndoSubtitleEdit = isSubtitleUndoAvailable
            return
        }
        let replaced = closedEditorRestorePoints.first { $0.kind == restorePoint.kind }
        // Same-kind only: the two kinds own disjoint leases (video URL + NLE
        // per-source vs. the subtitle file), so this can never release a lease
        // the surviving snapshot still needs.
        replaced?.releaseRetainedSecurityScopes()
        closedEditorRestorePoints.removeAll { $0.kind == restorePoint.kind }
        closedEditorRestorePoints.insert(restorePoint, at: 0)
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "kind": .string(restorePoint.kind.rawValue),
            "replaced_existing": .bool(replaced != nil),
            "retained_slot_count": .int(closedEditorRestorePoints.count),
            "status": .string("armed")
        ]
        for (name, count) in restorePoint.restorableItemCounts {
            fields["captured_\(name)"] = .int(count)
        }
        logAutomation("editor_close_restore_point_armed", fields: fields)
    }

    /// Drops snapshots that can no longer be restored (a new session took their
    /// place) and hands their leases back to the OS. `kind: nil` drops all.
    func discardClosedEditorRestorePoint(
        reason: String,
        kind: EditorCloseRestorePoint.Kind? = nil
    ) {
        let dropped = closedEditorRestorePoints.filter { kind == nil || $0.kind == kind }
        guard !dropped.isEmpty else { return }
        dropped.forEach { $0.releaseRetainedSecurityScopes() }
        closedEditorRestorePoints.removeAll { kind == nil || $0.kind == kind }
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        logAutomation(
            "editor_close_restore_point_discarded",
            fields: [
                "reason": .string(reason),
                "kind": .string(dropped.map(\.kind.rawValue).joined(separator: ",")),
                "dropped_count": .int(dropped.count),
                "status": .string("released")
            ]
        )
    }

    // MARK: - Capture

    /// Captures everything `closeCurrentVideo` is about to destroy, and takes
    /// ownership of the security-scoped leases so the teardown leaves them
    /// alive. Returns nil when there is nothing to restore.
    func captureVideoCloseRestorePoint() -> EditorCloseRestorePoint? {
        guard isVideoLoaded
            || player != nil
            || !waveformPeaks.isEmpty
            || !nleTimelineClips.isEmpty
            || !timelineFillerState.isEmpty else {
            return nil
        }
        // Ownership transfer: emptying the registry dictionary first is what
        // makes `clearNLERuntimeMediaRegistry()` stop zero leases.
        let retainedSourceLeases = nleSecurityScopedSourceURLByKey
        nleSecurityScopedSourceURLByKey = [:]
        let payload = EditorCloseRestorePoint.VideoPayload(
            playerAsset: playbackController.player?.currentItem?.asset ?? player?.currentItem?.asset,
            selectedVideoURL: selectedVideoURL,
            selectedPhotoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
            retainedSecurityScopedVideoURL: selectedVideoURL,
            loadedMediaRuntimeOverrides: loadedMediaRuntimeOverrides,
            videoState: videoState,
            waveformPeaks: waveformPeaks,
            waveformSpeechRanges: waveformSpeechRanges,
            waveformCache: waveformCache,
            waveformLoadState: waveformLoadState,
            waveformVADProjectAssetResolvedCacheKey: waveformVADProjectAssetResolvedCacheKey,
            transcriptSnapshot: transcriptStore.snapshot,
            timelineMarkers: timelineMarkers,
            timelineCutBoundaryCandidates: timelineCutBoundaryCandidates,
            nleTimelineClips: nleTimelineClips,
            timelineFillerState: timelineFillerState,
            clipLinks: clipLinks,
            nleClipTransitions: nleClipTransitions,
            nleClipTransitionDetails: nleClipTransitionDetails,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            nleRuntimeAssetByClipID: nleRuntimeAssetByClipID,
            nleClipSourceKeyByID: nleClipSourceKeyByID,
            nleResolvedSourceURLByKey: nleResolvedSourceURLByKey,
            retainedNLESecurityScopedSourceURLByKey: retainedSourceLeases
        )
        return EditorCloseRestorePoint(kind: .video, video: payload, subtitle: nil)
    }

    /// Captures everything `closeCurrentSubtitlesForRegeneration` is about to
    /// destroy, including the per-edit undo stack and the unsaved-changes
    /// baseline, and takes ownership of the subtitle-file lease.
    func captureSubtitleCloseRestorePoint() -> EditorCloseRestorePoint? {
        guard !subtitles.isEmpty
            || selectedSrtURL != nil
            || loadedAISSProjectURL != nil
            || projectEditableFinalTrackURL != nil else {
            return nil
        }
        let payload = EditorCloseRestorePoint.SubtitlePayload(
            subtitles: subtitles,
            selectedSubtitleID: selectedSubtitleID,
            selectedSrtURL: selectedSrtURL,
            retainedSecurityScopedSubtitleURL: selectedSrtURL,
            projectReferenceTracks: projectReferenceTracks,
            subtitleTranslationState: subtitleTranslationState,
            loadedAISSProjectURL: loadedAISSProjectURL,
            projectEditableFinalTrackURL: projectEditableFinalTrackURL,
            sourceSubtitleDomains: nleSourceSubtitleStore.domains,
            sourceSubtitleOverlays: nleSourceSubtitleStore.overlays,
            projectSourceSubtitleStructureEnabled: projectSourceSubtitleStructureEnabled,
            whisperProgressiveProtectedRanges: whisperProgressiveProtectedRanges,
            waveformVADProjectAssetResolvedCacheKey: waveformVADProjectAssetResolvedCacheKey,
            transcriptSnapshot: transcriptStore.snapshot,
            subtitleEditHistory: subtitleEditHistory,
            savedSubtitleBaseline: savedSubtitleBaseline,
            savedSubtitleStyleBaseline: savedSubtitleStyleBaseline,
            savedSubtitleTranslationState: savedSubtitleTranslationState,
            savedNLETimelineClips: savedNLETimelineClips,
            savedTimelineFillerState: savedTimelineFillerState,
            savedNLEClipTransitions: savedNLEClipTransitions,
            savedNLEClipTransitionDetails: savedNLEClipTransitionDetails,
            savedSelectedNLEClipID: savedSelectedNLEClipID,
            savedNLETimelinePrimaryFPS: savedNLETimelinePrimaryFPS,
            savedCutBoundaries: savedCutBoundaries,
            savedMarkers: savedMarkers,
            savedVideoCanvasDisplaySettings: savedVideoCanvasDisplaySettings,
            savedProjectUserSettings: savedProjectUserSettings,
            subtitleTypingEffect: subtitleTypingEffect,
            subtitleEmphasis: subtitleEmphasis,
            savedSubtitleTypingEffect: savedSubtitleTypingEffect,
            savedSubtitleEmphasis: savedSubtitleEmphasis
        )
        return EditorCloseRestorePoint(kind: .subtitles, video: nil, subtitle: payload)
    }

    // MARK: - Restore

    /// Puts the closed session back. Refuses (without consuming the snapshot)
    /// when the surface it would restore is no longer empty, so a restore can
    /// never overwrite content the user opened after the close.
    @discardableResult
    func restoreClosedEditorSession(source: String = "subtitle_undo") -> Bool {
        // Newest-first scan. A snapshot whose surface the user has since
        // refilled is refused but KEPT, and the scan moves to the next one, so
        // "close video, close subtitles, regenerate subtitles, undo" still
        // reaches the video. A refused snapshot is released later by
        // `exitEditorSession` or by the next close of that surface.
        guard let index = closedEditorRestorePoints.firstIndex(where: isRestorable) else {
            for refused in closedEditorRestorePoints {
                logClosedEditorRestoreRefused(kind: refused.kind, source: source)
            }
            return false
        }
        for refused in closedEditorRestorePoints[..<index] {
            logClosedEditorRestoreRefused(kind: refused.kind, source: source)
        }
        // Consumed, not discarded: the leases are handed back to the model
        // below, so this must not go through `discardClosedEditorRestorePoint`.
        // Removing it up front also keeps the media-attach hook inside
        // `applyVideoCloseRestore` from treating this restore as a new session
        // and releasing them.
        let restorePoint = closedEditorRestorePoints.remove(at: index)
        switch restorePoint.kind {
        case .video:
            guard let payload = restorePoint.video else { return false }
            applyVideoCloseRestore(payload)
            statusMessage = AppUIStrings.videoCloseUndoneMessage
        case .subtitles:
            guard let payload = restorePoint.subtitle else { return false }
            applySubtitleCloseRestore(payload)
            statusMessage = AppUIStrings.subtitleCloseUndoneMessage
        }
        canUndoSubtitleEdit = isSubtitleUndoAvailable
        canRedoSubtitleEdit = subtitleEditHistory.canRedo
        subtitleEditHapticProvider.triggerMediumFeedback()
        var fields: [String: AutomationLogValue] = [
            "source": .string(source),
            "kind": .string(restorePoint.kind.rawValue),
            "status": .string("ok")
        ]
        for (name, count) in restorePoint.restorableItemCounts {
            fields["restored_\(name)"] = .int(count)
        }
        logAutomation("editor_close_restore_applied", fields: fields)
        return true
    }

    /// D-1: a snapshot may only be restored while the surface it owns is still
    /// empty, so it can never overwrite content the user created after the
    /// close.
    func isRestorable(_ restorePoint: EditorCloseRestorePoint) -> Bool {
        switch restorePoint.kind {
        case .video:
            return restorePoint.video != nil && !isVideoLoaded && player == nil
        case .subtitles:
            return restorePoint.subtitle != nil && subtitles.isEmpty
        }
    }

    private func logClosedEditorRestoreRefused(
        kind: EditorCloseRestorePoint.Kind,
        source: String
    ) {
        logAutomation(
            "editor_close_restore_refused",
            fields: [
                "source": .string(source),
                "kind": .string(kind.rawValue),
                "reason": .string("surface_not_empty"),
                "status": .string("refused")
            ]
        )
    }

    private func applyVideoCloseRestore(_ payload: EditorCloseRestorePoint.VideoPayload) {
        guard let transitionDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                payload.nleClipTransitionDetails,
                matching: payload.nleClipTransitions
            ) else {
            logAutomation(
                "editor_close_restore_refused",
                fields: [
                    "kind": .string(EditorCloseRestorePoint.Kind.video.rawValue),
                    "reason": .string("invalid_transition_details"),
                    "status": .string("refused")
                ]
            )
            return
        }
        selectedVideoURL = payload.selectedVideoURL
        selectedPhotoLibraryVideoIdentifier = payload.selectedPhotoLibraryVideoIdentifier
        loadedMediaRuntimeOverrides = payload.loadedMediaRuntimeOverrides
        // Leases move back before the clips do, so any registry reconciliation
        // triggered by the clip assignment already sees them.
        nleSecurityScopedSourceURLByKey = payload.retainedNLESecurityScopedSourceURLByKey
        nleResolvedSourceURLByKey = payload.nleResolvedSourceURLByKey
        nleClipSourceKeyByID = payload.nleClipSourceKeyByID
        nleRuntimeAssetByClipID = payload.nleRuntimeAssetByClipID
        nleTimelinePrimaryFPS = payload.nleTimelinePrimaryFPS
        nleTimelineClips = payload.nleTimelineClips
        nleClipTransitions = payload.nleClipTransitions
        nleClipTransitionDetailsByPair = transitionDetailsByPair
        selectedNLEClipID = payload.selectedNLEClipID
        videoState = payload.videoState
        // Single store write: the three published proxies would otherwise
        // republish the whole presentation triple three times.
        waveformPresentationStore.replace(
            peaks: payload.waveformPeaks,
            cache: payload.waveformCache,
            loadState: payload.waveformLoadState
        )
        waveformSpeechRanges = payload.waveformSpeechRanges
        waveformVADProjectAssetResolvedCacheKey = payload.waveformVADProjectAssetResolvedCacheKey
        transcriptStore.restore(payload.transcriptSnapshot)
        timelineMarkers = payload.timelineMarkers
        timelineCutBoundaryCandidates = payload.timelineCutBoundaryCandidates
        timelineFillerState = payload.timelineFillerState
        clipLinks = payload.clipLinks
        // Reusing the retained asset is what keeps the restore free of a
        // re-decode: the waveform peaks above never go back through the disk
        // cache, which silently drops payloads past its cap.
        if let asset = payload.playerAsset {
            prepareLoadedMediaPlayer(for: asset)
        }
        refreshNLETimelineUnsavedChanges()
        refreshMarkerUnsavedChanges()
        refreshSubtitleUnsavedChanges()
        seek(toFrame: payload.videoState.currentFrame, exact: true, clearsSelection: false)
    }

    private func applySubtitleCloseRestore(_ payload: EditorCloseRestorePoint.SubtitlePayload) {
        selectedSrtURL = payload.selectedSrtURL
        projectReferenceTracks = payload.projectReferenceTracks
        subtitleTranslationState = payload.subtitleTranslationState
        loadedAISSProjectURL = payload.loadedAISSProjectURL
        projectEditableFinalTrackURL = payload.projectEditableFinalTrackURL
        projectSourceSubtitleStructureEnabled = payload.projectSourceSubtitleStructureEnabled
        for (key, domain) in payload.sourceSubtitleDomains {
            nleSourceSubtitleStore.promote(domain, for: key)
        }
        restoreSourceSubtitleOverlays(payload.sourceSubtitleOverlays)
        subtitles = payload.subtitles
        selectedSubtitleID = payload.selectedSubtitleID
        whisperProgressiveProtectedRanges = payload.whisperProgressiveProtectedRanges
        waveformVADProjectAssetResolvedCacheKey = payload.waveformVADProjectAssetResolvedCacheKey
        transcriptStore.restore(payload.transcriptSnapshot)
        subtitleEditHistory = payload.subtitleEditHistory
        subtitleEditHistoryFocusTarget = nil
        // The dirty state at close time is part of the session: re-baselining
        // instead would silently mark unsaved work as saved.
        savedSubtitleBaseline = payload.savedSubtitleBaseline
        savedSubtitleStyleBaseline = payload.savedSubtitleStyleBaseline
        savedSubtitleTranslationState = payload.savedSubtitleTranslationState
        savedNLETimelineClips = payload.savedNLETimelineClips
        savedTimelineFillerState = payload.savedTimelineFillerState
        savedNLEClipTransitions = payload.savedNLEClipTransitions
        savedNLEClipTransitionDetails = payload.savedNLEClipTransitionDetails
        savedSelectedNLEClipID = payload.savedSelectedNLEClipID
        savedNLETimelinePrimaryFPS = payload.savedNLETimelinePrimaryFPS
        savedCutBoundaries = payload.savedCutBoundaries
        savedMarkers = payload.savedMarkers
        savedVideoCanvasDisplaySettings = payload.savedVideoCanvasDisplaySettings
        savedProjectUserSettings = payload.savedProjectUserSettings
        subtitleTypingEffect = payload.subtitleTypingEffect
        subtitleEmphasis = payload.subtitleEmphasis
        savedSubtitleTypingEffect = payload.savedSubtitleTypingEffect
        savedSubtitleEmphasis = payload.savedSubtitleEmphasis
        refreshSubtitleTypingEffectUnsavedChanges(scheduleAutosave: false)
        refreshSubtitleEmphasisUnsavedChanges(scheduleAutosave: false)
        if usesSourceSubtitleStructure {
            reprojectSourceSubtitles(reason: "close_restore")
        }
        refreshSubtitleUnsavedChanges()
    }
}
