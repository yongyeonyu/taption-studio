import CoreGraphics
import Foundation

struct LocalAISSProjectSaveRequest {
    let projectName: String
    let subtitles: [SubtitleSegment]
    let referenceTracks: [AISSProjectReferenceTrackSnapshot]
    let speakerColorMode: SRTSpeakerColorMode
    let styleSettings: SubtitleStyleSettings
    let videoState: VideoPresentationState
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let selectedVideoURL: URL?
    let selectedPhotoLibraryVideoIdentifier: String?
    let selectedPhotoLibraryVideoDisplayName: String?
    let existingProjectURL: URL?
    let nleTimelineClips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double?
    let cutBoundaries: [AISSProjectCutBoundary]
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    let markers: [AISSProjectMarker]

    init(
        projectName: String,
        subtitles: [SubtitleSegment],
        referenceTracks: [AISSProjectReferenceTrackSnapshot],
        speakerColorMode: SRTSpeakerColorMode,
        styleSettings: SubtitleStyleSettings,
        videoState: VideoPresentationState,
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        selectedVideoURL: URL?,
        selectedPhotoLibraryVideoIdentifier: String?,
        selectedPhotoLibraryVideoDisplayName: String?,
        existingProjectURL: URL?,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        selectedNLEClipID: String? = nil,
        nleTimelinePrimaryFPS: Double? = nil,
        cutBoundaries: [AISSProjectCutBoundary] = [],
        markers: [AISSProjectMarker] = []
    ) {
        self.projectName = projectName
        self.subtitles = subtitles
        self.referenceTracks = referenceTracks
        self.speakerColorMode = speakerColorMode
        self.styleSettings = styleSettings
        self.videoState = videoState
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.selectedVideoURL = selectedVideoURL
        self.selectedPhotoLibraryVideoIdentifier = selectedPhotoLibraryVideoIdentifier
        self.selectedPhotoLibraryVideoDisplayName = selectedPhotoLibraryVideoDisplayName
        self.existingProjectURL = existingProjectURL
        self.nleTimelineClips = nleTimelineClips
        self.selectedNLEClipID = selectedNLEClipID
        self.nleTimelinePrimaryFPS = nleTimelinePrimaryFPS
        self.cutBoundaries = cutBoundaries
        self.markers = markers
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

    /// FCPXML is the sole managed project format. Legacy `.aissproj` files are
    /// intentionally neither listed nor opened.
    static let managedProjectExtensions: Set<String> = ["fcpxml"]

    func isManagedProjectURL(_ url: URL?) -> Bool {
        guard let url else { return false }
        let projectPath = projectDirectoryURL.standardizedFileURL.path
        let candidatePath = url.standardizedFileURL.path
        return candidatePath == projectPath || candidatePath.hasPrefix(projectPath + "/")
    }

    /// One-time migration of every legacy loose project (`<name>.fcpxml` +
    /// sibling `<name>.assets/` directly in the managed directory) into a
    /// `<name>.taptionproj` document package. Idempotent and safe to call on every
    /// browser open; returns the moves performed so the caller can remap Recent-list
    /// entries that referenced the pre-migration `.fcpxml` path.
    @discardableResult
    func migrateLooseProjectsToPackages() -> [TaptionProjectPackage.Migration] {
        TaptionProjectPackage.migrateLooseProjects(
            in: projectDirectoryURL,
            fileManager: fileManager
        )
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
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey])
            // A `.taptionproj` document package is listed by its inner `.fcpxml`
            // spine (the project's identity), tagged with the package's own
            // modification date so the browser ordering matches the wrapper.
            if TaptionProjectPackage.isPackageURL(url) {
                guard let innerURL = TaptionProjectPackage.innerFCPXMLURL(
                    forPackage: url,
                    fileManager: fileManager
                ) else {
                    return nil
                }
                // Order by the inner `.fcpxml`'s modification date: the writer
                // atomically rewrites the spine on every save, whereas the package
                // directory's own mtime may not change when only files inside it do.
                let innerModifiedAt = (try? innerURL.resourceValues(
                    forKeys: [.contentModificationDateKey]
                ))?.contentModificationDate
                return LocalAISSProjectFile(
                    url: innerURL,
                    modifiedAt: innerModifiedAt
                        ?? values?.contentModificationDate
                        ?? .distantPast
                )
            }
            // Legacy loose `<name>.fcpxml` (pre-migration) stays listable.
            guard Self.managedProjectExtensions.contains(url.pathExtension.lowercased()) else { return nil }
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

    @discardableResult
    func deleteProject(at url: URL) throws -> Bool {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL) else { return false }

