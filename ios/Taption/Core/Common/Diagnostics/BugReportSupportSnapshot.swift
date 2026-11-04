import Foundation

/// Count-and-hash facts the external problem report adds to its event codes.
/// Holds no project title, path, media, subtitle text or voice reference, so
/// every value here is safe to print without passing through the sanitizer.
struct BugReportSupportSnapshot: Equatable, Sendable {
    struct InstalledModel: Equatable, Sendable {
        let id: String
        let version: String
    }

    struct OpenProject: Equatable, Sendable {
        let identityToken: String
        let subtitleCount: Int
        let clipCount: Int
        let sourceFPS: Double
        let totalFrames: Int
        let pixelWidth: Int
        let pixelHeight: Int
    }

    var thermalState: String = "unavailable"
    var isLowPowerModeEnabled: Bool = false
    var installedModels: [InstalledModel] = []
    var openProject: OpenProject?

    var reportLines: [String] {
        var lines = [
            "thermal_state=\(thermalState)",
            "low_power_mode=\(isLowPowerModeEnabled)",
            "installed_model_count=\(installedModels.count)"
        ]
        lines += installedModels
            .sorted { $0.id < $1.id }
            .map { "installed_model=\($0.id) version=\($0.version)" }
        guard let openProject else {
            lines.append("open_project=none")
            return lines
        }
        lines += [
            "open_project=\(openProject.identityToken)",
            "project_subtitle_count=\(openProject.subtitleCount)",
            "project_clip_count=\(openProject.clipCount)",
            "project_source_fps=\(openProject.sourceFPS)",
            "project_total_frames=\(openProject.totalFrames)",
            "project_pixel_size=\(openProject.pixelWidth)x\(openProject.pixelHeight)"
        ]
        return lines
    }

    static func thermalStateCode(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }
}

extension ContentViewModel {
    /// Reads current values only; opening Settings or the consent popup does not
    /// call this, so nothing is collected before the user asks for a report.
    var bugReportSupportSnapshot: BugReportSupportSnapshot {
        let processInfo = ProcessInfo.processInfo
        let menuState = whisperRecognitionMenuState
        let models = menuState.installedModelIDs.map { modelID in
            BugReportSupportSnapshot.InstalledModel(
                id: modelID.rawValue,
                version: menuState.modelInstallInfosByID[modelID]?.installedVersion ?? "unavailable"
            )
        }
        var project: BugReportSupportSnapshot.OpenProject?
        if let projectURL = loadedAISSProjectURL {
            project = BugReportSupportSnapshot.OpenProject(
                identityToken: DiagnosticsUserContentMask.token(projectURL.lastPathComponent),
                subtitleCount: subtitles.count,
                clipCount: nleTimelineClips.count,
                sourceFPS: videoState.normalizedFPS,
                totalFrames: videoState.totalFrames,
                pixelWidth: Int(videoState.resolution.width),
                pixelHeight: Int(videoState.resolution.height)
            )
        }
        return BugReportSupportSnapshot(
            thermalState: BugReportSupportSnapshot.thermalStateCode(processInfo.thermalState),
            isLowPowerModeEnabled: processInfo.isLowPowerModeEnabled,
            installedModels: models,
            openProject: project
        )
    }
}
