import Foundation

extension ContentViewModel {
    func loadAISSProject(from url: URL) {
        projectOpenLoadSession.cancel()
        loadAISSProject(from: url, preloadedResult: nil)
    }

    func loadAISSProject(
        from url: URL,
        preloadedResult: AISSProjectEditableTrackLoadResult?
    ) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let result = try preloadedResult ?? projectEditableTrackLoader(url)
            let mapped = result.mappedFields
            beginSpeechAnalysisProjectTransition(reason: "aiss_project_open")
            loadedAISSProjectURL = url
            let finalSubtitles = normalizedImportedSubtitles(
                result.subtitles,
                fps: currentImportedSubtitleNormalizationFPS
            )
            let loadedSidecar = loadSubtitleMetadataSidecarIfPresent(
                alongside: result.trackURL,
                context: "project_load"
            )
            let appliedProjectMetadata = applyLoadedSubtitleMetadataSidecar(
                loadedSidecar,
                to: finalSubtitles,
                sourceURL: result.trackURL,
                context: "project_load"
            )

            videoCanvasDisplaySettings = mapped.videoCanvasDisplaySettings
            let mediaURL = mapped.mediaAsset?.url
            let photoLibraryVideoIdentifier = projectPhotoLibraryVideoIdentifier(
                mapped: mapped,
                mediaURL: mediaURL
            )
            let usesProjectNLETimeline = mapped.mode.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() == "multiclip" || mapped.clips.count > 1
            var pendingPhotoLibraryProjectRestore: (identifier: String, displayName: String)?
            var pendingFileProjectMediaLoadURL: URL?
            var projectOpenRuntimeMediaWillAttach = false
            var projectOpenNoRuntimeMediaReason = "metadata_only"

            if let mediaURL,
               mediaURL.scheme?.lowercased() != "ph",
               FileManager.default.fileExists(atPath: mediaURL.path) {
                if usesProjectNLETimeline {
                    replaceSelectedVideoURL(with: mediaURL)
                    restoreAudioEnhancementOnProjectOpen(
                        projectURL: url,
                        sourceMediaURL: mediaURL
                    )
                    applyProjectTimelineMetadata(mapped)
                    projectOpenNoRuntimeMediaReason = "nle_timeline_selection_only"
                } else {
                    projectOpenRuntimeMediaWillAttach = true
                    pendingFileProjectMediaLoadURL = mediaURL
                }
            } else if let photoLibraryVideoIdentifier {
                // Owner-requested access algorithm: confirm/request Photos
                // permission the moment a photo-library project opens so a
                // denied/limited library surfaces recovery UI instead of a
                // silently broken project.
                Task { @MainActor [weak self] in
                    await self?.ensurePhotoLibraryReadAccess(context: "project_open")
                }
                replaceSelectedPhotoLibraryVideo(with: photoLibraryVideoIdentifier)
                applyProjectTimelineMetadata(mapped)
                if shouldRestorePhotoLibraryVideoDirectlyForProjectLoad(
                    mapped: mapped,
                    usesProjectNLETimeline: usesProjectNLETimeline,
                    photoLibraryVideoIdentifier: photoLibraryVideoIdentifier
                ) {
                    projectOpenRuntimeMediaWillAttach = true
                    // Timeline-clip-source restore: the identifier was recovered
                    // from a timeline clip's ph:// source, so the manifest's
                    // primary path is a dead file and the clip's derived name is
                    // an opaque Photos identifier tail (e.g. "001"). Present the
                    // project's own title instead of either junk name.
                    let identifierCameFromTimelineClips =
                        Self.normalizedPhotoLibraryIdentifier(mapped.photoLibraryVideoIdentifier) == nil
                        && mediaURL.flatMap(Self.photoLibraryIdentifier(from:)) == nil
                    let restoreDisplayName: String
                    if identifierCameFromTimelineClips, mapped.clips.count == 1 {
                        restoreDisplayName = mapped.title.isEmpty
                            ? url.deletingPathExtension().lastPathComponent
                            : mapped.title
                        videoState.sourceName = restoreDisplayName
                    } else {
                        restoreDisplayName = mapped.mediaAsset?.displayName ?? mapped.title
                    }
                    pendingPhotoLibraryProjectRestore = (
                        photoLibraryVideoIdentifier,
                        restoreDisplayName
                    )
                } else {
                    projectOpenNoRuntimeMediaReason = "photo_library_restore_deferred_to_nle"
                    logAutomation(
                        "project_photo_video_restore_deferred_to_nle",
                        fields: fieldsWithProjectOpenTrace([
                            "project": .string(AutomationLogger.pathTail(url)),
                            "clip_count": .int(mapped.clips.count),
                            "source": .string("photo_library_project"),
                            "status": .string("deferred")
                        ], context: currentProjectOpenTraceContext())
                    )
                }
            } else {
                projectOpenNoRuntimeMediaReason = "project_metadata_only"
                applyProjectTimelineMetadata(mapped)
            }