        // A `.taptionproj` package (passed directly, or resolved from the inner
        // `.fcpxml`) is deleted whole — one atomic removal of the wrapper, matching
        // the single-file treatment Files gives it.
        if TaptionProjectPackage.isPackageURL(projectURL) {
            return try deletePackage(at: projectURL)
        }
        if let packageURL = TaptionProjectPackage.enclosingPackageURL(forInnerFCPXML: projectURL) {
            return try deletePackage(at: packageURL)
        }

        switch projectURL.pathExtension.lowercased() {
        case "fcpxml":
            return try deleteFCPXMLProject(at: projectURL)
        default:
            return false
        }
    }

    private func deletePackage(at packageURL: URL) throws -> Bool {
        guard fileManager.fileExists(atPath: packageURL.path) else { return false }
        try fileManager.removeItem(at: packageURL)
        return true
    }

    /// Removes a legacy loose `.fcpxml` and its sibling `<name>.assets` tree.
    private func deleteFCPXMLProject(at projectURL: URL) throws -> Bool {
        var removed = false
        if fileManager.fileExists(atPath: projectURL.path) {
            try fileManager.removeItem(at: projectURL)
            removed = true
        }

        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        if fileManager.fileExists(atPath: assetsURL.path) {
            try fileManager.removeItem(at: assetsURL)
            removed = true
        }

        return removed
    }

    /// Owner V1: renames a managed project on disk. Moves `<old>.fcpxml` and its
    /// `<old>.assets` tree to the requested name and rewrites the manifest's
    /// asset-directory references (both the bare `base_dir` and the `path`
    /// prefixes) so the reader — which resolves asset paths relative to the
    /// project file — still finds them. Returns the new project URL, or `nil` if
    /// the URL is not a managed `.fcpxml`. A no-op when the name is unchanged.
    @discardableResult
    func renameProject(at url: URL, to newName: String) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL),
              projectURL.pathExtension.lowercased() == "fcpxml",
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let requestedStem = safeFilenameStem(normalizedProjectName(newName))
        guard requestedStem != oldStem else { return projectURL }
        let newStem = uniqueProjectStem(preferred: requestedStem)
        let destinationURL = projectDirectoryURL
            .appendingPathComponent("\(newStem).fcpxml")
            .standardizedFileURL

        let rewrittenData = try rewrittenManifestData(
            at: projectURL,
            fromAssetStem: oldStem,
            toAssetStem: newStem
        )
        let oldAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let newAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: destinationURL)
        if fileManager.fileExists(atPath: oldAssets.path) {
            try fileManager.moveItem(at: oldAssets, to: newAssets)
        }
        try rewrittenData.write(to: destinationURL, options: .atomic)
        try fileManager.removeItem(at: projectURL)
        return destinationURL
    }

    /// Owner V1: duplicates a managed project into a new `<name> copy` file with
    /// its own copied `.assets` tree, rewriting the manifest asset references to
    /// the new directory. Returns the duplicate's URL, or `nil` if the URL is
    /// not a managed `.fcpxml`.
    @discardableResult
    func duplicateProject(at url: URL) throws -> URL? {
        let projectURL = url.standardizedFileURL
        guard isManagedProjectURL(projectURL),
              projectURL.pathExtension.lowercased() == "fcpxml",
              fileManager.fileExists(atPath: projectURL.path) else {
            return nil
        }
        let oldStem = projectURL.deletingPathExtension().lastPathComponent
        let newStem = uniqueProjectStem(preferred: safeFilenameStem("\(oldStem) copy"))
        let destinationURL = projectDirectoryURL
            .appendingPathComponent("\(newStem).fcpxml")
            .standardizedFileURL

        let rewrittenData = try rewrittenManifestData(
            at: projectURL,
            fromAssetStem: oldStem,
            toAssetStem: newStem
        )
        let oldAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let newAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: destinationURL)
        if fileManager.fileExists(atPath: oldAssets.path) {
            try fileManager.copyItem(at: oldAssets, to: newAssets)
        }
        try rewrittenData.write(to: destinationURL, options: .atomic)
        return destinationURL
    }

    /// Reads the project manifest and rewrites every asset-directory reference
    /// from `<fromAssetStem>.assets` to `<toAssetStem>.assets`.
    private func rewrittenManifestData(
        at projectURL: URL,
        fromAssetStem: String,
        toAssetStem: String
    ) throws -> Data {
        let data = try Data(contentsOf: projectURL)
        let json = try JSONSerialization.jsonObject(with: data)
        let rewritten = Self.rewritingAssetDirectory(
            in: json,
            from: "\(fromAssetStem).assets",
            to: "\(toAssetStem).assets"
        )
        return try JSONSerialization.data(
            withJSONObject: rewritten,
            options: [.prettyPrinted, .sortedKeys]
        )
    }

    /// Recursively rewrites strings that name the asset directory: an exact
    /// `base_dir` match or a `"<old>.assets/…"` path prefix. Media paths outside
    /// the asset tree (absolute / `ph://`) are left untouched.
    private static func rewritingAssetDirectory(in json: Any, from oldBase: String, to newBase: String) -> Any {
        if let dict = json as? [String: Any] {
            return dict.mapValues { rewritingAssetDirectory(in: $0, from: oldBase, to: newBase) }
        }
        if let array = json as? [Any] {
            return array.map { rewritingAssetDirectory(in: $0, from: oldBase, to: newBase) }
        }
        if let string = json as? String {
            if string == oldBase { return newBase }
            if string.hasPrefix(oldBase + "/") { return newBase + string.dropFirst(oldBase.count) }
            return string
        }
        return json
    }

    /// A project-directory filename stem that does not collide with an existing
    /// `.fcpxml` or `.assets` sibling, suffixing `_1`, `_2`, … as needed.
    private func uniqueProjectStem(preferred: String) -> String {
        var candidate = preferred
        var suffix = 1
        while stemIsTaken(candidate) {
            candidate = "\(preferred)_\(suffix)"
            suffix += 1
        }
        return candidate
    }

    private func stemIsTaken(_ stem: String) -> Bool {
        let projectFile = projectDirectoryURL.appendingPathComponent("\(stem).fcpxml")
        let assetsDir = projectDirectoryURL.appendingPathComponent("\(stem).assets")
        return fileManager.fileExists(atPath: projectFile.path)
            || fileManager.fileExists(atPath: assetsDir.path)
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
        return projectDirectoryURL.appendingPathComponent("\(baseName).aissproj").standardizedFileURL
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
        let fps = FrameClockSync.normalizeFPS(request.nleTimelinePrimaryFPS ?? request.videoState.fps)
        let nleClips = request.nleTimelineClips.filter { $0.kind == .video || $0.timelineTrackType == "video" }
        let hasNLETimeline = !nleClips.isEmpty
        let subtitleDuration = request.subtitles.map(\.end).max() ?? 0
        let nleTimelineEndFrame = nleClips.map(\.timelineEndFrame).max() ?? 0
        let baseDuration = max(request.videoState.durationFrameTime, subtitleDuration)
        let totalFrames = max(
            request.videoState.totalFrames,
            nleTimelineEndFrame,
            FrameClockSync.frameCount(duration: baseDuration, fps: fps)
        )
        let duration = max(baseDuration, FrameClockSync.time(for: totalFrames, fps: fps))
        let width = max(0, Int(request.videoState.resolution.width.rounded()))
        let height = max(0, Int(request.videoState.resolution.height.rounded()))
        let media = mediaDescriptor(for: request)
        let primaryClipPath = nleClips.first.map(sourcePath) ?? media.path
        let primaryDisplayName = nonEmpty(nleClips.first?.displayName) ?? media.displayName
        let mode = hasNLETimeline ? "multiclip" : "single"
        let cutBoundaryPayload = cutBoundaryPayload(
            for: request.cutBoundaries,
            fps: fps,
            totalFrames: totalFrames
        )
        let analysis: [String: Any] = [
            "cut_boundary_schema": "cut_boundary.v1",
            "cut_boundaries": cutBoundaryPayload.confirmed,
            "cut_boundary_provisional_schema": "cut_boundary.provisional.v1",
            "cut_boundary_provisional_boundaries": cutBoundaryPayload.provisional,
            "marker_schema": "marker.v1",
            "markers": markerPayload(for: request.markers, fps: fps, totalFrames: totalFrames)
        ]
        let mediaFiles = hasNLETimeline
            ? orderedUnique(nleClips.map(sourcePath).filter { !$0.isEmpty })
            : (media.path.isEmpty ? [] : [media.path])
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

        return [
            "app": "taption",
            "version": "1",
            "phase": "mobile",
            "project_name": projectName,
            "storage_schema": "external_srt",
            "mode": mode,
            "analysis": analysis,
            "video": [
                "primary_path": primaryClipPath,
                "media_source": hasNLETimeline ? mediaSource(for: primaryClipPath) : media.source,
                "photo_library_identifier": media.photoLibraryIdentifier,
                "display_name": primaryDisplayName,
                "media_kind": "video",
                "duration_sec": duration,
                "primary_fps": fps,
                "frame_duration": 1 / fps,
                "total_frames": totalFrames,
                "width": width,
                "height": height,
                "resolution": width > 0 && height > 0 ? "\(width)x\(height)" : "",
                "clip_count": hasNLETimeline ? nleClips.count : (media.path.isEmpty ? 0 : 1)
            ],
            "timeline": [
                "total_duration": duration,
                "timebase": [
                    "unit": "frame",
                    "primary_fps": fps,
                    "total_frames": totalFrames
                ],
                "tracks": hasNLETimeline
                    ? timelineTracks(for: nleClips)
                    : fallbackTimelineTracks(
                        mediaPath: media.path,
                        duration: duration,
                        totalFrames: totalFrames,
                        fps: fps,
                        width: width,
                        height: height
                    )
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
                "mode": mode,
                "media_files": mediaFiles,
                "multiclip": [
                    "selected_clip_id": request.selectedNLEClipID ?? "",
                    "clip_count": hasNLETimeline ? nleClips.count : 0,
                    "primary_fps": fps
                ],
                "video_canvas": request.videoCanvasDisplaySettings.projectManifestDictionary,
                "analysis": analysis,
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
                "workspace": [
                    "last_playhead": request.videoState.currentFrameTime
                ]
            ]
        ]
    }

    private func cutBoundaryPayload(
        for boundaries: [AISSProjectCutBoundary],
        fps: Double,
        totalFrames: Int
    ) -> (confirmed: [[String: Any]], provisional: [[String: Any]]) {
        var confirmed: [[String: Any]] = []
        var provisional: [[String: Any]] = []
        let resolvedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(1, totalFrames)
        for boundary in boundaries.sorted(by: cutBoundarySort) {
            let frame = FrameClockSync.clampedFrame(boundary.frame, totalFrames: resolvedTotalFrames)
            guard frame > 0, frame < resolvedTotalFrames else { continue }
            let row = cutBoundaryRow(
                boundary,
                frame: frame,
                fps: resolvedFPS
            )
            switch boundary.kind {
            case .exact:
                confirmed.append(row)
            case .detected:
                provisional.append(row)
            }
        }
        return (confirmed, provisional)
    }

    private func cutBoundaryRow(
        _ boundary: AISSProjectCutBoundary,
        frame: Int,
        fps: Double
    ) -> [String: Any] {
        let resolvedFPS = FrameClockSync.normalizeFPS(boundary.fps > 0 ? boundary.fps : fps)
        let time = boundary.time > 0
            ? boundary.time
            : FrameClockSync.time(for: frame, fps: resolvedFPS)
        return [
            "timeline_frame": frame,
            "frame": frame,
            "timeline_sec": time,
            "time": time,
            "timeline_frame_rate": resolvedFPS,
            "fps": resolvedFPS,
            "source": nonEmpty(boundary.source) ?? "taption",
            "detector": nonEmpty(boundary.detector) ?? "timeline-cut-boundary-store",
            "status": nonEmpty(boundary.status) ?? (boundary.kind == .exact ? "confirmed" : "provisional")
        ]
    }

    private func cutBoundarySort(_ lhs: AISSProjectCutBoundary, _ rhs: AISSProjectCutBoundary) -> Bool {
        if lhs.frame == rhs.frame {
            return lhs.kind.rawValue < rhs.kind.rawValue
        }
        return lhs.frame < rhs.frame
    }

    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    private func markerPayload(
        for markers: [AISSProjectMarker],
        fps: Double,
        totalFrames: Int
    ) -> [[String: Any]] {
        let resolvedFPS = FrameClockSync.normalizeFPS(fps)
        let resolvedTotalFrames = max(0, totalFrames)
        var seenFrames = Set<Int>()
        var rows: [[String: Any]] = []
        for marker in markers.sorted(by: { $0.frame < $1.frame }) {
            let frame = FrameClockSync.clampedFrame(marker.frame, totalFrames: resolvedTotalFrames)
            guard !seenFrames.contains(frame) else { continue }
            seenFrames.insert(frame)
            let markerFPS = FrameClockSync.normalizeFPS(marker.fps > 0 ? marker.fps : resolvedFPS)
            let time = marker.time > 0
                ? marker.time
                : FrameClockSync.time(for: frame, fps: markerFPS)
            rows.append([
                "id": nonEmpty(marker.id) ?? "marker-\(frame)",
                "frame": frame,
                "timeline_frame": frame,
                "time": time,
                "timeline_sec": time,
                "fps": markerFPS,
                "frame_rate": markerFPS,
                "label": marker.label,
                "color": nonEmpty(marker.color) ?? AISSProjectMarker.defaultColor
            ])
        }
        return rows
    }

    private func fallbackTimelineTracks(
        mediaPath: String,
        duration: TimeInterval,
        totalFrames: Int,
        fps: Double,
        width: Int,
        height: Int
    ) -> [[String: Any]] {
        guard !mediaPath.isEmpty else { return [] }
        return [[
            "id": "primary_video",
            "type": "video",
            "order": 0,
            "clips": [[
                "id": "clip_1",
                "order": 0,
                "type": "video",
                "source_path": mediaPath,
                "timeline_start": 0,
                "timeline_end": duration,
                "timeline_start_frame": 0,
                "timeline_end_frame": totalFrames,
                "source_duration": duration,
                "source_start": 0,
                "source_end": duration,
                "source_start_frame": 0,
                "source_end_frame": totalFrames,
                "fps": fps,
                "width": width,
                "height": height,
                "source_frame_count": totalFrames,
                "source_media_frame_count": totalFrames,
                "source_media_duration": duration
            ]]
        ]]
    }

    private func timelineTracks(for clips: [AISSProjectMappedClip]) -> [[String: Any]] {
        let groups = Dictionary(grouping: clips) { clip in
            "\(clip.timelineTrackOrder)|\(clip.timelineTrackType)|\(clip.timelineTrackID)"
        }
        return groups.values
            .compactMap { group -> [String: Any]? in
                guard let first = group.first else { return nil }
                let orderedClips = group.sorted { lhs, rhs in
                    if lhs.order == rhs.order {
                        return lhs.timelineStartFrame < rhs.timelineStartFrame
                    }
                    return lhs.order < rhs.order
                }
                return [
                    "id": first.timelineTrackID,
                    "type": first.timelineTrackType,
                    "order": first.timelineTrackOrder,
                    "clips": orderedClips.map(timelineClip)
                ]
            }
            .sorted { lhs, rhs in
                let lhsOrder = lhs["order"] as? Int ?? 0
                let rhsOrder = rhs["order"] as? Int ?? 0
                if lhsOrder == rhsOrder {
                    return (lhs["id"] as? String ?? "") < (rhs["id"] as? String ?? "")
                }
                return lhsOrder < rhsOrder
            }
    }

    private func timelineClip(_ clip: AISSProjectMappedClip) -> [String: Any] {
        let size = clip.sourceSize ?? .zero
        let width = max(0, Int(size.width.rounded()))
        let height = max(0, Int(size.height.rounded()))
        return [
            "id": clip.id,
            "order": clip.order,
            "type": clip.kind.rawValue,
            "source_path": sourcePath(for: clip),
            "display_name": clip.displayName,
            "timeline_start": clip.timelineStart,
            "timeline_end": clip.timelineEnd,
            "timeline_start_frame": clip.timelineStartFrame,
            "timeline_end_frame": clip.timelineEndFrame,
            "source_duration": clip.sourceDuration,
            "source_start": clip.sourceStart,
            "source_end": clip.sourceEnd,
            "source_start_frame": clip.sourceStartFrame,
            "source_end_frame": clip.sourceEndFrame,
            "source_frame_count": clip.sourceFrameCount,
            "source_media_frame_count": clip.sourceMediaFrameCount,
            "source_media_duration": clip.sourceMediaDuration,
            "fps": FrameClockSync.normalizeFPS(clip.fps),
            "width": width,
            "height": height,
            "source_instance_id": clip.sourceInstanceID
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
            // DEX-184: encode the PHAsset id into the URL *path* (`ph:///…`,
            // empty authority) with `.alphanumerics`, never the authority/host,
            // so iOS host case-folding cannot corrupt the case-sensitive
            // uppercase UUID. Matches the per-clip encoder / decoder.
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
            let displayName = nonEmpty(request.selectedPhotoLibraryVideoDisplayName)
                ?? request.videoState.sourceName
            return ("ph:///\(encoded)", "photo_library", identifier, displayName)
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

    private func sourcePath(for clip: AISSProjectMappedClip) -> String {
        guard let sourceURL = clip.sourceURL else { return "" }
        if sourceURL.scheme?.lowercased() == "ph" {
            return sourceURL.absoluteString
        }
        return sourceURL.standardizedFileURL.path
    }

    private func mediaSource(for path: String) -> String {
        if path.lowercased().hasPrefix("ph://") {
            return "photo_library"
        }
        return path.isEmpty ? "" : "file"
    }

    private func orderedUnique(_ values: [String]) -> [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for value in values {
            guard !seen.contains(value) else { continue }
            seen.insert(value)
            ordered.append(value)
        }
        return ordered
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
