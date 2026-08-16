import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    /// Opens a LumaFusion project through the same frame-based installation
    /// tail as native/FCPXML projects. A package can restore its bundled video;
    /// a plain archive without an accessible media path still restores clips and
    /// subtitles and reports the missing-media state instead of inventing data.
    @discardableResult
    func loadLumaFusionProject(from url: URL) -> Bool {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let project = try LumaFusionProjectImport.load(from: url)
            guard !project.clips.isEmpty else {
                statusMessage = AppUIStrings.projectImportUnsupportedMessage
                logAutomation(
                    "lumafusion_project_load_failed",
                    fields: [
                        "filename": .string(AutomationLogger.pathTail(url)),
                        "reason": .string("empty_video_timeline"),
                        "status": .string("unsupported")
                    ]
                )
                return false
            }
            flushAutosaveBackupIfNeeded(
                reason: SubtitleAutosaveTrigger.importReplace.rawValue
            )
            applyOpenedFCPXMLProject(
                FCPXMLProjectOpenPlan(
                    url: url,
                    fps: project.fps,
                    clips: project.clips,
                    importedSubtitles: project.subtitles,
                    clipTransitions: [],
                    unsupportedTransitionLocations: [],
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
            return true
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
            return false
        }
    }
}
