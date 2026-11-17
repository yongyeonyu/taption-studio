import Foundation

nonisolated enum ProjectFolderImportResolver {
    /// `.finalier` packages open as projects; `fcpxml`/Luma files are third-party
    /// imports into a new project.
    static let supportedExtensions = Set(["finalier", "fcpxml", "lfarchive", "lfpackage"])

    static func projectURLs(
        in selectedFolderURL: URL,
        fileManager: FileManager = .default
    ) -> [URL] {
        let standardizedFolderURL = selectedFolderURL.standardizedFileURL
        guard isDirectory(standardizedFolderURL, fileManager: fileManager) else {
            return []
        }

        // A LumaFusion package can itself be a directory/package selected by
        // the Files picker.
        if supportedExtensions.contains(standardizedFolderURL.pathExtension.lowercased()) {
            return [standardizedFolderURL]
        }

        guard let children = try? fileManager.contentsOfDirectory(
            at: standardizedFolderURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return children
            .map(\.standardizedFileURL)
            .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
            .sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
    }

    private static func isDirectory(
        _ url: URL,
        fileManager: FileManager
    ) -> Bool {
        var isDirectory: ObjCBool = false
        return fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }
}

extension ContentViewModel {
    func handleImportedFiles(_ urls: [URL]) {
        let importBatch = importedFileBatch(from: urls)
        // A selection of only `.finalier` packages opens off the main actor. A
        // mixed selection keeps the synchronous open so the later entries still
        // replace it in selection order.
        if importBatch.finalierURLs.count == importBatch.projectCount,
           !importBatch.hasMediaOrTextImports,
           let first = importBatch.finalierURLs.first {
            applyImportedFinalierProjectOffMain(first)
            return
        }
        applyImportedFinalierProjects(importBatch.finalierURLs)
        applyImportedFCPXMLProjects(importBatch.fcpxmlURLs)
        applyImportedLumaFusionProjects(importBatch.lumaProjectURLs)

        guard !shouldIgnoreImportedFileBatch(importBatch, selectedCount: urls.count) else {
            return
        }

        let batchSummary = applyImportedFileBatch(importBatch)
        reportImportedFileBatchResult(batchSummary)
    }

    /// Opens a selected `.finalier` package. Only one project can be open, so a
    /// multi-selection opens the first package and reports the rest as ignored.
    func applyImportedFinalierProjects(_ projectURLs: [URL]) {
        guard let first = projectURLs.first else { return }
        let didAccess = first.startAccessingSecurityScopedResource()
        defer { if didAccess { first.stopAccessingSecurityScopedResource() } }
        if !loadFinalierProject(from: first) {
            projectImportErrorMessage = statusMessage
        }
    }

    /// `applyImportedFinalierProjects` for a projects-only selection: the first
    /// package opens off the main actor with its security scope held until the
    /// open finished or was replaced.
    func applyImportedFinalierProjectOffMain(_ projectURL: URL) {
        let didAccess = projectURL.startAccessingSecurityScopedResource()
        loadFinalierProjectOffMain(from: projectURL, source: "finalier_file_import") { [weak self] outcome in
            if didAccess { projectURL.stopAccessingSecurityScopedResource() }
            if outcome == .failed, let self {
                self.projectImportErrorMessage = self.statusMessage
            }
        }
    }

    /// Imports third-party Final Cut Pro `.fcpxml` files as a NEW project.
    func applyImportedFCPXMLProjects(_ fcpxmlURLs: [URL]) {
        guard !fcpxmlURLs.isEmpty else { return }
        fcpxmlURLs.forEach { loadFCPXMLProject(from: $0) }
    }

    /// Opens a LumaFusion archive/package as a Taption editing session. The
    /// importer never mutates the selected source project.
    func applyImportedLumaFusionProjects(_ projectURLs: [URL]) {
        guard !projectURLs.isEmpty else { return }
        projectURLs.forEach { loadLumaFusionProject(from: $0) }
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
        let finalierURLs: [URL]
        let fcpxmlURLs: [URL]
        let lumaProjectURLs: [URL]
        let videos: [URL]
        let srts: [URL]
        let textDocuments: [URL]
        let pairedVideoSubtitles: [ImportedVideoSubtitlePair]
        let standaloneVideos: [URL]
        let standaloneSubtitles: [URL]

        var videoCount: Int { videos.count }
        var textCount: Int { textDocuments.count }
        var projectCount: Int { finalierURLs.count + fcpxmlURLs.count + lumaProjectURLs.count }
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
        let finalierURLs = urls.filter(PairedFileResolver.isFinalierPackageFile)
        let fcpxmlURLs = urls.filter(PairedFileResolver.isFCPXMLFile)
        let lumaProjectURLs = urls.filter {
            ["lfarchive", "lfpackage"].contains($0.pathExtension.lowercased())
        }
        let remainingURLs = urls.filter {
            !PairedFileResolver.isFCPXMLFile($0)
                && !PairedFileResolver.isFinalierPackageFile($0)
                && !lumaProjectURLs.contains($0)
        }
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
            finalierURLs: finalierURLs,
            fcpxmlURLs: fcpxmlURLs,
            lumaProjectURLs: lumaProjectURLs,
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
        if importBatch.videoCount > 1 {
            loadVideosAsNLEMulticlip(from: importBatch.videos)
            let loadedSrtCount = importBatch.srts.reduce(into: 0) { count, srt in
                if loadSrt(from: srt, allowCompanionFolderFallback: false) {
                    count += 1
                }
            }
            importBatch.textDocuments.forEach { loadTextDocument(from: $0) }

            return ImportedFileBatchSummary(
                importBatch: importBatch,
                loadedPairCount: 0,
                loadedSrtCount: loadedSrtCount,
                pendingCompanionSubtitleFilename: nil
            )
        }

        let loadedPairCount = importBatch.pairedVideoSubtitles.reduce(into: 0) { count, pair in
            if loadPairedVideoAndSubtitle(videoURL: pair.videoURL, subtitleURL: pair.subtitleURL) {
                count += 1
            }
        }
        if importBatch.standaloneVideos.count > 1 {
            loadVideosAsNLEMulticlip(from: importBatch.standaloneVideos)
        } else {
            importBatch.standaloneVideos.forEach { loadVideo(from: $0) }
        }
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
}
