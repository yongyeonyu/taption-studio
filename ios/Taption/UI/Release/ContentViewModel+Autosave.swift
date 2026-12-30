import Foundation
import FinalierDecorKit
import Combine

/// Owner 2026-07-25: mid-editing debounced durable saves collided with cut
/// gestures on device (07-25 iPad log: `subtitle_autosave_*`/`fcpxml_project_saved`
/// rows interleaved with `clip_split`/`clip_adjust`, stutter → full stall), so
/// automatic durable project saves now run only when the app leaves the
/// foreground (Home / app switcher), on edit-mode exit and on explicit user
/// saves. `AISS_SUBTITLE_AUTOSAVE_DEBOUNCE=1` restores the legacy mid-editing
/// debounce lane for A/B comparison.
nonisolated enum SubtitleAutosaveDebouncePolicy {
    nonisolated static let defaultUsesMidEditingDebounce = false

    nonisolated static let usesMidEditingDebounce: Bool = {
        guard let rawValue = getenv("AISS_SUBTITLE_AUTOSAVE_DEBOUNCE") else {
            return defaultUsesMidEditingDebounce
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultUsesMidEditingDebounce
        }
    }()
}

extension SubtitleAutosaveDebouncePolicy {
    /// REVFIX1128 #1: durable saves are held back during a subtitle editing
    /// session (owner 2026-07-25), except when the app leaves the foreground.
    /// Background is the automatic save point, and iOS may end the app right
    /// after it, so the editing session must not block that save.
    nonisolated static func allowsDurableAutosave(
        reason: String,
        isSubtitleEditingSessionActive: Bool
    ) -> Bool {
        !isSubtitleEditingSessionActive || reason == "background"
    }
}

// MARK: - Subtitle Autosave & Recovery Extension
extension ContentViewModel {
    /// Autosave is a document-durability action, not workspace persistence.
    /// Selection, playhead and viewport changes may make the broader project
    /// metadata dirty, but they are not edits and must never start a save.
    var hasAutosaveEligibleEditChanges: Bool {
        !unsavedSubtitleChanges.isEmpty
            || hasUnsavedSubtitleStyleChanges
            || hasUnsavedSubtitleTranslationChanges
            || nleTimelineClips != savedNLETimelineClips
            || timelineFillerState != savedTimelineFillerState
            || clipLinks != savedClipLinks
            || nleClipTransitions != savedNLEClipTransitions
            || nleClipTransitionDetails != savedNLEClipTransitionDetails
            || FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
                != savedNLETimelinePrimaryFPS
            || hasUnsavedCutBoundaryChanges
            || hasUnsavedMarkerChanges
            || hasUnsavedVideoCanvasDisplaySettingsChanges
            || hasUnsavedSubtitleTypingEffectChanges
            || hasUnsavedSubtitleEmphasisChanges
            || decor.hasUnsavedChanges
            || hasUnsavedProjectUserSettingsChanges
            || hasUnpublishedAudioEnhancementAsset
    }

