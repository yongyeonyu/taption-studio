import Foundation
import Combine
import AVFoundation
import Photos

private nonisolated enum TaptionProjectArchiveImportOutcome: Sendable {
    case success(URL)
    case failure(String)
    case cancelled
}

// MARK: - Extension
extension ContentViewModel {
        func handleImportPickerResult(_ result: Result<[URL], Error>) {
            let activeMode = importPickerMode
            isImportPickerPresented = false
            switch activeMode {
            case .files:
                handleImportResult(result)
            case .project:
                handleProjectImportPickerResult(result)
            case .companionFolder:
                handleCompanionFolderImportResult(result)
            case .lumaProject:
                handleLumaProjectPickerResult(result)
            }
        }

        func handleProjectImportPickerResult(_ result: Result<[URL], Error>) {
            importPickerMode = .files
            isImportPickerPresented = false
            switch result {
            case .success(let urls):
                guard let selectedURL = urls.first else {
                    reportEmptyProjectFolderImport(folderURL: nil)
                    return
                }
                replaceActiveImportSecurityScopes(with: [selectedURL])
                if selectedURL.pathExtension.lowercased()
                    == LocalAISSProjectStore.projectTransferArchiveExtension {
                    importTaptionProjectArchive(selectedURL)
                    return
                }
                let selectedFolderURL = selectedURL
                persistGrantedCompanionFolders(for: [selectedFolderURL])
                let projectURLs = ProjectFolderImportResolver.projectURLs(
                    in: selectedFolderURL
                )
                guard !projectURLs.isEmpty else {
                    reportEmptyProjectFolderImport(folderURL: selectedFolderURL)
                    return
                }
                guard projectURLs.count == 1, let projectURL = projectURLs.first else {
                    reportAmbiguousProjectFolderImport(
                        folderURL: selectedFolderURL,
                        projectCount: projectURLs.count
                    )
                    return
                }
                addActiveImportSecurityScopes(for: projectURLs)
                logAutomation(
                    "project_folder_import_resolved",
                    fields: [
                        "folder": .string(AutomationLogger.pathTail(selectedFolderURL)),
                        "project_count": .int(projectURLs.count),
                        "projects": .string(Self.fileListDescription(projectURLs))
                    ]
                )
                importProjectFromSelectedFolder(projectURL)
            case .failure(let error):
                let nsError = error as NSError
                if nsError.domain == NSCocoaErrorDomain,
                   nsError.code == CocoaError.userCancelled.rawValue {
                    logAutomation(
                        "project_folder_import_cancelled",
                        fields: ["status": .string("cancelled")]
                    )
                    return
                }
                statusMessage = AppUIStrings.fileOpenFailed(error.localizedDescription)
                logAutomation(
                    "project_folder_import_failed",
                    fields: [
                        "status": .string("error"),
                        "reason": .string(error.localizedDescription)
                    ]
                )
            }
        }

        private func importTaptionProjectArchive(_ archiveURL: URL) {
            guard taptionProjectArchiveImportTask == nil else { return }
            let projectDirectoryURL = localProjectStore.projectDirectoryURL
            let worker = Task.detached(priority: .userInitiated) {
                () -> TaptionProjectArchiveImportOutcome in
                do {
                    let store = LocalAISSProjectStore(
                        projectDirectoryURL: projectDirectoryURL
                    )
                    return .success(try store.importTaptionProjectArchive(at: archiveURL))
                } catch is CancellationError {
                    return .cancelled
                } catch {
                    return .failure(error.localizedDescription)
                }
            }
            taptionProjectArchiveImportTask = Task { [weak self] in
                let outcome = await withTaskCancellationHandler {
                    await worker.value
                } onCancel: {
                    worker.cancel()
                }
                guard let self else { return }
                self.taptionProjectArchiveImportTask = nil
                switch outcome {
                case .success(let importedURL):
                    guard !Task.isCancelled else { return }
                    guard self.loadFCPXMLProject(from: importedURL) else {
                        self.projectImportErrorMessage = self.statusMessage
                        return
                    }
                    self.logAutomation(
                        "project_archive_import_route",
                        fields: [
                            "status": .string("ok"),
                            "route": .string("taption_archive"),
                            "filename": .string(AutomationLogger.pathTail(importedURL))
                        ]
                    )
                case .failure(let reason):
                    let message = AppUIStrings.projectLoadFailed(reason)
                    self.projectImportErrorMessage = message
                    self.statusMessage = message
                    self.logAutomation(
                        "project_archive_import_route",
                        fields: [
                            "status": .string("error"),
                            "route": .string("taption_archive"),
                            "reason": .string(reason)
                        ]
                    )
                case .cancelled:
                    self.logAutomation(
                        "project_archive_import_route",
                        fields: [
                            "status": .string("cancelled"),
                            "route": .string("taption_archive")
                        ]
                    )
                }
            }
        }

