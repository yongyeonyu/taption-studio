import CoreGraphics
import Foundation
import Testing
@testable import Taption

@Suite struct ProjectBrowserAutomationFixtureTests {
    @Test func thumbnailStripUsesTenEqualDurationBins() {
        let fractions = ProjectThumbnailStripPolicy.sampleFractions()

        #expect(fractions.count == 10)
        #expect(fractions.first == 0.05)
        #expect(fractions.last == 0.95)
        let intervals = zip(fractions, fractions.dropFirst()).map { $1 - $0 }
        #expect(intervals.allSatisfy { abs($0 - 0.1) < 0.000_001 })
    }

    @Test func thumbnailStripRejectsNonPositiveSampleCounts() {
        #expect(ProjectThumbnailStripPolicy.sampleFractions(count: 0).isEmpty)
        #expect(ProjectThumbnailStripPolicy.sampleFractions(count: -1).isEmpty)
    }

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

    // MARK: - rev431 atomic G: stale app-container Documents media relocation

    @Test func relocatorMapsStaleApplicationContainerDocumentsSourceToCurrentDocuments() throws {
        let documentsURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents", isDirectory: true)
        let relocated = documentsURL
            .appendingPathComponent("clips", isDirectory: true)
            .appendingPathComponent("master.mov")
        try FileManager.default.createDirectory(
            at: relocated.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: documentsURL.deletingLastPathComponent()) }
        try Data().write(to: relocated)

        let stale = "/var/mobile/Containers/Data/Application/OLD-UUID/Documents/clips/master.mov"
        let resolved = ProjectBrowserVideoPathResolver.relocatedApplicationContainerDocumentsPath(
            forStaleAbsolutePath: stale,
            documentsURL: documentsURL,
            fileManager: .default
        )

