import CoreGraphics
import Foundation

struct LocalAISSProjectSaveRequest {
    let projectName: String
    let subtitles: [SubtitleSegment]
    let referenceTracks: [AISSProjectReferenceTrackSnapshot]
    let speakerColorMode: SRTSpeakerColorMode
    let styleSettings: SubtitleStyleSettings
    let videoState: VideoPresentationState
    let selectedVideoURL: URL?
    let selectedPhotoLibraryVideoIdentifier: String?
    let selectedPhotoLibraryVideoDisplayName: String?
    let existingProjectURL: URL?
    let lastEditedSegmentHint: AISSProjectLastEditedSegment?
    let waveformSpeechRegionCache: AISSProjectWaveformSpeechRegionCache?

    init(
        projectName: String,
        subtitles: [SubtitleSegment],
        referenceTracks: [AISSProjectReferenceTrackSnapshot],
        speakerColorMode: SRTSpeakerColorMode,
        styleSettings: SubtitleStyleSettings,
        videoState: VideoPresentationState,
        selectedVideoURL: URL?,
        selectedPhotoLibraryVideoIdentifier: String?,
        selectedPhotoLibraryVideoDisplayName: String?,
        existingProjectURL: URL?,
        lastEditedSegmentHint: AISSProjectLastEditedSegment? = nil,
        waveformSpeechRegionCache: AISSProjectWaveformSpeechRegionCache? = nil
    ) {
        self.projectName = projectName
        self.subtitles = subtitles
        self.referenceTracks = referenceTracks
        self.speakerColorMode = speakerColorMode
        self.styleSettings = styleSettings
        self.videoState = videoState
        self.selectedVideoURL = selectedVideoURL
        self.selectedPhotoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier
        self.selectedPhotoLibraryVideoDisplayName = selectedPhotoLibraryVideoDisplayName
        self.existingProjectURL = existingProjectURL
        self.lastEditedSegmentHint = lastEditedSegmentHint
        self.waveformSpeechRegionCache = waveformSpeechRegionCache
    }
}

struct LocalAISSProjectSaveResult: Equatable {
    let projectURL: URL
    let finalSRTURL: URL
    let projectName: String
    let subtitleCount: Int
    let referenceTrackCount: Int
}

struct LocalAISSProjectFile: Equatable, Sendable {
    let url: URL
    let modifiedAt: Date
}

enum LocalAISSProjectStoreError: LocalizedError, Equatable {
    case unmanagedProjectURL

    var errorDescription: String? {
        switch self {
        case .unmanagedProjectURL:
            return "Project is outside the managed project folder."
        }
    }
}

struct LocalAISSProjectStore {
    let projectDirectoryURL: URL
    private let fileManager: FileManager

    init(
        projectDirectoryURL: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.projectDirectoryURL = projectDirectoryURL ?? Self.defaultProjectDirectoryURL(fileManager: fileManager)
    }

    static func defaultProjectDirectoryURL(fileManager: FileManager = .default) -> URL {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent("project", isDirectory: true)
    }

    func isManagedProjectURL(_ url: URL?) -> Bool {
        guard let url else { return false }
        let projectPath = projectDirectoryURL.standardizedFileURL.path
        let candidatePath = url.standardizedFileURL.path
        return candidatePath.hasPrefix(projectPath + "/")
    }