        private func reportEmptyProjectFolderImport(folderURL: URL?) {
            projectImportErrorMessage = AppUIStrings.projectImportEmptyMessage
            statusMessage = AppUIStrings.projectImportEmptyMessage
            logAutomation(
                "project_folder_import_empty",
                fields: [
                    "status": .string("empty"),
                    "folder": .string(folderURL.map(AutomationLogger.pathTail) ?? "")
                ]
            )
        }

        private func reportAmbiguousProjectFolderImport(
            folderURL: URL,
            projectCount: Int
        ) {
            projectImportErrorMessage = AppUIStrings.projectImportAmbiguousMessage
            statusMessage = AppUIStrings.projectImportAmbiguousMessage
            logAutomation(
                "project_folder_import_ambiguous",
                fields: [
                    "status": .string("ambiguous"),
                    "folder": .string(AutomationLogger.pathTail(folderURL)),
                    "project_count": .int(projectCount)
                ]
            )
        }

        private func importProjectFromSelectedFolder(_ projectURL: URL) {
            let pathExtension = projectURL.pathExtension.lowercased()
            switch pathExtension {
            case "fcpxml":
                if ProjectFolderImportResolver.isNativeTaptionProject(projectURL) {
                    do {
                        let importedURL = try localProjectStore.importTaptionProject(
                            at: projectURL
                        )
                        guard loadFCPXMLProject(from: importedURL) else {
                            projectImportErrorMessage = statusMessage
                            return
                        }
                        logAutomation(
                            "project_folder_import_route",
                            fields: [
                                "status": .string("ok"),
                                "route": .string("taption"),
                                "filename": .string(
                                    AutomationLogger.pathTail(importedURL)
                                )
                            ]
                        )
                    } catch {
                        let message = AppUIStrings.projectLoadFailed(
                            error.localizedDescription
                        )
                        projectImportErrorMessage = message
                        statusMessage = message
                        logAutomation(
                            "project_folder_import_route",
                            fields: [
                                "status": .string("error"),
                                "route": .string("taption"),
                                "reason": .string(error.localizedDescription)
                            ]
                        )
                    }
                } else if !loadFCPXMLProject(from: projectURL) {
                    projectImportErrorMessage = statusMessage
                } else {
                    logAutomation(
                        "project_folder_import_route",
                        fields: [
                            "status": .string("ok"),
                            "route": .string("final_cut"),
                            "filename": .string(
                                AutomationLogger.pathTail(projectURL)
                            )
                        ]
                    )
                }
            case "lfarchive", "lfpackage":
                if !loadLumaFusionProject(from: projectURL) {
                    projectImportErrorMessage = statusMessage
                } else {
                    logAutomation(
                        "project_folder_import_route",
                        fields: [
                            "status": .string("ok"),
                            "route": .string("lumafusion"),
                            "filename": .string(
                                AutomationLogger.pathTail(projectURL)
                            )
                        ]
                    )
                }
            default:
                projectImportErrorMessage = AppUIStrings.projectImportUnsupportedMessage
                statusMessage = AppUIStrings.projectImportUnsupportedMessage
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
    
        @discardableResult
        func loadSrt(from url: URL, allowCompanionFolderFallback: Bool = true) -> Bool {
            do {
                let data = try textFileData(
                    from: url,
                    maximumByteCount: SRTDocumentPreview.maximumByteCount
                )
                guard let content = SRTTextDecoder.decode(data) else {
                    throw SRTDocumentPreview.LoadError.unsupportedEncoding
                }
                let parsedSubtitles = SRTParser.parse(
                    content,
                    speakerColorMap: subtitleStyleSettings.normalized.srtColorMapByHex,
                    allowsSpeakerColorMapping: canUseSpeakerColorTaggedSRT
                ).filter { SRTDocumentPreview.isValidCue(start: $0.start, end: $0.end) }
                guard !parsedSubtitles.isEmpty else {
                    throw SRTDocumentPreview.LoadError.invalidSubtitles
                }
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

                flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
                replaceSelectedSrtURL(with: url)
                subtitleStyleSettings = appliedImport.styleSettings
                let missingSpeakerAvatarPackCount = restoreProjectSpeakerAvatarPacks(
                    projectURL: nil
                )
                replaceImportedSubtitles(
                    appliedImport.subtitles,
                    quantizationContext: "srt_load"
                )
                analyzeCurrentSpeakerAvatarPerformancesIfNeeded()
                createPreloadedVoiceInputPlaceholderIfNeeded()
                statusMessage = missingSpeakerAvatarPackCount > 0
                    ? AppUIStrings.speakerAvatarPackMissingWarning(
                        missingSpeakerAvatarPackCount
                    )
                    : AppUIStrings.srtLoadedMessage(
                        url.lastPathComponent,
                        subtitleCount: subtitles.count
                    )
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
                recordRecentMediaSessionIfPossible(reason: "srt_loaded")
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
                    ScriptTextImport.makeSegments(from: content),
                    quantizationContext: "text_seed_load"
                )
                statusMessage = AppUIStrings.textSeedLoadedMessage(url.lastPathComponent, subtitleCount: subtitles.count)
                logAutomation(
                    "text_seed_loaded",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "segment_count": .int(subtitles.count),
                        "timing_model": .string("script_char_count_language_profile"),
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
            var ordered: [SubtitleSegment] = []
            ordered.reserveCapacity(min(subtitles.count, selectedIDs.count))
            for segment in subtitles where selectedIDs.contains(segment.id) && !segment.isGap {
                ordered.append(segment)
            }
            ordered.sort { lhs, rhs in
                if lhs.start == rhs.start { return lhs.index < rhs.index }
                return lhs.start < rhs.start
            }
            return ordered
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
            // This replaces the subtitle document and detaches the project
            // below. Its old raw captions and edit overlays must not be saved
            // into the new document or hydrate over the imported text later.
            resetSourceSubtitleDomainSession(reason: "subtitle_import_\(quantizationContext)")
            beginSpeechAnalysisProjectTransition(
                reason: "subtitle_import_\(quantizationContext)"
            )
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
    
            let normalized = normalizedImportedSubtitles(
                importedSegments,
                fps: normalizationFPS
            )
            subtitles = automaticallyAlignedImportedSubtitles(
                normalized,
                context: quantizationContext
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
            pendingPlaybackSelectionSyncID = nil
            playbackBoundaryTransactionIndex = 0
            selectedSubtitleLoopSegmentID = nil
            selectedSubtitleLoopTimeRange = nil
            isSelectedSubtitleLoopPlaybackActive = false
            voiceScriptState.releaseRecordingStorageLeases()
            voiceScriptState = VoiceScriptAuthoringState()
            voiceInputSpeechSessionStartUptime = nil
            voiceInputSpeechLastMeterUpdateUptime = nil
            voiceInputSpeechRequestID = nil
            voiceInputSpeechOriginalSegmentID = nil
            voiceInputSpeechOriginalText = nil
            voiceInputSpeechInactivityDeadline = nil
            voiceInputSpeechInactivityTask?.cancel()
            voiceInputSpeechInactivityTask = nil
            resetSubtitleEditHistory()
            resetSubtitleSaveBaseline()

            // Source-subtitle structure: importing a user subtitle document
            // detached this session from any loaded project (above), so it is a
            // NEW project — the structure gate turns on and the opened file is
            // registered as the raw source truth for the frames it captions.
            // Legacy bundles are unaffected: they are no longer loaded here.
            markSourceSubtitleStructureForNewProjectSession(reason: quantizationContext)
            registerImportedSubtitleFileSourceDomainIfPossible(context: quantizationContext)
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
    
        func textFileData(from url: URL, maximumByteCount: Int? = nil) throws -> Data {
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw CocoaError(.fileReadNoPermission)
            }
            do {
                if maximumByteCount != nil {
                    return try SRTDocumentPreview.readData(from: url)
                }
                return try Data(contentsOf: url)
            } catch let directReadError {
                if let loadError = directReadError as? SRTDocumentPreview.LoadError,
                   loadError == .tooLarge {
                    throw loadError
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
                        coordinatedData = try boundedTextData(
                            at: coordinatedURL,
                            maximumByteCount: maximumByteCount
                        )
                    } catch {
                        coordinatedReadError = error
                    }
                }
    
                if let coordinatedData {
                    return coordinatedData
                }
                var bridgedReadError: Error?
                do {
                    if let bridgeData = try bridgedTextFileData(
                        from: url,
                        maximumByteCount: maximumByteCount
                    ) {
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
                    if let companionFolderData = try companionFolderTextFileData(
                        from: url,
                        maximumByteCount: maximumByteCount
                    ) {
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
    
        func bridgedTextFileData(
            from url: URL,
            maximumByteCount: Int? = nil
        ) throws -> Data? {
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
                    if let coordinatedCandidateData = try coordinatedData(
                        at: candidateURL,
                        maximumByteCount: maximumByteCount
                    ) {
                        bridgedData = coordinatedCandidateData
                    } else {
                        bridgedData = try boundedTextData(
                            at: candidateURL,
                            maximumByteCount: maximumByteCount
                        )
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
    
        func companionFolderTextFileData(
            from url: URL,
            maximumByteCount: Int? = nil
        ) throws -> Data? {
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
    
            if let coordinatedCandidateData = try coordinatedData(
                at: candidateURL,
                maximumByteCount: maximumByteCount
            ) {
                return coordinatedCandidateData
            }
            return try boundedTextData(at: candidateURL, maximumByteCount: maximumByteCount)
        }
    
        func coordinatedData(
            at url: URL,
            maximumByteCount: Int? = nil
        ) throws -> Data? {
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
                    coordinatedData = try boundedTextData(
                        at: coordinatedURL,
                        maximumByteCount: maximumByteCount
                    )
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

        private func boundedTextData(at url: URL, maximumByteCount: Int?) throws -> Data {
            if let maximumByteCount {
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true else {
                    throw SRTDocumentPreview.LoadError.unavailable
                }
                guard let size = values.fileSize, size <= maximumByteCount else {
                    throw SRTDocumentPreview.LoadError.tooLarge
                }

                guard let stream = InputStream(url: url) else {
                    throw SRTDocumentPreview.LoadError.unavailable
                }
                stream.open()
                defer { stream.close() }
                var data = Data()
                var buffer = [UInt8](repeating: 0, count: 64 * 1024)
                while true {
                    try Task.checkCancellation()
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    guard count >= 0 else {
                        throw stream.streamError ?? SRTDocumentPreview.LoadError.unavailable
                    }
                    if count == 0 { break }
                    guard count <= maximumByteCount - data.count else {
                        throw SRTDocumentPreview.LoadError.tooLarge
                    }
                    data.append(contentsOf: buffer.prefix(count))
                }
                return data
            }
            return try Data(contentsOf: url)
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
            pendingVideoCanvasDisplaySettingsUndoBefore = nil
            canUndoSubtitleEdit = false
            canRedoSubtitleEdit = false
            subtitleEditHistoryFocusTarget = nil
        }

        func baseName(for url: URL) -> String {
            PairedFileResolver.companionGroupKey(for: url)
        }

        var shouldEmitAutomationLog: Bool {
            !previewMode || Self.isRunningUnderXCTest
        }

        func logAutomation(_ event: String, fields: [String: AutomationLogValue] = [:]) {
            guard shouldEmitAutomationLog else { return }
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
