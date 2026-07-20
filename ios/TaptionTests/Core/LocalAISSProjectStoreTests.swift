import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct LocalAISSProjectStoreTests {
    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savesManagedProjectInProjectDirectoryAndReloadsFinalTrack() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let result = try store.save(
            LocalAISSProjectSaveRequest(
                projectName: "Camera Roll Clip",
                subtitles: [
                    SubtitleSegment(index: 1, start: 0, end: 1.2, text: "First managed line"),
                    SubtitleSegment(index: 2, start: 1.2, end: 2.4, text: "Second managed line")
                ],
                referenceTracks: [],
                speakerColorMode: .plain,
                styleSettings: .desktopDefault,
                videoState: VideoPresentationState(
                    currentTime: 0.5,
                    duration: 2.4,
                    currentFrame: 15,
                    totalFrames: 72,
                    fps: 30,
                    resolution: CGSize(width: 1920, height: 1080),
                    sourceName: "Camera Roll Clip.mov"
                ),
                videoCanvasDisplaySettings: VideoCanvasDisplaySettings(
                    resolutionPreset: .fullHD1080,
                    aspectRatioPreset: .ratio9x16,
                    fitMethod: .fill,
                    linkedScale: 1.15,
                    positionX: 24,
                    positionY: -12
                ),
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: "C44AF739-127D-572D-AD83-417C7E879045/L0/001",
                selectedPhotoLibraryVideoDisplayName: "Camera Roll Clip.mov",
                existingProjectURL: nil
            )
        )

        #expect(result.projectURL.deletingLastPathComponent().standardizedFileURL.path == projectDirectory.standardizedFileURL.path)
        #expect(result.projectURL.lastPathComponent == "Camera Roll Clip.aissproj")
        #expect(result.finalSRTURL.path.hasSuffix("Camera Roll Clip.assets/subtitles/final.srt"))
        #expect(FileManager.default.fileExists(atPath: result.projectURL.path))
        #expect(FileManager.default.fileExists(atPath: result.finalSRTURL.path))
        #expect(store.projectFiles().map(\.url) == [result.projectURL.standardizedFileURL])

        let document = try AISSProjectReader.load(from: result.projectURL)
        #expect(document.video.mediaSource == "photo_library")
        #expect(document.video.photoLibraryIdentifier == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
        #expect(document.video.displayName == "Camera Roll Clip.mov")
        #expect(document.editorState.lastPlayhead == 0.5)
        #expect(document.editorState.videoCanvasDisplaySettings.resolutionPreset == .fullHD1080)
        #expect(document.editorState.videoCanvasDisplaySettings.aspectRatioPreset == .ratio9x16)
        #expect(document.editorState.videoCanvasDisplaySettings.fitMethod == .fill)
        #expect(document.editorState.videoCanvasDisplaySettings.linkedScale == 1.15)
        #expect(document.editorState.videoCanvasDisplaySettings.positionX == 24)
        #expect(document.editorState.videoCanvasDisplaySettings.positionY == -12)
        #expect(document.editableFinalTrack?.path == "Camera Roll Clip.assets/subtitles/final.srt")

        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)
        #expect(loaded.trackURL.standardizedFileURL.path == result.finalSRTURL.standardizedFileURL.path)
        #expect(loaded.mappedFields.photoLibraryVideoIdentifier == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.fitMethod == .fill)
        #expect(loaded.subtitles.map(\.text) == ["First managed line", "Second managed line"])
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savingSameProjectNameReusesOneProjectFile() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let first = try store.save(
            makeSaveRequest(
                projectName: "Repeated Name",
                text: "First version"
            )
        )
        let second = try store.save(
            makeSaveRequest(
                projectName: "Repeated Name",
                text: "Second version"
            )
        )

        #expect(first.projectURL == second.projectURL)
        #expect(second.projectURL.lastPathComponent == "Repeated Name.aissproj")
        #expect(store.projectFiles().map(\.url) == [second.projectURL.standardizedFileURL])

        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: second.projectURL)
        #expect(loaded.subtitles.map(\.text) == ["Second version"])
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func deleteProjectRemovesProjectFileAndAssetsDirectory() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let result = try store.save(
            makeSaveRequest(
                projectName: "Delete Local",
                text: "Delete me"
            )
        )
        let assetsURL = result.projectURL
            .deletingLastPathComponent()
            .appendingPathComponent("Delete Local.assets", isDirectory: true)

        #expect(try store.deleteProject(at: result.projectURL))
        #expect(!FileManager.default.fileExists(atPath: result.projectURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(store.projectFiles().isEmpty)
    }

    @Test func projectFilesListsOnlyNativeFCPXMLProjects() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let legacyURL = projectDirectory.appendingPathComponent("Legacy.aissproj")
        try "{}".write(to: legacyURL, atomically: true, encoding: .utf8)

        // A native FCPXML project + its assets tree.
        let projectFolder = projectDirectory.appendingPathComponent("Native", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: false)
        let fcpxmlURL = projectFolder.appendingPathComponent("Native.fcpxml")
        try "<fcpxml/>".write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
        try "{}".write(to: assetsURL.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)

        let listed = Set(store.projectFiles().map { $0.url.lastPathComponent })
        #expect(listed == ["Native.fcpxml"])
        #expect(!listed.contains("Legacy.aissproj"))
    }

    @Test func deleteProjectRemovesFCPXMLProjectAndCompanions() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let projectFolder = projectDirectory.appendingPathComponent("Native", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: false)
        let fcpxmlURL = projectFolder.appendingPathComponent("Native.fcpxml")
        try "x".write(to: fcpxmlURL, atomically: true, encoding: .utf8)
        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: fcpxmlURL)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
        let sidecarURL = assetsURL.appendingPathComponent("taption-project.json")
        let srtURL = assetsURL.appendingPathComponent("Native.srt")
        let manifestURL = assetsURL.appendingPathComponent("manifest.json")
        for url in [sidecarURL, srtURL, manifestURL] {
            try "x".write(to: url, atomically: true, encoding: .utf8)
        }

        #expect(try store.deleteProject(at: fcpxmlURL))
        #expect(!FileManager.default.fileExists(atPath: fcpxmlURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(!FileManager.default.fileExists(atPath: projectFolder.path))
        #expect(store.projectFiles().isEmpty)
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savesNLEMulticlipTimelineManifestWithSourceRanges() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let clips = [
            mappedNLEClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            mappedNLEClip(
                id: "clip_1_second_cut_120",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 120,
                sourceStartFrame: 24,
                sourceEndFrame: 54,
                sourceMediaFrameCount: 120,
                fps: 24
            )
        ]

        let result = try store.save(
            makeSaveRequest(
                projectName: "Multiclip Save",
                text: "Multiclip line",
                nleTimelineClips: clips,
                selectedNLEClipID: "clip_1_second_cut_120",
                nleTimelinePrimaryFPS: 30
            )
        )

        let document = try AISSProjectReader.load(from: result.projectURL)
        #expect(document.mode == "multiclip")
        #expect(document.video.clipCount == 2)
        #expect(document.editorState.mode == "multiclip")
        #expect(document.editorState.mediaFiles == ["/tmp/First.mov", "/tmp/Second.mov"])
        #expect(document.editorState.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(document.timeline.tracks.map(\.id) == ["video_track_0"])
        #expect(document.timeline.clips.map(\.id) == ["clip_0_first", "clip_1_second_cut_120"])
        #expect(document.timeline.clips.map(\.timelineStartFrame) == [0, 90])
        #expect(document.timeline.clips.map(\.timelineEndFrame) == [90, 120])
        #expect(document.timeline.clips.map(\.sourceStartFrame) == [0, 24])
        #expect(document.timeline.clips.map(\.sourceEndFrame) == [90, 54])
        #expect(document.timeline.clips.map(\.sourceMediaFrameCount) == [90, 120])

        let mapped = document.mappedFields()
        #expect(mapped.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(mapped.clips.map(\.sourceStartFrame) == [0, 24])
        #expect(mapped.clips.map(\.sourceEndFrame) == [90, 54])
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savesSplitPhotoLibraryMulticlipManifestWithPHClipSources() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let photoURL = try #require(URL(string: "ph://\(encodedIdentifier)"))
        let expectedPHPath = photoURL.absoluteString
        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let clips = [
            mappedNLEClip(
                id: "clip_0_photo",
                order: 0,
                sourceURL: photoURL,
                displayName: "Album Clip.mov",
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 60
            ),
            mappedNLEClip(
                id: "clip_1_photo",
                order: 1,
                sourceURL: photoURL,
                displayName: "Album Clip.mov",
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 30,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        ]

        let result = try store.save(
            makeSaveRequest(
                projectName: "Split Photo Project",
                text: "Split photo line",
                selectedPhotoLibraryVideoIdentifier: identifier,
                selectedPhotoLibraryVideoDisplayName: "Album Clip.mov",
                nleTimelineClips: clips,
                selectedNLEClipID: "clip_1_photo",
                nleTimelinePrimaryFPS: 30
            )
        )

        let document = try AISSProjectReader.load(from: result.projectURL)
        #expect(document.mode == "multiclip")
        #expect(document.video.mediaSource == "photo_library")
        #expect(document.video.photoLibraryIdentifier == identifier)
        #expect(document.video.primaryPath == expectedPHPath)
        #expect(document.video.displayName == "Album Clip.mov")
        #expect(document.editorState.mediaFiles == [expectedPHPath])
        #expect(document.editorState.selectedNLEClipID == "clip_1_photo")
        #expect(document.timeline.clips.map(\.id) == ["clip_0_photo", "clip_1_photo"])
        #expect(document.timeline.clips.map(\.sourcePath) == [expectedPHPath, expectedPHPath])

        let mapped = document.mappedFields()
        #expect(mapped.photoLibraryVideoIdentifier == identifier)
        #expect(mapped.mediaAsset?.url.scheme == "ph")
        #expect(mapped.mediaAsset?.url.absoluteString == expectedPHPath)
        #expect(mapped.selectedNLEClipID == "clip_1_photo")
        #expect(mapped.clips.compactMap { $0.sourceURL?.scheme } == ["ph", "ph"])
        #expect(mapped.clips.compactMap { $0.sourceURL?.absoluteString } == [expectedPHPath, expectedPHPath])
        #expect(mapped.clips.map(\.sourceStartFrame) == [0, 30])
        #expect(mapped.clips.map(\.sourceEndFrame) == [30, 60])
        #expect(mapped.clips.allSatisfy { clip in
            PhotoLibraryVideoPlaybackPipeline
                .candidateLocalIdentifiers(from: clip.sourceURL?.absoluteString)
                .contains(identifier)
        })
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savesCutBoundariesInManifestAnalysisPayload() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let result = try store.save(
            makeSaveRequest(
                projectName: "Cut Boundary Save",
                text: "Cut boundary line",
                cutBoundaries: [
                    AISSProjectCutBoundary(
                        frame: 12,
                        time: 0.4,
                        fps: 30,
                        kind: .exact,
                        source: "taption",
                        detector: "timeline-cut-boundary-store",
                        status: "confirmed"
                    ),
                    AISSProjectCutBoundary(
                        frame: 24,
                        time: 0.8,
                        fps: 30,
                        kind: .detected,
                        source: "taption",
                        detector: "manual-vad-provisional-detection",
                        status: "provisional"
                    )
                ]
            )
        )

        let document = try AISSProjectReader.load(from: result.projectURL)
        #expect(document.cutBoundaries.map(\.frame) == [12])
        #expect(document.cutBoundaries.map(\.kind) == [.exact])
        #expect(document.provisionalCutBoundaries.map(\.frame) == [24])
        #expect(document.provisionalCutBoundaries.map(\.kind) == [.detected])
        #expect(document.mappedFields().cutBoundaries.map(\.frame) == [12, 24])
    }

    @Test(.disabled("Legacy .aissproj project support was removed"))
    func savesTimelineMarkersInManifestAnalysisPayload() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let result = try store.save(
            makeSaveRequest(
                projectName: "Marker Save",
                text: "Marker line",
                markers: [
                    AISSProjectMarker(
                        id: "marker-late",
                        frame: 24,
                        time: 0.8,
                        fps: 30,
                        label: "Late",
                        color: "#00FF00"
                    ),
                    AISSProjectMarker(
                        id: "marker-early",
                        frame: 6,
                        time: 0.2,
                        fps: 30,
                        label: "Early",
                        color: ""
                    )
                ]
            )
        )

        let document = try AISSProjectReader.load(from: result.projectURL)
        #expect(document.markers.map(\.id) == ["marker-early", "marker-late"])
        #expect(document.markers.map(\.frame) == [6, 24])
        #expect(document.markers.map(\.label) == ["Early", "Late"])
        #expect(document.markers.map(\.color) == [AISSProjectMarker.defaultColor, "#00FF00"])
        let mapped = document.mappedFields()
        #expect(mapped.markers.map(\.id) == ["marker-early", "marker-late"])
        #expect(mapped.markers.map(\.frame) == [6, 24])
    }

    private func makeSaveRequest(
        projectName: String,
        text: String,
        selectedPhotoLibraryVideoIdentifier: String? = nil,
        selectedPhotoLibraryVideoDisplayName: String? = nil,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        selectedNLEClipID: String? = nil,
        nleTimelinePrimaryFPS: Double? = nil,
        cutBoundaries: [AISSProjectCutBoundary] = [],
        markers: [AISSProjectMarker] = []
    ) -> LocalAISSProjectSaveRequest {
        LocalAISSProjectSaveRequest(
            projectName: projectName,
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1.2, text: text)
            ],
            referenceTracks: [],
            speakerColorMode: .plain,
            styleSettings: .desktopDefault,
            videoState: VideoPresentationState(
                currentTime: 0,
                duration: 1.2,
                currentFrame: 0,
                totalFrames: 36,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                sourceName: "\(projectName).mov"
            ),
            selectedVideoURL: nil,
            selectedPhotoLibraryVideoIdentifier: selectedPhotoLibraryVideoIdentifier,
            selectedPhotoLibraryVideoDisplayName: selectedPhotoLibraryVideoDisplayName,
            existingProjectURL: nil,
            nleTimelineClips: nleTimelineClips,
            selectedNLEClipID: selectedNLEClipID,
            nleTimelinePrimaryFPS: nleTimelinePrimaryFPS,
            cutBoundaries: cutBoundaries,
            markers: markers
        )
    }

    private func mappedNLEClip(
        id: String,
        order: Int,
        sourcePath: String,
        startFrame: Int,
        endFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        sourceMediaFrameCount: Int,
        fps: Double = 30
    ) -> AISSProjectMappedClip {
        mappedNLEClip(
            id: id,
            order: order,
            sourceURL: URL(fileURLWithPath: sourcePath),
            displayName: URL(fileURLWithPath: sourcePath).lastPathComponent,
            startFrame: startFrame,
            endFrame: endFrame,
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            fps: fps
        )
    }

    private func mappedNLEClip(
        id: String,
        order: Int,
        sourceURL: URL,
        displayName: String,
        startFrame: Int,
        endFrame: Int,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        sourceMediaFrameCount: Int,
        fps: Double = 30
    ) -> AISSProjectMappedClip {
        let timelineFPS = 30.0
        let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
            timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceEndFrame,
            sourceMediaFrameCount: sourceMediaFrameCount,
            sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
            fps: fps,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }
}