    func scheduleAutosaveBackupIfNeeded() {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        // Owner 2026-07-25: no durable saves while the user is still editing;
        // durability moves to app-background, edit-mode exit and explicit save.
        guard SubtitleAutosaveDebouncePolicy.usesMidEditingDebounce else { return }

        guard !previewMode,
              !isSubtitleEditingSessionActive,
              !isNLEClipReorderPreviewSessionActive,
              hasAutosaveEligibleEditChanges else {
            return
        }

        let debounceInterval = subtitleAutosaveDebounceInterval
        subtitleAutosaveTask = Task { [weak self] in
            guard let self else { return }
            if debounceInterval > 0 {
                let nanoseconds = UInt64((debounceInterval * 1_000_000_000).rounded())
                do {
                    try await Task.sleep(nanoseconds: nanoseconds)
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }
            await self.runInstantDurableAutosave()
        }
    }

    func setSubtitleEditingSessionActive(_ isActive: Bool) {
        guard isSubtitleEditingSessionActive != isActive else { return }
        isSubtitleEditingSessionActive = isActive
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        logAutomation(
            "subtitle_edit_mode_autosave_state_changed",
            fields: [
                "editing_active": .bool(isActive),
                "has_unsaved_changes": .bool(hasUnsavedPersistenceMetadataChanges),
                "has_autosave_eligible_edit_changes": .bool(
                    hasAutosaveEligibleEditChanges
                ),
                "status": .string(isActive ? "autosave_suspended" : "exit_save_requested")
            ]
        )

        guard !isActive,
              !isNLEClipReorderPreviewSessionActive,
              hasAutosaveEligibleEditChanges else { return }
        subtitleAutosaveTask = Task { [weak self] in
            guard let self else { return }
            await self.runInstantDurableAutosave(reason: SubtitleAutosaveTrigger.editModeExit.rawValue)
        }
    }

    /// Owner B3: the debounced edit commit promotes the autosave to a durable
    /// FCPXML project save (LumaFusion-style — invisible, only a message on
    /// failure). Serialized so writes never overlap: an edit that lands while a
    /// save is in flight sets the pending flag and reschedules once the in-flight
    /// save finishes. The gather → write → baseline reset inside
    /// `saveProjectAsFCPXML` runs without suspension on the main actor, so the
    /// saved baseline always matches exactly what was written (no lost edits).
    /// (The ad gate that formerly fronted the manual save is being removed in the
    /// paid/no-ads conversion, so the durable project save is unconditional.)
    func runInstantDurableAutosave(
        reason: String = SubtitleAutosaveTrigger.debounce.rawValue
    ) async {
        guard !batchCaptionQueueOwnsDurability,
              !previewMode,
              SubtitleAutosaveDebouncePolicy.allowsDurableAutosave(
                  reason: reason,
                  isSubtitleEditingSessionActive: isSubtitleEditingSessionActive
              ),
              !isNLEClipReorderPreviewSessionActive,
              hasAutosaveEligibleEditChanges else {
            return
        }
        guard instantAutosaveCoalescing.requestSave() == .run else {
            // A save is already in flight; this edit coalesced into the single
            // pending re-run.
            instantAutosavePendingRerunReason = reason
            return
        }

        let autosaveID = UUID().uuidString
        let startedUptime = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "subtitle_autosave_started",
            fields: [
                "autosave_id": .string(autosaveID),
                "reason": .string(reason),
                "started_uptime_ms": .double(startedUptime * 1_000),
                "changed_segment_count": .int(
                    unsavedSubtitleChanges.changedSegmentCount
                ),
                "subtitle_timing_or_text_changed": .bool(
                    !unsavedSubtitleChanges.isEmpty
                ),
                "nle_timeline_changed": .bool(
                    nleTimelineClips != savedNLETimelineClips
                        || timelineFillerState != savedTimelineFillerState
                        || clipLinks != savedClipLinks
                        || nleClipTransitions != savedNLEClipTransitions
                        || nleClipTransitionDetails != savedNLEClipTransitionDetails
                        || FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
                            != savedNLETimelinePrimaryFPS
                ),
                "status": .string("started")
            ]
        )

        let saved = await saveProjectAsFCPXML(
            to: fcpxmlProjectSaveURL(),
            reason: reason,
            silent: true
        )
        let shouldReschedule = instantAutosaveCoalescing.finishSave()
        let rerunReason = instantAutosavePendingRerunReason ?? reason
        instantAutosavePendingRerunReason = nil
        let completedUptime = ProcessInfo.processInfo.systemUptime
        logAutomation(
            "subtitle_autosave_completed",
            fields: [
                "autosave_id": .string(autosaveID),
                "reason": .string(reason),
                "started_uptime_ms": .double(startedUptime * 1_000),
                "completed_uptime_ms": .double(completedUptime * 1_000),
                "elapsed_ms": .double(
                    max(0, completedUptime - startedUptime) * 1_000
                ),
                "saved": .bool(saved),
                "pending_rerun": .bool(shouldReschedule),
                "status": .string(saved ? "ok" : "failed")
            ]
        )

        // Owner (L-4): success is deliberately silent and failure is loud.
        // The durable autosave fires on a debounce *while the user types*, so a
        // success line would occupy one of three rows every few seconds and
        // evict everything else; there is also nothing for the user to do about
        // a success. A failure means the work on screen is not on disk, which
        // is both rare and actionable, so it speaks — and it is classified as a
        // failure, which protects it from eviction and doubles its dwell.
        if !saved {
            statusMessage = AppUIStrings.autosaveFailedMessage
        }

        if shouldReschedule {
            await rerunCoalescedDurableAutosave(reason: rerunReason)
        }
        if !instantAutosaveCoalescing.isInFlight {
            instantAutosaveIdleSignal.signalIdle()
        }
    }

    /// REVFIX1128 #5: a save request that arrived while another save was in
    /// flight. With the mid-editing debounce on, it goes back through the
    /// debounce. With it off (the default) the debounce does nothing, so the
    /// save runs again here; otherwise the edit made during the first save
    /// stayed in memory only.
    func rerunCoalescedDurableAutosave(reason: String) async {
        if SubtitleAutosaveDebouncePolicy.usesMidEditingDebounce {
            scheduleAutosaveBackupIfNeeded()
        } else {
            await runInstantDurableAutosave(reason: reason)
        }
    }

