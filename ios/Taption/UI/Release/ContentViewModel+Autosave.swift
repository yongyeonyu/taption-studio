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
            self.performAutosaveBackup(trigger: .debounce)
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
