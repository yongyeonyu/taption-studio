import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct LocalAISSProjectStoreTests {
    @Test func savesManagedProjectInProjectDirectoryAndReloadsFinalTrack() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-store-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let speechRegionCache = AISSProjectWaveformSpeechRegionCache(
            schema: AISSProjectWaveformSpeechRegionCache.schema,
            ranges: [
                WaveformSpeechRange(start: 0.25, end: 0.95),
                WaveformSpeechRange(start: 1.20, end: 1.80)
            ],
            duration: 2.4,
            fps: 30,
            detectorLabel: "WebRTC VAD (BSD)",
            detectorSource: "webrtc_vad_bsd"
        )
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
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: "C44AF739-127D-572D-AD83-417C7E879045/L0/001",
                selectedPhotoLibraryVideoDisplayName: "Camera Roll Clip.mov",
                existingProjectURL: nil,
                waveformSpeechRegionCache: speechRegionCache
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
        #expect(document.editorState.waveformSpeechRegions?.ranges == speechRegionCache.ranges)
        #expect(document.editorState.waveformSpeechRegions?.detectorSource == "webrtc_vad_bsd")
        #expect(document.editableFinalTrack?.path == "Camera Roll Clip.assets/subtitles/final.srt")

        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)
        #expect(loaded.trackURL.standardizedFileURL.path == result.finalSRTURL.standardizedFileURL.path)
        #expect(loaded.mappedFields.photoLibraryVideoIdentifier == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
        #expect(loaded.mappedFields.waveformSpeechRegionCache?.ranges == speechRegionCache.ranges)
        #expect(loaded.subtitles.map(\.text) == ["First managed line", "Second managed line"])
    }

    @Test func deletesOnlyManagedProjectManifestAndAssetsFolder() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let result = try store.save(
            LocalAISSProjectSaveRequest(
                projectName: "Delete Me",
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Delete")],
                referenceTracks: [],
                speakerColorMode: .plain,
                styleSettings: .desktopDefault,
                videoState: .empty,
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: "PHOTO-ID",
                selectedPhotoLibraryVideoDisplayName: "Photo.mov",
                existingProjectURL: nil
            )
        )
        let assetsURL = result.projectURL
            .deletingLastPathComponent()
            .appendingPathComponent("Delete Me.assets", isDirectory: true)

        #expect(FileManager.default.fileExists(atPath: result.projectURL.path))
        #expect(FileManager.default.fileExists(atPath: assetsURL.path))

        try store.deleteProject(at: result.projectURL)

        #expect(!FileManager.default.fileExists(atPath: result.projectURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(store.projectFiles().isEmpty)
    }

    @Test func rejectsDeletingOutsideManagedProjectFolder() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-guard-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        let externalDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-external-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: externalDirectory)
        }
        try FileManager.default.createDirectory(at: externalDirectory, withIntermediateDirectories: true)
        let externalURL = externalDirectory.appendingPathComponent("External.aissproj")
        try "{}".write(to: externalURL, atomically: true, encoding: .utf8)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)

        #expect(throws: LocalAISSProjectStoreError.unmanagedProjectURL) {
            try store.deleteProject(at: externalURL)
        }
        #expect(FileManager.default.fileExists(atPath: externalURL.path))
    }

    @Test func rejectsDeletingProjectDirectoryItselfOrNestedProjectFiles() throws {
        let projectDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-scope-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("project", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectDirectory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: projectDirectory, withIntermediateDirectories: true)
        let nestedDirectory = projectDirectory.appendingPathComponent("Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDirectory, withIntermediateDirectories: true)
        let nestedURL = nestedDirectory.appendingPathComponent("Nested.aissproj")
        try "{}".write(to: nestedURL, atomically: true, encoding: .utf8)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)

        #expect(throws: LocalAISSProjectStoreError.unmanagedProjectURL) {
            try store.deleteProject(at: projectDirectory)
        }
        #expect(throws: LocalAISSProjectStoreError.unmanagedProjectURL) {
            try store.deleteProject(at: nestedURL)
        }
        #expect(FileManager.default.fileExists(atPath: projectDirectory.path))
        #expect(FileManager.default.fileExists(atPath: nestedURL.path))
    }
}