    func projectFiles() -> [LocalAISSProjectFile] {
        guard let urls = try? fileManager.contentsOfDirectory(
            at: projectDirectoryURL,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.compactMap { url in
            guard url.pathExtension.lowercased() == "aissproj" else { return nil }
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            guard values?.isDirectory != true else { return nil }
            return LocalAISSProjectFile(
                url: url.standardizedFileURL,
                modifiedAt: values?.contentModificationDate ?? .distantPast
            )
        }
        .sorted { lhs, rhs in
            if lhs.modifiedAt == rhs.modifiedAt {
                return lhs.url.lastPathComponent < rhs.url.lastPathComponent
            }
            return lhs.modifiedAt > rhs.modifiedAt
        }
    }

    func deleteProject(at url: URL) throws {
        let projectURL = url.standardizedFileURL
        guard projectURL.pathExtension.lowercased() == "aissproj",
              projectURL.deletingLastPathComponent().standardizedFileURL.path == projectDirectoryURL.standardizedFileURL.path,
              isManagedProjectURL(projectURL) else {
            throw LocalAISSProjectStoreError.unmanagedProjectURL
        }

        let assetsURL = projectURL
            .deletingLastPathComponent()
            .appendingPathComponent(
                "\(projectURL.deletingPathExtension().lastPathComponent).assets",
                isDirectory: true
            )
        if fileManager.fileExists(atPath: projectURL.path) {
            try fileManager.removeItem(at: projectURL)
        }
        if fileManager.fileExists(atPath: assetsURL.path) {
            try fileManager.removeItem(at: assetsURL)
        }
    }

    func save(_ request: LocalAISSProjectSaveRequest) throws -> LocalAISSProjectSaveResult {
        try fileManager.createDirectory(at: projectDirectoryURL, withIntermediateDirectories: true)

        let projectName = normalizedProjectName(request.projectName)
        let projectURL = resolvedProjectURL(
            projectName: projectName,
            existingProjectURL: request.existingProjectURL
        )
        let assetDirectoryName = "\(projectURL.deletingPathExtension().lastPathComponent).assets"
        let subtitlesDirectory = projectURL
            .deletingLastPathComponent()
            .appendingPathComponent(assetDirectoryName, isDirectory: true)
            .appendingPathComponent("subtitles", isDirectory: true)
        try fileManager.createDirectory(at: subtitlesDirectory, withIntermediateDirectories: true)

        let finalSRTURL = subtitlesDirectory.appendingPathComponent("final.srt")
        let finalContent = SRTExport.contents(
            for: request.subtitles,
            speakerColorMode: request.speakerColorMode,
            styleSettings: request.styleSettings
        )
        try finalContent.write(to: finalSRTURL, atomically: true, encoding: .utf8)

        let finalRelativePath = "\(assetDirectoryName)/subtitles/final.srt"
        let referenceTracks = try writeReferenceTracks(
            request.referenceTracks,
            assetDirectoryName: assetDirectoryName,
            subtitlesDirectory: subtitlesDirectory
        )
        let manifest = projectManifest(
            request: request,
            projectName: projectName,
            assetDirectoryName: assetDirectoryName,
            finalRelativePath: finalRelativePath,
            referenceTracks: referenceTracks
        )
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: projectURL, options: .atomic)

        return LocalAISSProjectSaveResult(
            projectURL: projectURL,
            finalSRTURL: finalSRTURL,
            projectName: projectName,
            subtitleCount: request.subtitles.filter { !$0.isGap }.count,
            referenceTrackCount: referenceTracks.count
        )
    }

