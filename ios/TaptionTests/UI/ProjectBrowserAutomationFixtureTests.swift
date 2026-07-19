import Foundation
import Testing
@testable import Taption

@Suite struct ProjectBrowserAutomationFixtureTests {
    @Test func denseFixtureCoversTheMediaWithoutOverlapOrOverflow() {
        let duration = 180.01
        let subtitles = ProjectBrowserAutomationFixture.makeDenseSubtitles(duration: duration)

        #expect(subtitles.count == ProjectBrowserAutomationFixture.subtitleCount)
        #expect(subtitles.first?.index == 1)
        #expect(subtitles.last?.index == ProjectBrowserAutomationFixture.subtitleCount)
        #expect(subtitles.first?.start == 0)
        #expect((subtitles.last?.end ?? 0) <= duration)
        #expect(subtitles.allSatisfy { !$0.isGap && $0.end > $0.start })
        for pair in zip(subtitles, subtitles.dropFirst()) {
            #expect(pair.0.end <= pair.1.start)
        }
    }

    @Test func denseFixtureUsesStableProjectOpenProvenance() {
        let subtitles = ProjectBrowserAutomationFixture.makeDenseSubtitles(duration: 10)
        #expect(ProjectBrowserAutomationFixture.projectName == "Taption Project Browser Timing Fixture")
        #expect(subtitles.allSatisfy { $0.source == "Project Browser Automation Fixture" })
        #expect(subtitles.first?.text == "Project browser timing subtitle 1")
        #expect(subtitles.last?.text == "Project browser timing subtitle 320")
        #expect((subtitles.last?.end ?? 0) > 10)
    }

    @Test func photosFixtureDiscoversUniqueIdentifiersFromEditSidecars() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try #"{"media":{"photo_library_identifier":"photo-a"}}"#.data(using: .utf8)!
            .write(to: root.appendingPathComponent("a.taption.json"))
        try #"{"media":{"photo_library_identifier":"photo-a"}}"#.data(using: .utf8)!
            .write(to: root.appendingPathComponent("duplicate.taption.json"))
        try #"{"media":{"photo_library_identifier":"photo-b"}}"#.data(using: .utf8)!
            .write(to: root.appendingPathComponent("b.taption.json"))
        try #"{"media":{"photo_library_identifier":""}}"#.data(using: .utf8)!
            .write(to: root.appendingPathComponent("empty.taption.json"))
        try Data("not-json".utf8).write(to: root.appendingPathComponent("invalid.taption.json"))
        try #"{"media":{"photo_library_identifier":"ignored"}}"#.data(using: .utf8)!
            .write(to: root.appendingPathComponent("ignored.json"))

        #expect(
            ProjectBrowserAutomationFixture.photoLibraryIdentifiers(in: root)
                == ["photo-a", "photo-b"]
        )
        #expect(ProjectBrowserAutomationFixture.photosProjectName.contains("Photos"))
    }

    @Test func readinessAcceptsFileOrPhotosMediaSources() {
        #expect(
            !ProjectBrowserAutomationFixture.hasReadyMediaSource(
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: nil
            )
        )
        #expect(
            ProjectBrowserAutomationFixture.hasReadyMediaSource(
                selectedVideoURL: URL(fileURLWithPath: "/tmp/video.mp4"),
                selectedPhotoLibraryVideoIdentifier: nil
            )
        )
        #expect(
            ProjectBrowserAutomationFixture.hasReadyMediaSource(
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: "photo-id"
            )
        )
    }

    @Test func projectBrowserDescriptorUsesLastEditedPlayheadFrameForPoster() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let projectURL = root.appendingPathComponent("Poster Project.fcpxml")
        let videoURL = root.appendingPathComponent("linked-video.mp4")
        try Data().write(to: projectURL)
        try Data().write(to: videoURL)

        let sidecarURL = TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL)
        try FileManager.default.createDirectory(
            at: sidecarURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let sidecar: [String: Any] = [
            "project_graph_clips": [
                ["sourceURL": videoURL.absoluteString]
            ],
            "edit_environment": [
                "editor": [
                    "last_playhead_frame": 12_345
                ]
            ]
        ]
        try JSONSerialization.data(withJSONObject: sidecar).write(to: sidecarURL)

        let descriptor = ProjectBrowserVideoPathResolver.resolveMediaDescriptor(
            forProjectAt: projectURL.path,
            modifiedAt: Date(timeIntervalSince1970: 1)
        )

        #expect(descriptor.videoPath == videoURL.standardizedFileURL.path)
        #expect(descriptor.photoLibraryIdentifier == nil)
        #expect(descriptor.posterFrame == 12_345)
    }

    @Test func projectBrowserDescriptorUsesPhotosAssetAtLastEditedPlayheadFrame() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let projectURL = root.appendingPathComponent("Photos Poster Project.fcpxml")
        try Data().write(to: projectURL)

        let sidecarURL = TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL)
        try FileManager.default.createDirectory(
            at: sidecarURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let identifier = "916B9458-0381-445F-8F8B-F0AF7D33DA80/L0/001"
        let sidecar: [String: Any] = [
            "project_graph_clips": [
                ["sourceURL": "ph:///916B9458%2D0381%2D445F%2D8F8B%2DF0AF7D33DA80%2FL0%2F001"]
            ],
            "edit_environment": [
                "editor": [
                    "last_playhead_frame": 13_312
                ],
                "media": [
                    "photo_library_identifier": identifier
                ]
            ]
        ]
        try JSONSerialization.data(withJSONObject: sidecar).write(to: sidecarURL)

        let descriptor = ProjectBrowserVideoPathResolver.resolveMediaDescriptor(
            forProjectAt: projectURL.path,
            modifiedAt: Date(timeIntervalSince1970: 2)
        )

        #expect(descriptor.videoPath == nil)
        #expect(descriptor.photoLibraryIdentifier == identifier)
        #expect(descriptor.posterFrame == 13_312)
    }

    @Test func projectBrowserDescriptorRelocatesStaleApplicationContainerVideoPath() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let documentsURL = root.appendingPathComponent("Documents", isDirectory: true)
        let relocatedVideoURL = documentsURL
            .appendingPathComponent("test", isDirectory: true)
            .appendingPathComponent("linked-video.mp4")
        try FileManager.default.createDirectory(
            at: relocatedVideoURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: relocatedVideoURL)

        let stalePath = "/var/mobile/Containers/Data/Application/OLD/Documents/test/linked-video.mp4"
        let resolved = ProjectBrowserVideoPathResolver.accessibleVideoPath(
            sourceReference: URL(fileURLWithPath: stalePath).absoluteString,
            projectURL: documentsURL.appendingPathComponent("project/Project.fcpxml"),
            documentsURL: documentsURL,
            bundleURL: root,
            fileManager: .default
        )

        #expect(resolved == relocatedVideoURL.standardizedFileURL.path)
    }
}