        #expect(resolved == relocated.standardizedFileURL.path)
    }

    @Test func relocatorFailsClosedForLibraryCachesExternalAmbiguousEscapeAndAbsentSources() throws {
        let documentsURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: documentsURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: documentsURL.deletingLastPathComponent()) }

        func resolve(_ path: String) -> String? {
            ProjectBrowserVideoPathResolver.relocatedApplicationContainerDocumentsPath(
                forStaleAbsolutePath: path,
                documentsURL: documentsURL,
                fileManager: .default
            )
        }

        // Library / Caches container subpaths carry no `/Documents/` under the UUID.
        #expect(resolve("/var/mobile/Containers/Data/Application/OLD/Library/master.mov") == nil)
        #expect(resolve("/var/mobile/Containers/Data/Application/OLD/Library/Caches/master.mov") == nil)
        // External / Files-provider: has `/Documents/` but no app-container marker.
        #expect(resolve("/Users/someone/Documents/master.mov") == nil)
        // Ambiguous: the segment before `/Documents/` is not a single container UUID
        // (a `/Documents/` nested under Library/Caches).
        #expect(resolve("/var/mobile/Containers/Data/Application/OLD/Library/Caches/Documents/master.mov") == nil)
        // Escape: `../` must not leave the current Documents directory.
        #expect(resolve("/var/mobile/Containers/Data/Application/OLD/Documents/../Library/master.mov") == nil)
        // Absent: correct app-container Documents shape but no such file exists now.
        #expect(resolve("/var/mobile/Containers/Data/Application/OLD/Documents/missing/master.mov") == nil)
    }

    @Test func healCoreResolvesOncePerUniqueSourceAndHealsAll314MatchingClips() {
        let staleSource = URL(
            fileURLWithPath: "/var/mobile/Containers/Data/Application/OLD/Documents/clips/master.mov"
        )
        let relocatedSource = URL(
            fileURLWithPath: "/var/mobile/Containers/Data/Application/NEW/Documents/clips/master.mov"
        )
        let sharedInstanceID = "instance-shared"
        let clipCount = 314
        var clips: [AISSProjectMappedClip] = (0..<clipCount).map { index in
            AISSProjectMappedClip(
                id: "clip_\(index)",
                order: index,
                kind: .video,
                sourceURL: staleSource,
                displayName: "master.mov",
                timelineStartFrame: index * 30,
                timelineEndFrame: (index + 1) * 30,
                timelineStart: Double(index),
                timelineEnd: Double(index + 1),
                sourceFrameCount: 30,
                sourceDuration: 1,
                sourceStartFrame: index * 30,
                sourceEndFrame: (index + 1) * 30,
                sourceMediaFrameCount: clipCount * 30,
                fps: 30,
                sourceSize: CGSize(width: 1920, height: 1080),
                sourceInstanceID: sharedInstanceID
            )
        }
        // Fail-closed siblings that must stay untouched: a Photos source (not a
        // file URL, so it never reaches the resolver) and a generated nil source.
        clips.append(
            AISSProjectMappedClip(
                id: "clip_photos",
                order: clipCount,
                kind: .video,
                sourceURL: URL(string: "ph:///PHOTO%2DID"),
                displayName: "Camera Roll.mov",
                timelineStartFrame: clipCount * 30,
                timelineEndFrame: (clipCount + 1) * 30,
                timelineStart: Double(clipCount),
                timelineEnd: Double(clipCount + 1),
                sourceFrameCount: 30,
                sourceDuration: 1,
                fps: 30,
                sourceSize: CGSize(width: 1920, height: 1080)
            )
        )
        clips.append(
            AISSProjectMappedClip(
                id: "clip_nil",
                order: clipCount + 1,
                kind: .video,
                sourceURL: nil,
                displayName: "Generated",
                timelineStartFrame: (clipCount + 1) * 30,
                timelineEndFrame: (clipCount + 2) * 30,
                timelineStart: Double(clipCount + 1),
                timelineEnd: Double(clipCount + 2),
                sourceFrameCount: 30,
                sourceDuration: 1,
                fps: 30,
                sourceSize: nil
            )
        )

        var relocateInvocations: [String] = []
        let result = ContentViewModel.healingStaleApplicationContainerDocumentsClips(clips) { sourceURL in
            relocateInvocations.append(sourceURL.standardizedFileURL.path)
            return sourceURL.standardizedFileURL.path == staleSource.standardizedFileURL.path
                ? relocatedSource
                : nil
        }

        // Resolve EXACTLY once per unique source: all 314 share one file source;
        // the ph:// source is not a file URL and never reaches the resolver.
        #expect(relocateInvocations == [staleSource.standardizedFileURL.path])
        #expect(result.resolvedSourceCount == 1)
        #expect(result.relocatedSourceCount == 1)
        #expect(result.healedClipCount == clipCount)
        // Every same-source clip healed coherently to the SAME relocated URL, with
        // its shared split lineage preserved.
        let healedVideoClips = Array(result.clips.prefix(clipCount))
        #expect(healedVideoClips.allSatisfy { $0.sourceURL == relocatedSource })
        #expect(healedVideoClips.allSatisfy { $0.sourceInstanceID == sharedInstanceID })
        // Fail-closed siblings unchanged.
        #expect(result.clips[clipCount].sourceURL == URL(string: "ph:///PHOTO%2DID"))
        #expect(result.clips[clipCount + 1].sourceURL == nil)
    }

    @Test func projectSourceRecoveryFindsOneAuthorizedExactFilename() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("Downloads", isDirectory: true)
        let recovered = folder.appendingPathComponent("AV1 Sample.mp4")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("av1".utf8).write(to: recovered)

        let stale = URL(
            fileURLWithPath: "/private/var/mobile/Containers/Shared/AppGroup/OLD/AV1 Sample.mp4"
        )
        let resolved = ContentViewModel.uniqueAuthorizedProjectMediaURL(
            for: stale,
            folderURLs: [folder]
        )

        #expect(resolved == recovered.standardizedFileURL)
    }

    @Test func projectSourceRecoveryMatchesUnicodeNormalizedFilename() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("Downloads", isDirectory: true)
        let recovered = folder.appendingPathComponent("Caf\u{00E9} AV1.mp4")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("av1".utf8).write(to: recovered)

        let stale = URL(fileURLWithPath: "/old/Cafe\u{0301} AV1.mp4")
        let resolved = ContentViewModel.uniqueAuthorizedProjectMediaURL(
            for: stale,
            folderURLs: [folder]
        )

        #expect(resolved?.lastPathComponent.precomposedStringWithCanonicalMapping ==
            recovered.lastPathComponent.precomposedStringWithCanonicalMapping)
    }

    @Test func projectSourceRecoveryFailsClosedForAmbiguousAndMissingFilename() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let firstFolder = root.appendingPathComponent("First", isDirectory: true)
        let secondFolder = root.appendingPathComponent("Second", isDirectory: true)
        try FileManager.default.createDirectory(at: firstFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("one".utf8).write(to: firstFolder.appendingPathComponent("Same.mp4"))
        try Data("two".utf8).write(to: secondFolder.appendingPathComponent("Same.mp4"))

        #expect(ContentViewModel.uniqueAuthorizedProjectMediaURL(
            for: URL(fileURLWithPath: "/old/Same.mp4"),
            folderURLs: [firstFolder, secondFolder]
        ) == nil)
        #expect(ContentViewModel.uniqueAuthorizedProjectMediaURL(
            for: URL(fileURLWithPath: "/old/Missing.mp4"),
            folderURLs: [firstFolder, secondFolder]
        ) == nil)
    }

    @Test func projectSourceRecoveryDoesNotReplaceAnExistingSource() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let originalFolder = root.appendingPathComponent("Original", isDirectory: true)
        let authorizedFolder = root.appendingPathComponent("Authorized", isDirectory: true)
        try FileManager.default.createDirectory(at: originalFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: authorizedFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = originalFolder.appendingPathComponent("Same.mp4")
        try Data("original".utf8).write(to: original)
        try Data("other".utf8).write(to: authorizedFolder.appendingPathComponent("Same.mp4"))

        #expect(ContentViewModel.uniqueAuthorizedProjectMediaURL(
            for: original,
            folderURLs: [authorizedFolder]
        ) == nil)
    }
}
