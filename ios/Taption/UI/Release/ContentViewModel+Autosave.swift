import Foundation
import Combine

// MARK: - Subtitle Autosave & Recovery Extension
extension ContentViewModel {
    func scheduleAutosaveBackupIfNeeded() {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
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

    /// Owner B3: the debounced edit commit promotes the autosave to a durable
    /// FCPXML project save (LumaFusion-style — invisible, only a message on
    /// failure). Serialized so writes never overlap: an edit that lands while a
    /// save is in flight sets the pending flag and reschedules once the in-flight
    /// save finishes. The gather → write → baseline reset inside
    /// `saveProjectAsFCPXML` runs without suspension on the main actor, so the
    /// saved baseline always matches exactly what was written (no lost edits).
    /// (The ad gate that formerly fronted the manual save is being removed in the
    /// paid/no-ads conversion, so the durable project save is unconditional.)
    func runInstantDurableAutosave() async {
        guard !previewMode, hasUnsavedPersistenceMetadataChanges else { return }
        guard instantAutosaveCoalescing.requestSave() == .run else {
            // A save is already in flight; this edit coalesced into the single
            // pending re-run.
            return
        }
        _ = await saveProjectAsFCPXML(
            to: fcpxmlProjectSaveURL(),
            reason: SubtitleAutosaveTrigger.debounce.rawValue,
            silent: true
        )
        if instantAutosaveCoalescing.finishSave() {
            // Edits arrived during the save — reschedule one more debounced save.
            scheduleAutosaveBackupIfNeeded()
        }
    }

    func performAutosaveBackup(trigger: SubtitleAutosaveTrigger) {
        performAutosaveBackup(reason: trigger.rawValue)
    }

    func performAutosaveBackup(reason: String) {
        guard !previewMode,
              hasUnsavedPersistenceMetadataChanges else {
            return
        }

        let context = subtitleAutosaveContext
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
            subtitleMetadata: subtitleMetadataSidecarSnapshot
        )

        let env = SubtitleAutosaveBackupEnvironment(
            playheadFrame: videoState.currentFrame,
            zoomScale: timelineZoomScale,
            editHistory: subtitleEditHistory,
            nleTimelineClips: nleTimelineClips,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            cutBoundaries: currentProjectCutBoundariesForPersistence(),
            markers: currentProjectMarkersForPersistence(),
            videoCanvasDisplaySettings: videoCanvasDisplaySettings
        )

        do {
            let fileSet = try subtitleAutosaveBackupStore.writeBackup(
                for: context,
                metadata: metadata,
                srtContent: srtExportDocument.content,
                env: env
            )
            logAutomation(
                "subtitle_autosave_backup_saved",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "nle_clip_count": .int(nleTimelineClips.count),
                    "selected_nle_clip_id": .string(selectedNLEClipID ?? ""),
                    "cut_boundary_count": .int(env.cutBoundaries.count),
                    "backup_filename": .string(fileSet.srtURL.lastPathComponent),
                    "metadata_filename": .string(fileSet.metadataURL.lastPathComponent),
                    "status": .string("ok")
                ]
            )
            recentProjects = recentProjectStore.updateTemporarySave(
                for: context,
                savedAt: metadata.savedAt
            )
            recordRecentMediaSessionIfPossible(
                reason: "autosave_\(reason)",
                lastTemporarySaveAt: metadata.savedAt
            )
        } catch {
            logAutomation(
                "subtitle_autosave_backup_failed",
                fields: [
                    "reason": .string(reason),
                    "source_display_name": .string(metadata.sourceDisplayName),
                    "subtitle_count": .int(metadata.subtitleCount),
                    "changed_segment_count": .int(metadata.changedSegmentCount),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }

    func removeAutosaveBackupIfPossible(reason: SubtitleAutosaveTrigger) {
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil

        do {
            let context = subtitleAutosaveContext
            let removed = try subtitleAutosaveBackupStore.removeBackup(for: context)
            guard removed else { return }
            recentProjects = recentProjectStore.updateTemporarySave(
                for: context,
                savedAt: nil
            )
            logAutomation(
                "subtitle_autosave_backup_removed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("ok")
                ]
            )
        } catch {
            logAutomation(
                "subtitle_autosave_backup_remove_failed",
                fields: [
                    "reason": .string(reason.rawValue),
                    "source_display_name": .string(subtitleAutosaveSourceDisplayName),
                    "status": .string("error"),
                    "failure": .string(error.localizedDescription)
                ]
            )
        }
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
