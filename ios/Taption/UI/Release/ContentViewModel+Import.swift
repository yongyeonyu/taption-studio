import Foundation
import Combine
import AVFoundation
import Photos

// MARK: - Extension
extension ContentViewModel {
        func handleImportPickerResult(_ result: Result<[URL], Error>) {
            let activeMode = importPickerMode
            isImportPickerPresented = false
            switch activeMode {
            case .files:
                handleImportResult(result)
            case .companionFolder:
                handleCompanionFolderImportResult(result)
            case .lumaProject:
                handleLumaProjectPickerResult(result)
            }
        }
    
        func handleImportResult(_ result: Result<[URL], Error>) {
            importPickerMode = .files
            isCompanionAccessPickerPresented = false
            companionImportSession.invalidatePickerRequest()
            switch result {
            case .success(let urls):
                companionImportSession.clear()
                isImportPickerPresented = false
                replaceActiveImportSecurityScopes(with: urls)
                persistGrantedCompanionFolders(for: urls)
                reacquireCompanionFolderSecurityScopes()
                let resolution = PairedFileResolver.expandedImportResolution(
                    for: urls,
                    startsSecurityScopedAccess: true,
                    allowsFileCoordination: false
                )
                importAccessBridgeURLByFileKey = resolution.accessBridgeURLByFileKey
                let expandedURLs = resolution.urls
                addActiveImportSecurityScopes(for: expandedURLs)
                persistGrantedCompanionFolders(for: expandedURLs)
                logAutomation(
                    "file_open_completed",
                    fields: [
                        "selected_count": .int(urls.count),
                        "resolved_count": .int(expandedURLs.count),
                        "security_scope_count": .int(activeImportSecurityScopedURLs.count),
                        "selected_files": .string(Self.fileListDescription(urls)),
                        "resolved_files": .string(Self.fileListDescription(expandedURLs)),
                        "security_scope_files": .string(Self.fileListDescription(activeImportSecurityScopedURLs))
                    ]
                )
                handleImportedFiles(expandedURLs)
            case .failure(let error):
                clearCompanionFolderImportState()
                statusMessage = AppUIStrings.fileOpenFailed(error.localizedDescription)
                logAutomation(
                    "file_open_failed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    
        func handleCompanionFolderImportResult(_ result: Result<[URL], Error>) {
            isImportPickerPresented = false
            isCompanionAccessPickerPresented = false
            companionImportSession.invalidatePickerRequest()
            guard let pendingImport = companionImportSession.pendingImport else { return }
    
            switch result {
            case .success(let urls):
                guard let accessURL = urls.first else {
                    companionImportSession.clear()
                    statusMessage = AppUIStrings.matchingSubtitleFolderAccessCancelledMessage
                    logAutomation(
                        "companion_folder_access_cancelled",
                        fields: [
                            "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                            "status": .string("cancelled")
                        ]
                    )
                    return
                }
    
                addActiveImportSecurityScopes(for: [accessURL])
                persistGrantedCompanionFolders(for: [accessURL])
                reacquireCompanionFolderSecurityScopes()
    
                let preferredFolderPath = Self.directoryURL(from: accessURL)?.standardizedFileURL.path ??
                    accessURL.deletingLastPathComponent().standardizedFileURL.path
                let directSubtitleURL = matchingPendingSubtitleAccessURL(
                    accessURL,
                    pendingImport: pendingImport
                )
                let resolvedSubtitleURL = directSubtitleURL ?? companionFolderCandidateURL(
                    for: pendingImport.subtitleURL,
                    preferredFolderPath: preferredFolderPath
                )
    
                guard let resolvedSubtitleURL else {
                    companionImportSession.clear()
                    statusMessage = AppUIStrings.matchingSubtitleNotFoundInFolderMessage(
                        pendingImport.subtitleURL.lastPathComponent
                    )
                    logAutomation(
                        "companion_folder_access_not_found",
                        fields: [
                            "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                            "folder_name": .string(AutomationLogger.pathTail(accessURL)),
                            "status": .string("missing")
                        ]
                    )
                    return
                }
    
                importAccessBridgeURLByFileKey[PairedFileResolver.normalizedFileKey(for: resolvedSubtitleURL)] = pendingImport.bridgeURL
                companionImportSession.clear()
                logAutomation(
                    "companion_folder_access_granted",
                    fields: [
                        "subtitle_filename": .string(AutomationLogger.pathTail(resolvedSubtitleURL)),
                        "bridge_filename": .string(AutomationLogger.pathTail(pendingImport.bridgeURL)),
                        "folder_name": .string(AutomationLogger.pathTail(accessURL)),
                        "access_kind": .string(directSubtitleURL == nil ? "folder" : "subtitle"),
                        "status": .string("ok")
                    ]
                )
                if loadSrt(from: resolvedSubtitleURL, allowCompanionFolderFallback: false),
                   let selectedVideoURL,
                   baseName(for: selectedVideoURL) == baseName(for: resolvedSubtitleURL) {
                    statusMessage = AppUIStrings.pairedFilesMessage(1)
                }
            case .failure(let error):
                companionImportSession.clear()
                let nsError = error as NSError
                if nsError.domain == NSCocoaErrorDomain,
                   nsError.code == CocoaError.userCancelled.rawValue {
                    statusMessage = AppUIStrings.matchingSubtitleFolderAccessCancelledMessage
                    logAutomation(
                        "companion_folder_access_cancelled",
                        fields: [
                            "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                            "status": .string("cancelled")
                        ]
                    )
                    return
                }
    
                statusMessage = AppUIStrings.matchingSubtitleFolderAccessFailed(error.localizedDescription)
                logAutomation(
                    "companion_folder_access_failed",
                    fields: [
                        "subtitle_filename": .string(AutomationLogger.pathTail(pendingImport.subtitleURL)),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    
        func handlePhotoLibraryVideoSelection(localIdentifier: String?) async {
            let requestID = UUID()
            photoLibraryVideoLoadRequestID = requestID
            selectedPhotoLibraryVideoIdentifier = localIdentifier
            statusMessage = AppUIStrings.photoVideoOpeningMessage
            logAutomation(
                "photo_video_open_requested",
                fields: [
                    "source": .string("photo_library"),
                    "has_identifier": .bool(localIdentifier?.isEmpty == false),
                    "status": .string("requested")
                ]
            )
    
            do {
                let video = try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: localIdentifier)
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                loadPhotoLibraryVideo(video)
            } catch {
                guard photoLibraryVideoLoadRequestID == requestID else { return }
                handlePhotoLibraryVideoOpenFailure(error)
            }
        }
    
        func preparePhotoLibraryVideoImport() async -> Bool {
            do {
                try await PhotoLibraryVideoPlaybackPipeline.ensureReadAccess()
                return true
            } catch {
                handlePhotoLibraryVideoOpenFailure(error)
                return false
            }
        }
    
        func handlePhotoLibraryVideoOpenFailure(_ error: Error) {
            selectedPhotoLibraryVideoIdentifier = nil
            statusMessage = AppUIStrings.photoVideoOpenFailed(error.localizedDescription)
            logAutomation(
                "photo_video_open_failed",
                fields: [
                    "source": .string("photo_library"),
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
    
        func handleImportedFiles(_ urls: [URL]) {
            let importBatch = importedFileBatch(from: urls)
            applyImportedProjects(importBatch.projectURLs)
    
            guard !shouldIgnoreImportedFileBatch(importBatch, selectedCount: urls.count) else {
                return
            }
    
            let batchSummary = applyImportedFileBatch(importBatch)
            reportImportedFileBatchResult(batchSummary)
        }
    
        func applyImportedProjects(_ projectURLs: [URL]) {
            guard !projectURLs.isEmpty else { return }
            projectURLs.forEach { loadAISSProject(from: $0) }
        }
    
        func shouldIgnoreImportedFileBatch(
            _ importBatch: ImportedFileBatch,
            selectedCount: Int
        ) -> Bool {
            guard importBatch.isUnsupportedImport || importBatch.isProjectOnlyImport else {
                return false
            }
            guard !importBatch.isProjectOnlyImport else {
                return true
            }
    
            statusMessage = AppUIStrings.unsupportedFilesMessage
            logAutomation(
                "file_open_ignored",
                fields: [
                    "status": .string("unsupported"),
                    "selected_count": .int(selectedCount)
                ]
            )
            return true
        }
    
        struct ImportedVideoSubtitlePair {
            let videoURL: URL
            let subtitleURL: URL
        }
    
        struct ImportedFileBatch {
            let projectURLs: [URL]
            let videos: [URL]
            let srts: [URL]
            let textDocuments: [URL]
            let pairedVideoSubtitles: [ImportedVideoSubtitlePair]
            let standaloneVideos: [URL]
            let standaloneSubtitles: [URL]
    
            var videoCount: Int { videos.count }
            var srtCount: Int { srts.count }
            var textCount: Int { textDocuments.count }
            var projectCount: Int { projectURLs.count }
            var pairCount: Int { pairedVideoSubtitles.count }
            var hasMediaOrTextImports: Bool {
                !videos.isEmpty || !srts.isEmpty || !textDocuments.isEmpty
            }
            var isProjectOnlyImport: Bool {
                projectCount > 0 && !hasMediaOrTextImports
            }
            var isUnsupportedImport: Bool {
                projectCount == 0 && !hasMediaOrTextImports
            }
        }
    
        func importedFileBatch(from urls: [URL]) -> ImportedFileBatch {
            let projectURLs = urls.filter(PairedFileResolver.isAISSProjectFile)
            let remainingURLs = urls.filter { !PairedFileResolver.isAISSProjectFile($0) }
            let videos = remainingURLs.filter(PairedFileResolver.isVideoFile)
            let srts = remainingURLs.filter(PairedFileResolver.isSRTFile)
            let textDocuments = remainingURLs.filter(PairedFileResolver.isPlainTextFile)
    
            let videoGroups = Dictionary(grouping: videos, by: PairedFileResolver.companionGroupKey)
            let srtGroups = Dictionary(grouping: srts, by: PairedFileResolver.companionGroupKey)
            let pairedNames = Set(videoGroups.keys).intersection(srtGroups.keys)
            let pairedVideoSubtitles: [ImportedVideoSubtitlePair] = pairedNames.sorted().compactMap { name in
                guard let videoURL = videoGroups[name]?.last,
                      let subtitleURL = srtGroups[name]?.last else {
                    return nil
                }
                return ImportedVideoSubtitlePair(videoURL: videoURL, subtitleURL: subtitleURL)
            }
    
            return ImportedFileBatch(
                projectURLs: projectURLs,
                videos: videos,
                srts: srts,
                textDocuments: textDocuments,
                pairedVideoSubtitles: pairedVideoSubtitles,
                standaloneVideos: videos.filter {
                    !pairedNames.contains(PairedFileResolver.companionGroupKey(for: $0))
                },
                standaloneSubtitles: srts.filter {
                    !pairedNames.contains(PairedFileResolver.companionGroupKey(for: $0))
                }
            )
        }
    
        func applyImportedFileBatch(
            _ importBatch: ImportedFileBatch
        ) -> ImportedFileBatchSummary {
            let loadedPairCount = importBatch.pairedVideoSubtitles.reduce(into: 0) { count, pair in
                if loadPairedVideoAndSubtitle(videoURL: pair.videoURL, subtitleURL: pair.subtitleURL) {
                    count += 1
                }
            }
            importBatch.standaloneVideos.forEach { loadVideo(from: $0) }
            var loadedStandaloneSrtCount = 0
            for srt in importBatch.standaloneSubtitles {
                if loadSrt(from: srt) {
                    loadedStandaloneSrtCount += 1
                }
            }
            importBatch.textDocuments.forEach { loadTextDocument(from: $0) }
    
            return ImportedFileBatchSummary(
                importBatch: importBatch,
                loadedPairCount: loadedPairCount,
                loadedSrtCount: loadedPairCount + loadedStandaloneSrtCount,
                pendingCompanionSubtitleFilename: companionImportSession.pendingImport?.subtitleURL.lastPathComponent
            )
        }
    
        @discardableResult
        func loadPairedVideoAndSubtitle(videoURL: URL, subtitleURL: URL) -> Bool {
            let didLoadSubtitle = loadSrt(from: subtitleURL)
            loadVideo(from: videoURL)
            logAutomation(
                "paired_video_subtitle_loaded",
                fields: [
                    "video": .string(AutomationLogger.pathTail(videoURL)),
                    "subtitle": .string(AutomationLogger.pathTail(subtitleURL)),
                    "status": .string(didLoadSubtitle ? "ok" : "subtitle_failed")
                ]
            )
            return didLoadSubtitle
        }
    
        struct ImportedFileBatchSummary {
            let videoCount: Int
            let srtCount: Int
            let textCount: Int
            let projectCount: Int
            let pairCount: Int
            let statusMessage: String
            var automationFields: [String: AutomationLogValue] {
                [
                    "video_count": .int(videoCount),
                    "srt_count": .int(srtCount),
                    "text_count": .int(textCount),
                    "project_count": .int(projectCount),
                    "pair_count": .int(pairCount)
                ]
            }
    
            init(
                importBatch: ImportedFileBatch,
                loadedPairCount: Int,
                loadedSrtCount: Int,
                pendingCompanionSubtitleFilename: String?
            ) {
                videoCount = importBatch.videoCount
                srtCount = loadedSrtCount
                textCount = importBatch.textCount
                projectCount = importBatch.projectCount
                pairCount = loadedPairCount
    
                if let pendingCompanionSubtitleFilename {
                    statusMessage = AppUIStrings.matchingSubtitleFolderAccessMessage(
                        pendingCompanionSubtitleFilename
                    )
                } else if pairCount > 0 {
                    statusMessage = AppUIStrings.pairedFilesMessage(pairCount)
                } else if videoCount > 0 && srtCount > 0 && textCount > 0 {
                    statusMessage = AppUIStrings.loadedVideoSrtAndTextMessage(
                        videoCount: videoCount,
                        srtCount: srtCount,
                        textCount: textCount
                    )
                } else if videoCount > 0 && textCount > 0 {
                    statusMessage = AppUIStrings.loadedVideoAndTextMessage(
                        videoCount: videoCount,
                        textCount: textCount
                    )
                } else if srtCount > 0 && textCount > 0 {
                    statusMessage = AppUIStrings.loadedSrtAndTextMessage(
                        srtCount: srtCount,
                        textCount: textCount
                    )
                } else if videoCount > 0 && srtCount > 0 {
                    statusMessage = AppUIStrings.loadedVideoAndSrtMessage(
                        videoCount: videoCount,
                        srtCount: srtCount
                    )
                } else if videoCount > 0 {
                    statusMessage = AppUIStrings.loadedVideoMessage(videoCount)
                } else if textCount > 0 {
                    statusMessage = AppUIStrings.loadedTextMessage(textCount)
                } else {
                    statusMessage = AppUIStrings.loadedSrtMessage(srtCount)
                }
            }
        }
    
        func reportImportedFileBatchResult(_ batchSummary: ImportedFileBatchSummary) {
            statusMessage = batchSummary.statusMessage
    
            logAutomation(
                "import_batch_loaded",
                fields: batchSummary.automationFields
            )
        }
    
        func loadAISSProject(from url: URL) {
            flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
    
            do {
                let result = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: url)
                let mapped = result.mappedFields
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
    
                if let mediaURL = mapped.mediaAsset?.url,
                   FileManager.default.fileExists(atPath: mediaURL.path) {
                    loadVideo(from: mediaURL)
                } else {
                    applyProjectTimelineMetadata(mapped)
                }
    
                replaceSelectedSrtURL(with: result.trackURL)
                subtitles = appliedProjectMetadata.subtitles
                subtitleStyleSettings = appliedProjectMetadata.styleSettings
                dismissedSubtitleImportRepairFingerprint = nil
                subtitleImportRepairPrompt = nil
                needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
                applyFrameQuantizationOverlapCorrectionIfNeeded(context: "project_load")
                autoRepairImportedSubtitleErrorsIfNeeded(context: "project_load")
                projectReferenceTracks = result.referenceTracks
                loadedAISSProjectURL = url
                projectEditableFinalTrackURL = result.trackURL
                reacquireSelectedFileSecurityScopes()
                clearSubtitleAutosaveRecoveryOverride()
                recentProjects = recentProjectStore.recordProject(url: url)
                selectedSubtitleID = nil
                lastPlaybackActiveSubtitleID = nil
                resetSubtitleEditHistory()
                resetSubtitleSaveBaseline()
                let displayTitle = mapped.title.isEmpty ? url.deletingPathExtension().lastPathComponent : mapped.title
                statusMessage = AppUIStrings.projectLoadedMessage(displayTitle, subtitleCount: subtitles.count)
                logAutomation(
                    "project_loaded",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "title": .string(mapped.title),
                        "final_srt": .string(AutomationLogger.pathTail(result.trackURL)),
                        "segment_count": .int(subtitles.count),
                        "reference_track_count": .int(mapped.referenceTextTracks.count),
                        "readable_reference_track_count": .int(result.referenceTracks.filter { $0.isReadable }.count),
                        "reference_segment_count": .int(result.referenceTracks.reduce(0) { $0 + $1.preservedSegmentCount }),
                        "total_frames": .int(mapped.totalFrames),
                        "last_playhead_frame": .int(mapped.lastPlayheadFrame),
                        "status": .string("ok")
                    ]
                )
                logAutomation(
                    "recent_project_recorded",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "recent_count": .int(recentProjects.count),
                        "status": .string("ok")
                    ]
                )
            } catch {
                statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
                logAutomation(
                    "project_load_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    
        func openRecentProject(_ entry: RecentProjectEntry) {
            let access = recentProjectStore.resolvedAccess(for: entry)
            defer {
                access.stopAccessingIfNeeded()
            }
    
            guard FileManager.default.fileExists(atPath: access.url.path) else {
                recentProjects = recentProjectStore.removeProject(id: entry.id)
                statusMessage = AppUIStrings.recentProjectUnavailableMessage
                logAutomation(
                    "recent_project_unavailable",
                    fields: [
                        "filename": .string(entry.displayName),
                        "recent_count": .int(recentProjects.count),
                        "status": .string("missing")
                    ]
                )
                return
            }
    
            logAutomation(
                "recent_project_opened",
                fields: [
                    "filename": .string(entry.displayName),
                    "status": .string("requested")
                ]
            )
            loadAISSProject(from: access.url)
        }
    
    
        @discardableResult
        func loadSrt(from url: URL, allowCompanionFolderFallback: Bool = true) -> Bool {
            flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
            do {
                let content = try textFileContent(from: url)
                replaceSelectedSrtURL(with: url)
                let parsedSubtitles = SRTParser.parse(
                    content,
                    speakerColorMap: subtitleStyleSettings.normalized.srtColorMapByHex,
                    allowsSpeakerColorMapping: canUseSpeakerColorTaggedSRT
                )
                let loadedSidecar = loadSubtitleMetadataSidecarIfPresent(
                    alongside: url,
                    context: "srt_load"
                )
                let appliedImport = applyLoadedSubtitleMetadataSidecar(
                    loadedSidecar,
                    to: parsedSubtitles,
                    sourceURL: url,
                    context: "srt_load"
                )
                subtitleStyleSettings = appliedImport.styleSettings
                replaceImportedSubtitles(
                    appliedImport.subtitles,
                    quantizationContext: "srt_load"
                )
                createPreloadedVoiceInputPlaceholderIfNeeded()
                statusMessage = AppUIStrings.srtLoadedMessage(url.lastPathComponent, subtitleCount: subtitles.count)
                logAutomation(
                    "srt_loaded",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "segment_count": .int(subtitles.count),
                        "first_start": .double(subtitles.first?.start ?? 0),
                        "last_end": .double(subtitles.last?.end ?? 0),
                        "status": .string("ok")
                    ]
                )
                return true
            } catch {
                if allowCompanionFolderFallback,
                   prepareCompanionFolderFallbackIfNeeded(for: url, error: error) {
                    return false
                }
                statusMessage = AppUIStrings.srtLoadFailed(error.localizedDescription)
                logAutomation(
                    "srt_load_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
                return false
            }
        }
    
        func loadTextDocument(from url: URL) {
            flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
            clearSelectedSrtURL()
            do {
                let content = try textFileContent(from: url)
                replaceImportedSubtitles(
                    PlainTextSubtitleSeedParser.parse(content),
                    quantizationContext: "text_seed_load"
                )
                statusMessage = AppUIStrings.textSeedLoadedMessage(url.lastPathComponent, subtitleCount: subtitles.count)
                logAutomation(
                    "text_seed_loaded",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "segment_count": .int(subtitles.count),
                        "default_duration_sec": .double(PlainTextSubtitleSeedParser.defaultSegmentDuration),
                        "status": .string("ok")
                    ]
                )
            } catch {
                statusMessage = AppUIStrings.textSeedLoadFailed(error.localizedDescription)
                logAutomation(
                    "text_seed_load_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    
        func loadSubtitleMetadataSidecarIfPresent(
            alongside srtURL: URL,
            context: String
        ) -> SubtitleMetadataSidecar? {
            do {
                let sidecar = try SubtitleMetadataSidecar.loadIfPresent(alongside: srtURL)
                guard let sidecar else {
                    return nil
                }
                logAutomation(
                    "subtitle_metadata_sidecar_loaded",
                    fields: [
                        "context": .string(context),
                        "filename": .string(AutomationLogger.pathTail(srtURL)),
                        "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                        "segment_count": .int(sidecar.segments.count),
                        "status": .string("ok")
                    ]
                )
                return sidecar
            } catch {
                logAutomation(
                    "subtitle_metadata_sidecar_load_failed",
                    fields: [
                        "context": .string(context),
                        "filename": .string(AutomationLogger.pathTail(srtURL)),
                        "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
                return nil
            }
        }
    
        func applyLoadedSubtitleMetadataSidecar(
            _ sidecar: SubtitleMetadataSidecar?,
            to subtitles: [SubtitleSegment],
            sourceURL: URL?,
            context: String
        ) -> SubtitleMetadataApplicationResult {
            guard let sidecar else {
                return SubtitleMetadataApplicationResult(
                    subtitles: subtitles,
                    styleSettings: subtitleStyleSettings.normalized,
                    didApplySegmentMetadata: false
                )
            }
    
            let application = sidecar.applying(to: subtitles)
            logAutomation(
                "subtitle_metadata_sidecar_applied",
                fields: [
                    "context": .string(context),
                    "filename": .string(sourceURL.map(AutomationLogger.pathTail) ?? ""),
                    "segment_count": .int(application.subtitles.count),
                    "did_apply_segment_metadata": .bool(application.didApplySegmentMetadata),
                    "status": .string(application.didApplySegmentMetadata ? "ok" : "style_only")
                ]
            )
            return application
        }
    
        func syncSubtitleMetadataSidecarIfPossible(to srtURL: URL, mode: String) {
            let snapshot = subtitleMetadataSidecarSnapshot
            let didAccess = srtURL.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    srtURL.stopAccessingSecurityScopedResource()
                }
            }
    
            do {
                let sidecarURL = try SubtitleMetadataSidecar.sync(
                    snapshot: snapshot,
                    alongside: srtURL
                )
                logAutomation(
                    "subtitle_metadata_sidecar_synced",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(srtURL)),
                        "sidecar_filename": .string(
                            (sidecarURL ?? SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL)).lastPathComponent
                        ),
                        "save_mode": .string(mode),
                        "has_metadata": .bool(snapshot != nil),
                        "status": .string(snapshot == nil ? "removed" : "ok")
                    ]
                )
            } catch {
                logAutomation(
                    "subtitle_metadata_sidecar_sync_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(srtURL)),
                        "sidecar_filename": .string(SubtitleMetadataSidecar.sidecarURL(forSRTURL: srtURL).lastPathComponent),
                        "save_mode": .string(mode),
                        "has_metadata": .bool(snapshot != nil),
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }
    


    

    
        func trimmedSegmentsForAutomationIfNeeded(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
            guard let rawLimit = ProcessInfo.processInfo.environment["AISS_MAX_PRELOAD_SEGMENTS"],
                  let limit = Int(rawLimit),
                  limit > 0 else {
                return segments
            }
            return Array(segments.prefix(limit))
        }
    
        func speakerPreviewSegmentsIfNeeded(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
            guard ProcessInfo.processInfo.environment["AISS_FORCE_SPEAKER_PREVIEW"] == "1",
                  !segments.isEmpty else {
                return segments
            }
            let slots = SpeakerPresentation.slots
            return segments.enumerated().map { offset, segment in
                guard !segment.isGap else { return segment }
                return segment.updatingSpeaker(slots[offset % slots.count].id)
            }
        }
    
        func applyForcedUnsavedChangeMarkersForSnapshotIfNeeded() {
            guard ProcessInfo.processInfo.environment["AISS_FORCE_UNSAVED_CHANGE_MARKERS"] == "1",
                  let firstIndex = subtitles.firstIndex(where: { !$0.isGap }) else {
                return
            }
    
            let before = subtitles
            let first = subtitles[firstIndex]
            subtitles[firstIndex] = first.updatingTiming(
                start: first.start + 0.08,
                end: first.end + 0.08
            )
    
            if let durationIndex = subtitles.indices.first(where: { $0 != firstIndex && !subtitles[$0].isGap }) {
                let second = subtitles[durationIndex]
                subtitles[durationIndex] = second.updatingTiming(
                    start: second.start,
                    end: second.end + 0.18
                )
    
                if let textIndex = subtitles.indices.first(where: { $0 != firstIndex && $0 != durationIndex && !subtitles[$0].isGap }) {
                    let third = subtitles[textIndex]
                    subtitles[textIndex] = third.updatingText(third.text + " edited")
                } else {
                    subtitles[durationIndex] = subtitles[durationIndex].updatingText(subtitles[durationIndex].text + " edited")
                }
            } else {
                subtitles[firstIndex] = subtitles[firstIndex].updatingText(subtitles[firstIndex].text + " edited")
            }
    
            selectedSubtitleID = subtitles[firstIndex].id
            registerSubtitleEdit(before: before)
        }
    
        func applyForcedGlobalCanvasOverlapIfNeeded() {
            guard ProcessInfo.processInfo.environment["AISS_FORCE_GLOBAL_CANVAS_OVERLAP"] == "1" else {
                return
            }
    
            let realIndices = subtitles.indices.filter { !subtitles[$0].isGap }
            guard realIndices.count >= 2 else { return }
    
            subtitles[realIndices[0]] = subtitles[realIndices[0]].updatingTiming(start: 23.0, end: 25.0)
            subtitles[realIndices[1]] = subtitles[realIndices[1]].updatingTiming(start: 23.0, end: 34.0)
            if realIndices.count >= 3 {
                subtitles[realIndices[2]] = subtitles[realIndices[2]].updatingTiming(start: 25.0, end: 27.0)
            }
            if realIndices.count >= 4 {
                subtitles[realIndices[3]] = subtitles[realIndices[3]].updatingTiming(start: 27.0, end: 29.0)
            }
        }
    
        func splitTextWithoutLeadingDash(_ text: String) -> String {
            let lines = text
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { line -> String in
                    var value = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
                    if value.hasPrefix("-") {
                        value = String(value.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    return value
                }
                .filter { !$0.isEmpty }
            return lines.joined(separator: "\n")
        }
    
        func orderedRealSubtitleSegments(withIDs segmentIDs: [UUID]) -> [SubtitleSegment] {
            let selectedIDs = Set(segmentIDs)
            return subtitles
                .filter { selectedIDs.contains($0.id) && !$0.isGap }
                .sorted { lhs, rhs in
                    if lhs.start == rhs.start { return lhs.index < rhs.index }
                    return lhs.start < rhs.start
                }
        }
    
        func orderedRealSubtitleSelection(for selection: SubtitleSegmentSelectionActionState) -> [SubtitleSegment] {
            orderedRealSubtitleSegments(withIDs: selection.selectedSegmentIDs)
        }
    
        func syncVoiceScriptRecordingState(
            replacing replacementSegmentID: UUID?,
            removing removedSegmentIDs: [UUID]
        ) {
            let uniqueRemovedSegmentIDs = Array(Set(removedSegmentIDs))
            if let replacementSegmentID {
                let sourceIDs = uniqueRemovedSegmentIDs.filter { $0 != replacementSegmentID }
                voiceScriptState.moveAnyRecording(
                    from: sourceIDs,
                    to: replacementSegmentID
                )
            }
    
            voiceScriptState.removeRecordings(for: uniqueRemovedSegmentIDs)
    
            if let selectedSegmentID = voiceScriptState.selectedSegmentID,
               uniqueRemovedSegmentIDs.contains(selectedSegmentID) {
                voiceScriptState.selectedSegmentID = replacementSegmentID
            }
        }
    
        func normalizedMergeText(_ texts: [String]) -> String {
            texts
                .map { $0.replacingOccurrences(of: "\u{2028}", with: "\n") }
                .flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }
                .map(String.init)
                .joined(separator: " ")
        }
    
        func replaceImportedSubtitles(
            _ importedSegments: [SubtitleSegment],
            quantizationContext: String
        ) {
            clearSubtitleAutosaveRecoveryOverride()
            let prepared = speakerPreviewSegmentsIfNeeded(
                trimmedSegmentsForAutomationIfNeeded(importedSegments)
            )
            let normalizationFPS = currentImportedSubtitleNormalizationFPS
            let correctedRaw = videoState.totalFrames > 0
                ? SubtitleTimelineRows.correctingQuantizationOverlaps(
                    for: prepared,
                    fps: normalizationFPS
                )
                : prepared
            let rawCorrectedCount = zip(prepared, correctedRaw).filter { $0 != $1 }.count
            let quantizedCorrectedCount: Int
            if videoState.totalFrames > 0 {
                let uncorrectedQuantized = quantizeSubtitleSegments(prepared, fps: normalizationFPS)
                let correctedQuantized = quantizeSubtitleSegments(correctedRaw, fps: normalizationFPS)
                quantizedCorrectedCount = zip(uncorrectedQuantized, correctedQuantized).filter { $0 != $1 }.count
            } else {
                quantizedCorrectedCount = 0
            }
            let overlapCorrectedCount = max(rawCorrectedCount, quantizedCorrectedCount)
    
            subtitles = normalizedImportedSubtitles(
                importedSegments,
                fps: normalizationFPS
            )
            dismissedSubtitleImportRepairFingerprint = nil
            subtitleImportRepairPrompt = nil
            needsPostMetadataImportedSubtitleNormalization = videoState.totalFrames == 0
    
            if overlapCorrectedCount > 0 {
                logAutomation(
                    "subtitle_quantization_overlap_corrected",
                    fields: [
                        "context": .string(quantizationContext),
                        "corrected_count": .int(overlapCorrectedCount),
                        "fps": .double(canvasVideoState.normalizedFPS),
                        "status": .string("ok")
                    ]
                )
            } else {
                applyFrameQuantizationOverlapCorrectionIfNeeded(context: quantizationContext)
            }
            autoRepairImportedSubtitleErrorsIfNeeded(context: quantizationContext)
            projectReferenceTracks = []
            loadedAISSProjectURL = nil
            projectEditableFinalTrackURL = nil
            selectedSubtitleID = nil
            lastPlaybackActiveSubtitleID = nil
            selectedSubtitleLoopSegmentID = nil
            selectedSubtitleLoopTimeRange = nil
            isSelectedSubtitleLoopPlaybackActive = false
            voiceScriptState = VoiceScriptAuthoringState()
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()
        }
    
        func textFileContent(from url: URL) throws -> String {
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw CocoaError(.fileReadNoPermission)
            }
            var usedEncoding = String.Encoding.utf8
            if let resolved = try? String(contentsOf: url, usedEncoding: &usedEncoding) {
                return resolved
            }
    
            let rawData = try textFileData(from: url)
    
            let utf16Encodings: [String.Encoding] = [
                .utf16,
                .utf16LittleEndian,
                .utf16BigEndian,
                .unicode
            ]
            if isLikelyUTF16TextData(rawData) {
                for encoding in utf16Encodings {
                    if let resolved = String(data: rawData, encoding: encoding) {
                        return resolved
                    }
                }
            }
    
            let fallbacks: [String.Encoding] = [
                .utf8,
                .ascii,
                .isoLatin1,
                .windowsCP1252
            ]
            for encoding in fallbacks {
                if let resolved = String(data: rawData, encoding: encoding) {
                    return resolved
                }
            }
    
            if !isLikelyUTF16TextData(rawData) {
                for encoding in utf16Encodings {
                    if let resolved = String(data: rawData, encoding: encoding) {
                        return resolved
                    }
                }
            }
    
            throw CocoaError(.fileReadUnknownStringEncoding)
        }
    
        func textFileData(from url: URL) throws -> Data {
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw CocoaError(.fileReadNoPermission)
            }
            do {
                return try Data(contentsOf: url)
            } catch let directReadError {
                var coordinatedData: Data?
                var coordinatedReadError: Error?
                var coordinationError: NSError?
                NSFileCoordinator(filePresenter: nil).coordinate(
                    readingItemAt: url,
                    options: [],
                    error: &coordinationError
                ) { coordinatedURL in
                    do {
                        coordinatedData = try Data(contentsOf: coordinatedURL)
                    } catch {
                        coordinatedReadError = error
                    }
                }
    
                if let coordinatedData {
                    return coordinatedData
                }
                var bridgedReadError: Error?
                do {
                    if let bridgeData = try bridgedTextFileData(from: url) {
                        logAutomation(
                            "text_file_read_bridged",
                            fields: [
                                "filename": .string(AutomationLogger.pathTail(url)),
                                "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                                "status": .string("ok")
                            ]
                        )
                        return bridgeData
                    }
                } catch {
                    bridgedReadError = error
                }
                var companionFolderReadError: Error?
                do {
                    if let companionFolderData = try companionFolderTextFileData(from: url) {
                        logAutomation(
                            "text_file_read_companion_folder",
                            fields: [
                                "filename": .string(AutomationLogger.pathTail(url)),
                                "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                                "status": .string("ok")
                            ]
                        )
                        return companionFolderData
                    }
                } catch {
                    companionFolderReadError = error
                }
                if accessBridgeURL(for: url) == nil {
                    logAutomation(
                        "text_file_read_bridge_unavailable",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "status": .string("missing")
                        ]
                    )
                }
                if let bridgedReadError {
                    logAutomation(
                        "text_file_read_bridge_failed",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "bridge_filename": .string(AutomationLogger.pathTail(accessBridgeURL(for: url) ?? url)),
                            "status": .string("error"),
                            "reason": .string(bridgedReadError.localizedDescription)
                        ]
                    )
                    throw bridgedReadError
                }
                if let companionFolderReadError {
                    logAutomation(
                        "text_file_read_companion_folder_failed",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "status": .string("error"),
                            "reason": .string(companionFolderReadError.localizedDescription)
                        ]
                    )
                    throw companionFolderReadError
                }
    
                if let coordinatedReadError {
                    throw coordinatedReadError
                }
                if let coordinationError {
                    throw coordinationError
                }
                throw directReadError
            }
        }
    
        func bridgedTextFileData(from url: URL) throws -> Data? {
            guard let bridgeURL = accessBridgeURL(for: url) else {
                return nil
            }
            guard PairedFileResolver.normalizedFileKey(for: bridgeURL) != PairedFileResolver.normalizedFileKey(for: url) else {
                return nil
            }
    
            var bridgedData: Data?
            var bridgedReadError: Error?
            var coordinationError: NSError?
            var resolvedCandidateURL: URL?
            var resolvedCandidateSource = "fallback_path"
            var resolvedDirectoryCandidateCount = 0
            NSFileCoordinator(filePresenter: nil).coordinate(
                readingItemAt: bridgeURL,
                options: [],
                error: &coordinationError
            ) { coordinatedBridgeURL in
                let coordinatedParentURL = coordinatedBridgeURL.deletingLastPathComponent()
                let directoryCandidates = (try? FileManager.default.contentsOfDirectory(
                    at: coordinatedParentURL,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )) ?? []
                resolvedDirectoryCandidateCount = directoryCandidates.count
                let matchedCandidateURL = directoryCandidates.first(where: {
                    Self.bridgedFilenameKey(for: $0) == Self.bridgedFilenameKey(for: url)
                })
                let candidateURL = matchedCandidateURL
                    ?? coordinatedParentURL.appendingPathComponent(url.lastPathComponent, isDirectory: false)
                resolvedCandidateURL = candidateURL
                resolvedCandidateSource = matchedCandidateURL == nil ? "fallback_path" : "directory_listing"
                do {
                    if let coordinatedCandidateData = try coordinatedData(at: candidateURL) {
                        bridgedData = coordinatedCandidateData
                    } else {
                        bridgedData = try Data(contentsOf: candidateURL)
                    }
                } catch {
                    bridgedReadError = error
                }
            }
    
            if let resolvedCandidateURL {
                logAutomation(
                    "text_file_bridge_candidate_resolved",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "bridge_filename": .string(AutomationLogger.pathTail(bridgeURL)),
                        "candidate_filename": .string(AutomationLogger.pathTail(resolvedCandidateURL)),
                        "candidate_source": .string(resolvedCandidateSource),
                        "directory_candidate_count": .int(resolvedDirectoryCandidateCount)
                    ]
                )
            }
            if let bridgedData {
                return bridgedData
            }
            if let bridgedReadError {
                throw bridgedReadError
            }
            if let coordinationError {
                throw coordinationError
            }
            return nil
        }
    
        func companionFolderTextFileData(from url: URL) throws -> Data? {
            let preferredFolderPath = accessBridgeURL(for: url)?
                .deletingLastPathComponent()
                .standardizedFileURL
                .path
            guard let candidateURL = companionFolderCandidateURL(
                for: url,
                preferredFolderPath: preferredFolderPath
            ) else {
                return nil
            }
    
            if let coordinatedCandidateData = try coordinatedData(at: candidateURL) {
                return coordinatedCandidateData
            }
            return try Data(contentsOf: candidateURL)
        }
    
        func coordinatedData(at url: URL) throws -> Data? {
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw CocoaError(.fileReadNoPermission)
            }
            var coordinatedData: Data?
            var coordinatedReadError: Error?
            var coordinationError: NSError?
            NSFileCoordinator(filePresenter: nil).coordinate(
                readingItemAt: url,
                options: [],
                error: &coordinationError
            ) { coordinatedURL in
                do {
                    coordinatedData = try Data(contentsOf: coordinatedURL)
                } catch {
                    coordinatedReadError = error
                }
            }
    
            if let coordinatedData {
                return coordinatedData
            }
            if let coordinatedReadError {
                throw coordinatedReadError
            }
            if let coordinationError {
                throw coordinationError
            }
            return nil
        }
    
        static func bridgedFilenameKey(for url: URL) -> String {
            (url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent)
                .precomposedStringWithCanonicalMapping
                .lowercased()
        }
    
        func isLikelyUTF16TextData(_ data: Data) -> Bool {
            if data.count < 4 {
                return false
            }
    
            let bytes = Array(data)
            if bytes[0] == 0xFF && bytes[1] == 0xFE {
                return true
            }
            if bytes[0] == 0xFE && bytes[1] == 0xFF {
                return true
            }
    
            let zeroByteCount = bytes.filter { $0 == 0 }.count
            guard zeroByteCount > bytes.count / 3 else {
                return false
            }
    
            let halfLength = bytes.count / 2
            let evenZeroCount = stride(from: 0, to: bytes.count, by: 2).filter { bytes[$0] == 0 }.count
            let oddZeroCount = stride(from: 1, to: bytes.count, by: 2).filter { bytes[$0] == 0 }.count
            let zeroDominance = max(evenZeroCount, oddZeroCount)
            if zeroDominance < halfLength / 2 {
                return false
            }
    
            return true
        }
    
        func resetSubtitleEditHistory() {
            subtitleEditHistory.reset()
            canUndoSubtitleEdit = false
            canRedoSubtitleEdit = false
            subtitleEditHistoryFocusTarget = nil
        }
    
        func baseName(for url: URL) -> String {
            PairedFileResolver.companionGroupKey(for: url)
        }
    
        func logAutomation(_ event: String, fields: [String: AutomationLogValue] = [:]) {
            guard !previewMode || NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil else { return }
            automationLogger(event, fields)
        }
    
        static var previewWaveformPeaks: [Float] {
            WaveformPeaks.normalize([0.18, 0.72, 0.28, 0.58, 0.34, 0.82, 0.25, 0.66, 0.31, 0.92, 0.42])
        }
    
        static func forcedRecentProjectsFromEnvironment() -> [RecentProjectEntry] {
            let env = ProcessInfo.processInfo.environment
            guard env["AISS_FORCE_RECENT_PROJECTS"] == "1" else { return [] }
            let primaryPath = env["AISS_FORCE_RECENT_PROJECT_PATH"] ?? "/Documents/Desktop Sample.aissproj"
            let secondaryPath = "/Documents/Tutorial Edit.aissproj"
            return [
                RecentProjectEntry(
                    id: primaryPath,
                    displayName: URL(fileURLWithPath: primaryPath).deletingPathExtension().lastPathComponent,
                    path: primaryPath,
                    bookmarkData: nil,
                    lastOpenedAt: Date(timeIntervalSince1970: 2)
                ),
                RecentProjectEntry(
                    id: secondaryPath,
                    displayName: "Tutorial Edit",
                    path: secondaryPath,
                    bookmarkData: nil,
                    lastOpenedAt: Date(timeIntervalSince1970: 1)
                )
            ]
        }
    
        static let previewWaveformRequestID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

}