    private func resolvedProjectURL(projectName: String, existingProjectURL: URL?) -> URL {
        if isManagedProjectURL(existingProjectURL), let existingProjectURL {
            return existingProjectURL.standardizedFileURL
        }

        let baseName = safeFilenameStem(projectName)
        var candidate = projectDirectoryURL.appendingPathComponent("\(baseName).aissproj")
        var suffix = 1
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = projectDirectoryURL.appendingPathComponent("\(baseName)_\(String(format: "%02d", suffix)).aissproj")
            suffix += 1
        }
        return candidate.standardizedFileURL
    }

    private func writeReferenceTracks(
        _ tracks: [AISSProjectReferenceTrackSnapshot],
        assetDirectoryName: String,
        subtitlesDirectory: URL
    ) throws -> [[String: Any]] {
        var written: [[String: Any]] = []
        var usedNames = Set(["final"])
        for (index, snapshot) in tracks.enumerated() {
            guard let content = referenceTrackContent(snapshot) else { continue }
            let base = safeFilenameStem(snapshot.track.key.isEmpty ? "reference_\(index + 1)" : snapshot.track.key)
            let uniqueBase = uniqueName(base, usedNames: &usedNames)
            let filename = "\(uniqueBase).srt"
            let url = subtitlesDirectory.appendingPathComponent(filename)
            try content.write(to: url, atomically: true, encoding: .utf8)
            written.append([
                "key": uniqueBase,
                "path": "\(assetDirectoryName)/subtitles/\(filename)",
                "format": snapshot.track.format,
                "source": snapshot.source,
                "segment_count": snapshot.preservedSegmentCount,
                "signature": ""
            ])
        }
        return written
    }

    private func referenceTrackContent(_ snapshot: AISSProjectReferenceTrackSnapshot) -> String? {
        if let rawContent = snapshot.rawContent {
            return rawContent
        }
        guard let trackURL = snapshot.trackURL else { return nil }
        return try? String(contentsOf: trackURL, encoding: .utf8)
    }

    private func projectManifest(
        request: LocalAISSProjectSaveRequest,
        projectName: String,
        assetDirectoryName: String,
        finalRelativePath: String,
        referenceTracks: [[String: Any]]
    ) -> [String: Any] {
        let fps = FrameClockSync.normalizeFPS(request.videoState.fps)
        let subtitleDuration = request.subtitles.map(\.end).max() ?? 0
        let duration = max(request.videoState.durationFrameTime, subtitleDuration)
        let totalFrames = max(
            request.videoState.totalFrames,
            FrameClockSync.frameCount(duration: duration, fps: fps)
        )
        let width = max(0, Int(request.videoState.resolution.width.rounded()))
        let height = max(0, Int(request.videoState.resolution.height.rounded()))
        let media = mediaDescriptor(for: request)
        let finalTrack: [String: Any] = [
            "key": "final",
            "path": finalRelativePath,
            "format": "srt",
            "source": "FINAL",
            "segment_count": request.subtitles.filter { !$0.isGap }.count,
            "signature": ""
        ]
        var tracks: [String: Any] = ["final": finalTrack]
        for track in referenceTracks {
            guard let key = track["key"] as? String else { continue }
            tracks[key] = track
        }
        var workspace: [String: Any] = [
            "last_playhead": request.videoState.currentFrameTime
        ]
        if let lastEditedSegmentHint = request.lastEditedSegmentHint {
            workspace["last_edited_segment"] = lastEditedSegmentManifest(lastEditedSegmentHint)
        }
        if let waveformSpeechRegionCache = request.waveformSpeechRegionCache {
            workspace["waveform_speech_regions"] = waveformSpeechRegionManifest(waveformSpeechRegionCache)
        }

        return [
            "app": "taption",
            "version": "1",
            "phase": "mobile",
            "project_name": projectName,
            "storage_schema": "external_srt",
            "mode": "single",
            "video": [
                "primary_path": media.path,
                "media_source": media.source,
                "photo_library_identifier": media.photoLibraryIdentifier,
                "display_name": media.displayName,
                "media_kind": "video",
                "duration_sec": duration,
                "primary_fps": fps,
                "frame_duration": 1 / fps,
                "total_frames": totalFrames,
                "width": width,
                "height": height,
                "resolution": width > 0 && height > 0 ? "\(width)x\(height)" : "",
                "clip_count": media.path.isEmpty ? 0 : 1
            ],
            "timeline": [
                "total_duration": duration,
                "timebase": [
                    "unit": "frame",
                    "primary_fps": fps,
                    "total_frames": totalFrames
                ],
                "tracks": media.path.isEmpty ? [] : [[
                    "id": "primary_video",
                    "type": "video",
                    "clips": [[
                        "id": "clip_1",
                        "order": 0,
                        "type": "video",
                        "source_path": media.path,
                        "timeline_start": 0,
                        "timeline_end": duration,
                        "timeline_start_frame": 0,
                        "timeline_end_frame": totalFrames,
                        "source_duration": duration,
                        "fps": fps,
                        "width": width,
                        "height": height,
                        "source_frame_count": totalFrames
                    ]]
                ]]
            ],
            "subtitles": [
                "srt_path": finalRelativePath,
                "storage": "external_srt",
                "segment_count": request.subtitles.filter { !$0.isGap }.count,
                "segment_signature": "",
                "external_tracks": ["final": finalTrack]
            ],
            "asset_storage": [
                "mode": "external_srt",
                "base_dir": assetDirectoryName,
                "timebase": [
                    "unit": "frame",
                    "primary_fps": fps
                ],
                "tracks": tracks
            ],
            "editor_state": [
                "schema": "taption_local_project_v1",
                "mode": "single",
                "media_files": media.path.isEmpty ? [] : [media.path],
                "subtitles": [
                    "storage": "external_srt",
                    "srt_path": finalRelativePath,
                    "segment_count": request.subtitles.filter { !$0.isGap }.count
                ],
                "stt": [
                    "external_tracks": Dictionary<String, Any>(
                        uniqueKeysWithValues: referenceTracks.compactMap { track in
                            guard let key = track["key"] as? String else { return nil }
                            return (key, track)
                        }
                    )
                ],
                "workspace": workspace
            ]
        ]
    }

    private func lastEditedSegmentManifest(_ hint: AISSProjectLastEditedSegment) -> [String: Any] {
        var manifest: [String: Any] = [
            "segment_id": hint.segmentID,
            "text_hash": hint.textHash
        ]
        if let cueIndex = hint.cueIndex {
            manifest["cue_index"] = cueIndex
        }
        if let startFrame = hint.startFrame {
            manifest["start_frame"] = startFrame
        }
        if let endFrame = hint.endFrame {
            manifest["end_frame"] = endFrame
        }
        if let startTime = hint.startTime {
            manifest["start_time"] = startTime
        }
        if let endTime = hint.endTime {
            manifest["end_time"] = endTime
        }
        if let playheadFrame = hint.playheadFrame {
            manifest["playhead_frame"] = playheadFrame
        }
        return manifest
    }

    private func waveformSpeechRegionManifest(_ cache: AISSProjectWaveformSpeechRegionCache) -> [String: Any] {
        [
            "schema": cache.schema.isEmpty ? AISSProjectWaveformSpeechRegionCache.schema : cache.schema,
            "detector_label": cache.detectorLabel,
            "detector_source": cache.detectorSource,
            "duration_sec": max(0, cache.duration),
            "fps": FrameClockSync.normalizeFPS(cache.fps),
            "range_count": cache.ranges.count,
            "ranges": cache.ranges.map { range in
                [
                    "start": max(0, range.start),
                    "end": max(0, range.end)
                ]
            }
        ]
    }

    private func mediaDescriptor(for request: LocalAISSProjectSaveRequest) -> (
        path: String,
        source: String,
        photoLibraryIdentifier: String,
        displayName: String
    ) {
        if let identifier = request.selectedPhotoLibraryVideoIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !identifier.isEmpty {
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? identifier
            let displayName = nonEmpty(request.selectedPhotoLibraryVideoDisplayName)
                ?? request.videoState.sourceName
            return ("ph://\(encoded)", "photo_library", identifier, displayName)
        }
        if let selectedVideoURL = request.selectedVideoURL {
            return (
                selectedVideoURL.standardizedFileURL.path,
                "file",
                "",
                selectedVideoURL.lastPathComponent
            )
        }
        return ("", "", "", request.videoState.sourceName)
    }

    private func normalizedProjectName(_ name: String) -> String {
        nonEmpty(name) ?? "Untitled Project"
    }

    private func safeFilenameStem(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let sanitized = value
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return nonEmpty(sanitized) ?? "Untitled Project"
    }

    private func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private func uniqueName(_ base: String, usedNames: inout Set<String>) -> String {
        var candidate = base
        var suffix = 1
        while usedNames.contains(candidate) {
            candidate = "\(base)_\(suffix)"
            suffix += 1
        }
        usedNames.insert(candidate)
        return candidate
    }
}
