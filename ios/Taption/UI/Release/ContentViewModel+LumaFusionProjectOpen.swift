import Foundation

extension ContentViewModel {
    /// Opens a LumaFusion project through the same frame-based installation
    /// tail as native/FCPXML projects. A package can restore its bundled video;
    /// a plain archive without an accessible media path still restores clips and
    /// subtitles and reports the missing-media state instead of inventing data.
    func loadLumaFusionProject(from url: URL) {
        flushAutosaveBackupIfNeeded(reason: SubtitleAutosaveTrigger.importReplace.rawValue)
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let project = try LumaFusionProjectImport.load(from: url)
            applyOpenedFCPXMLProject(
                FCPXMLProjectOpenPlan(
                    url: url,
                    fps: project.fps,
                    clips: project.clips,
                    importedSubtitles: project.subtitles,
                    subtitleSource: "lumafusion_runtime_titles",
                    assetState: nil,
                    projectUserSettings: nil,
                    projectAssetStateWasReset: false,
                    persistsSourceProject: false,
                    isFastPath: false
                )
            )
            let mediaAttached = project.clips.contains { clip in
                guard let sourceURL = clip.sourceURL else { return false }
                return FileManager.default.fileExists(atPath: sourceURL.path)
            }
            if !mediaAttached {
                statusMessage = AppUIStrings.projectImportedWithoutMediaMessage(
                    url.deletingPathExtension().lastPathComponent
                )
            }
            logAutomation(
                "lumafusion_project_opened",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "clip_count": .int(project.clips.count),
                    "subtitle_count": .int(project.subtitles.count),
                    "media_attached": .bool(mediaAttached),
                    "status": .string("ok")
                ]
            )
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(url.lastPathComponent)
            logAutomation(
                "lumafusion_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "reason": .string(error.localizedDescription),
                    "status": .string("error")
                ]
            )
        }
    }
}