            replaceSelectedSrtURL(with: result.trackURL)
            subtitles = appliedProjectMetadata.subtitles
            subtitleStyleSettings = appliedProjectMetadata.styleSettings
            let missingSpeakerAvatarPackCount = restoreProjectSpeakerAvatarPacks(
                projectURL: url
            )
            dismissedSubtitleImportRepairFingerprint = nil
            subtitleImportRepairPrompt = nil
            needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
            applyFrameQuantizationOverlapCorrectionIfNeeded(context: "project_load")
            autoRepairImportedSubtitleErrorsIfNeeded(context: "project_load")
            projectReferenceTracks = result.referenceTracks
            restoreAudioEnhancementOnProjectOpen(
                projectURL: url,
                sourceMediaURL: mediaURL
            )
            // Source-subtitle structure: a legacy `.aissproj` bundle predates
            // the structure marker by definition — close the gate so the
            // classic pipeline runs untouched.
            resetSourceSubtitleDomainSession(reason: "aiss_project_load")
            AISSProjectVADAssetStore.restoreAsset(projectURL: url)
            restoreProjectSpeakerRecognitionIfAvailable(projectURL: url)
            projectEditableFinalTrackURL = result.trackURL
            reacquireSelectedFileSecurityScopes()
            recentProjects = recentProjectStore.recordProject(
                url: url,
                autosaveContext: SubtitleAutosaveBackupStore.projectContext(for: url)
            )
            selectedSubtitleID = nil
            lastPlaybackActiveSubtitleID = nil
            pendingPlaybackSelectionSyncID = nil
            playbackBoundaryTransactionIndex = 0
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
            prewarmLoadedProjectEditingRuntime(source: "aiss_project_load")
            let displayTitle = mapped.title.isEmpty ? url.deletingPathExtension().lastPathComponent : mapped.title
            statusMessage = missingSpeakerAvatarPackCount > 0
                ? AppUIStrings.speakerAvatarPackMissingWarning(
                    missingSpeakerAvatarPackCount
                )
                : AppUIStrings.projectLoadedMessage(
                    displayTitle,
                    subtitleCount: subtitles.count
                )
            markProjectShellInteractiveIfNeeded(
                projectURL: url,
                subtitleCount: subtitles.count
            )
            markProjectSubtitlesFirstPaintedIfNeeded(
                projectURL: url,
                subtitleCount: subtitles.count
            )
            let projectLoadedTraceContext = currentProjectOpenTraceContext()
            if let pendingFileProjectMediaLoadURL {
                loadVideo(from: pendingFileProjectMediaLoadURL)
                statusMessage = missingSpeakerAvatarPackCount > 0
                    ? AppUIStrings.speakerAvatarPackMissingWarning(
                        missingSpeakerAvatarPackCount
                    )
                    : AppUIStrings.projectLoadedMessage(
                        displayTitle,
                        subtitleCount: subtitles.count
                    )
            }
            if !projectOpenRuntimeMediaWillAttach {
                markProjectOpenNoRuntimeMediaIfNeeded(reason: projectOpenNoRuntimeMediaReason)
            }
            logAutomation(
                "project_loaded",
                fields: fieldsWithProjectOpenTrace([
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "title": .string(DiagnosticsUserContentMask.displayName(mapped.title)),
                    "final_srt": .string(AutomationLogger.pathTail(result.trackURL)),
                    "segment_count": .int(subtitles.count),
                    "reference_track_count": .int(mapped.referenceTextTracks.count),
                    "readable_reference_track_count": .int(result.referenceTracks.filter { $0.isReadable }.count),
                    "reference_segment_count": .int(result.referenceTracks.reduce(0) { $0 + $1.preservedSegmentCount }),
                    "total_frames": .int(mapped.totalFrames),
                    "last_playhead_frame": .int(mapped.lastPlayheadFrame),
                    "status": .string("ok")
                ], context: projectLoadedTraceContext)
            )
            if let pendingPhotoLibraryProjectRestore {
                restorePhotoLibraryVideoForProjectLoad(
                    localIdentifier: pendingPhotoLibraryProjectRestore.identifier,
                    projectURL: url,
                    projectDisplayName: pendingPhotoLibraryProjectRestore.displayName
                )
            }
            logAutomation(
                "recent_project_recorded",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "recent_count": .int(recentProjects.count),
                    "status": .string("ok")
                ]
            )
            // Pre-`48a97fca1` frame-143 damage OFFER. Queued for the next
            // main-actor turn; never mutates the opened document by itself.
            scheduleSubtitleDamageScanAfterProjectOpen(context: "aiss_project_open")
            ensureVADDisplayAnalysisIfNeeded(reason: "legacy_project_open_ready")
        } catch {
            reportAISSProjectLoadFailure(error, url: url)
        }
    }

    func reportAISSProjectLoadFailure(_ error: Error, url: URL) {
        statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
        logAutomation(
            "project_load_failed",
            fields: fieldsWithProjectOpenTrace([
                "filename": .string(AutomationLogger.pathTail(url)),
                "status": .string("error"),
                "reason": .string(error.localizedDescription)
            ], context: currentProjectOpenTraceContext())
        )
    }
}