    func performAutosaveBackup(trigger: SubtitleAutosaveTrigger) {
        performAutosaveBackup(reason: trigger.rawValue)
    }

    func performAutosaveBackup(reason: String) {
        guard !previewMode,
              !isNLEClipReorderPreviewSessionActive,
              hasAutosaveEligibleEditChanges,
              // The Help tutorial's sample leaves nothing behind: no backup, so no restore offer.
              !isHelpPracticeSession else {
            return
        }

        let context = subtitleAutosaveContext
        // Binds the backup to the package and the head it was edited on top of,
        // so a later open re-applies it only over that exact generation.
        let backupIdentity = loadedAISSProjectURL.flatMap(
            FinalierProjectStore.autosaveBackupIdentity(of:)
        )
        let output = makeSRTOutput(for: effectiveSRTSaveFormat, usesStoredTimeline: true)
        let metadata = SubtitleAutosaveBackupMetadata(
            savedAt: Date(),
            trigger: reason,
            sourceDisplayName: subtitleAutosaveSourceDisplayName,
            subtitleCount: subtitles.filter { !$0.isGap }.count,
            changedSegmentCount: unsavedSubtitleChanges.changedSegmentCount,
            projectPath: loadedAISSProjectURL?.standardizedFileURL.path,
            subtitlePath: activeSRTSaveURL?.standardizedFileURL.path,
            videoPath: selectedVideoURL?.standardizedFileURL.path,
            photoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
            subtitleMetadata: output.metadata,
            projectID: backupIdentity?.projectID,
            parentGenerationID: backupIdentity?.headGenerationID
        )

        let env = SubtitleAutosaveBackupEnvironment(
            playheadFrame: videoState.currentFrame,
            zoomScale: timelineZoomScale,
            editHistory: subtitleEditHistory,
            nleTimelineClips: nleTimelineClips,
            timelineFillerState: timelineFillerState,
            clipLinks: clipLinks,
            linkedDecor: clipLinks.isEmpty ? nil : try? DecorDocumentCodec.encode(decor.document),
            nleClipTransitions: nleClipTransitions,
            nleClipTransitionDetails: nleClipTransitionDetails,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            cutBoundaries: currentProjectCutBoundariesForPersistence(),
            markers: currentProjectMarkersForPersistence(),
            videoCanvasDisplaySettings: videoCanvasDisplaySettings,
            subtitles: subtitles,
            subtitleTypingEffect: subtitleTypingEffect,
            subtitleEmphasis: subtitleEmphasis
        )

        let srtContent = output.content
        let store = subtitleAutosaveBackupStore
        let previousWriteTask = subtitleAutosaveBackupWriteTask
        subtitleAutosaveBackupWriteTask = Task { @MainActor [weak self] in
            await previousWriteTask?.value
            let result = await Task.detached(priority: .utility) { () -> (SubtitleAutosaveBackupFileSet?, String?) in
                do {
                    return (
                        try store.writeBackup(
                            for: context,
                            metadata: metadata,
                            srtContent: srtContent,
                            env: env
                        ),
                        nil
                    )
                } catch {
                    return (nil, error.localizedDescription)
                }
            }.value
            guard let self else { return }

            if let fileSet = result.0 {
                self.logAutomation(
                    "subtitle_autosave_backup_saved",
                    fields: [
                        "reason": .string(reason),
                        "source_display_name": .string(metadata.sourceDisplayName),
                        "subtitle_count": .int(metadata.subtitleCount),
                        "changed_segment_count": .int(metadata.changedSegmentCount),
                        "nle_clip_count": .int(env.nleTimelineClips.count),
                        "selected_nle_clip_id": .string(env.selectedNLEClipID ?? ""),
                        "cut_boundary_count": .int(env.cutBoundaries.count),
                        "backup_filename": .string(fileSet.srtURL.lastPathComponent),
                        "metadata_filename": .string(fileSet.metadataURL.lastPathComponent),
                        "status": .string("ok")
                    ]
                )
                self.recentProjects = self.recentProjectStore.updateTemporarySave(
                    for: context,
                    savedAt: metadata.savedAt
                )
                if self.subtitleAutosaveContext == context {
                    self.recordRecentMediaSessionIfPossible(
                        reason: "autosave_\(reason)",
                        lastTemporarySaveAt: metadata.savedAt
                    )
                }
                return
            }

            let failure = result.1 ?? CocoaError(.fileWriteUnknown).localizedDescription
            self.logAutomation(
                "subtitle_autosave_backup_failed",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "status": .string("error"),
                    "failure": .string(failure)
                ]
            )
            if self.subtitleAutosaveContext == context {
                self.statusMessage = AppUIStrings.autosaveBackupFailed(failure)
            }
        }
    }

    func removeAutosaveBackupIfPossible(reason: SubtitleAutosaveTrigger) {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        removeAutosaveBackup(for: subtitleAutosaveContext, reason: reason.rawValue)
    }

    /// Removes the recovery copy of one context without touching the pending
    /// autosave task (a durable publish may be running inside that task).
    func removeAutosaveBackup(for context: SubtitleAutosaveBackupContext, reason: String) {
        let sourceDisplayName = subtitleAutosaveSourceDisplayName
        let store = subtitleAutosaveBackupStore
        let previousWriteTask = subtitleAutosaveBackupWriteTask
        subtitleAutosaveBackupWriteTask = Task { @MainActor [weak self] in
            await previousWriteTask?.value
            let result = await Task.detached(priority: .utility) { () -> (Bool?, String?) in
                do {
                    return (try store.removeBackup(for: context), nil)
                } catch {
                    return (nil, error.localizedDescription)
                }
            }.value
            guard let self else { return }

            if result.0 == true {
                self.recentProjects = self.recentProjectStore.updateTemporarySave(
                    for: context,
                    savedAt: nil
                )
                self.logAutomation(
                    "subtitle_autosave_backup_removed",
                    fields: [
                        "reason": .string(reason),
                        "source_display_name": .string(sourceDisplayName),
                        "status": .string("ok")
                    ]
                )
                return
            }
            guard let failure = result.1 else { return }
            self.logAutomation(
                "subtitle_autosave_backup_remove_failed",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(sourceDisplayName),
                    "status": .string("error"),
                    "failure": .string(failure)
                ]
            )
        }
    }

    // MARK: - Session replacement

    /// Whether replacing the editor session must first publish the current one.
    /// Mirrors the Home-exit durability boundary (`editorHomeExitSaveDecision`):
    /// only a session with loaded video has a durable project to write.
    nonisolated static func sessionReplacementRequiresDurableSave(
        hasUnsavedEditChanges: Bool,
        isVideoLoaded: Bool,
        isHelpPracticeSession: Bool,
        isPreviewMode: Bool,
        queueOwnsDurability: Bool
    ) -> Bool {
        hasUnsavedEditChanges
            && isVideoLoaded
            && !isHelpPracticeSession
            && !isPreviewMode
            && !queueOwnsDurability
    }

    /// Call first in a user-initiated open/import that replaces the session.
    /// Returns true when the caller must return now: the current project is
    /// being saved, and `replay` runs once that save succeeded. A failed save
    /// keeps the session and leaves the save routine's failure message up.
    func deferSessionReplacementUntilSaved(
        source: String,
        replay: @escaping @MainActor () -> Void
    ) -> Bool {
        let modelID = ObjectIdentifier(self)
        guard !SessionReplacementSaveGate.settledModels.contains(modelID),
              Self.sessionReplacementRequiresDurableSave(
                hasUnsavedEditChanges: hasAutosaveEligibleEditChanges,
                isVideoLoaded: isVideoLoaded,
                isHelpPracticeSession: isHelpPracticeSession,
                isPreviewMode: previewMode,
                queueOwnsDurability: batchCaptionQueueOwnsDurability
                    || batchCaptionQueueEditorSession != nil
              ) else {
            return false
        }
        logAutomation(
            "session_replacement_save_started",
            fields: ["source": .string(source), "status": .string("started")]
        )
        Task { @MainActor [weak self] in
            guard let self else { return }
            let statusBeforeSave = self.statusMessage
            let saved = await self.saveCurrentProjectAsFCPXMLForSaveAction(
                reason: SubtitleAutosaveTrigger.importReplace.rawValue
            )
            if !saved, self.statusMessage == statusBeforeSave {
                // The save stopped without its own message; never fail silently.
                self.statusMessage = AppUIStrings.autosaveFailedMessage
            }
            self.logAutomation(
                "session_replacement_save_finished",
                fields: [
                    "source": .string(source),
                    "status": .string(saved ? "ok" : "blocked")
                ]
            )
            guard saved else { return }
            // One save per request: the replay passes the gate even when an
            // edit landed while the save was publishing.
            SessionReplacementSaveGate.settledModels.insert(modelID)
            defer { SessionReplacementSaveGate.settledModels.remove(modelID) }
            replay()
        }
        return true
    }
}

/// Models whose pending session replacement already saved and is replaying.
@MainActor
private enum SessionReplacementSaveGate {
    static var settledModels = Set<ObjectIdentifier>()
}
