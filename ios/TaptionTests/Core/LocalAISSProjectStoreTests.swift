import Foundation
import TaptionCoreEngine
import TaptionProjectFormatKit
import TaptionSubtitlePolicy
import Testing
@testable import Taption

struct LocalAISSProjectStoreTests {
    @Test func deniedProjectTraversalPreservesFilesAndAllowsDeletionRetry() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("local-denied-\(UUID().uuidString)")
        let directory = root.appendingPathComponent("project")
        let folder = directory.appendingPathComponent("Denied")
        let project = folder.appendingPathComponent("Denied.fcpxml")
        let output = folder.appendingPathComponent("export.srt")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try? fm.removeItem(at: root)
        }
        try Data("native project".utf8).write(to: project)
        try Data("exported subtitles".utf8).write(to: output)
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        #expect(try !store.isProjectMissing(at: project))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        #expect(!fm.fileExists(atPath: project.path))
        #expect(throws: CocoaError.self) { try store.isProjectMissing(at: project) }
        #expect(throws: CocoaError.self) { try store.deleteProject(at: project) }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(try Data(contentsOf: project) == Data("native project".utf8))
        #expect(try store.deleteProject(at: project))
        #expect(try store.isProjectMissing(at: project))
        #expect(try Data(contentsOf: output) == Data("exported subtitles".utf8))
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

    @Test func importingPhotosProjectOnNameCollisionRebindsTimelineFrameIdentity() throws {
        typealias FrameStore = AISSProjectTimelineFrameSidecarStore

        let fm = FileManager.default
        let root = fm.temporaryDirectory
            .appendingPathComponent("local-project-import-collision-\(UUID().uuidString)", isDirectory: true)
        let incoming = root.appendingPathComponent("incoming", isDirectory: true)
        let projectDirectory = root.appendingPathComponent("managed-projects", isDirectory: true)
        let stem = "Photos project"
        let sourceProject = incoming.appendingPathComponent("\(stem).fcpxml")
        defer { try? fm.removeItem(at: root) }
        try fm.createDirectory(at: incoming, withIntermediateDirectories: true)

        let photoURL = try #require(URL(string: "ph:///11111111-2222-4333-8444-555555555555/L0/001"))
        let fps = FrameStore.RationalRate(numerator: 30, denominator: 1)
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1, text: "Photos-backed caption")
        let video = FinalCutProjectExportVideo(
            displayName: "Photos source.mov", duration: 20, fps: 30, width: 1920, height: 1080
        )
        let clip = FinalCutProjectExportClip(
            stableClipID: "photos-clip",
            fileURL: photoURL,
            displayName: "Photos source.mov",
            timelineStart: 0,
            sourceStart: 0,
            duration: 20,
            sourceInstanceID: "photos-instance",
            sourceMediaFrameCount: 600
        )
        let environment = TaptionEditEnvironment(
            media: .init(
                mediaSource: "photo_library",
                photoLibraryIdentifier: "11111111-2222-4333-8444-555555555555/L0/001",
                securityScopedBookmarkBase64: nil
            )
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: sourceProject,
            video: video,
            subtitles: [subtitle],
            clips: [clip],
            environment: environment,
            styleSettings: .desktopDefault,
            videoMode: .excludeVideo
        )

        let sourceXML = try Data(contentsOf: sourceProject)
        let sourceSRTURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: sourceProject)
        let sourceSRT = try Data(contentsOf: sourceSRTURL)
        let sourceStateURL = TaptionFCPXMLProjectWriter.sidecarURL(for: sourceProject)
        let sourceState = try Data(contentsOf: sourceStateURL)
        let sourceManifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: sourceProject)
        let sourceManifest = try Data(contentsOf: sourceManifestURL)

        let sourceXMLText = try String(contentsOf: sourceProject, encoding: .utf8)
        #expect(sourceXMLText.contains("<gap"))
        #expect(!sourceXMLText.contains("<asset-clip"))
        let parsedSource = FinalCutProjectImport.parse(sourceXMLText)
        #expect(parsedSource.clips.isEmpty)
        #expect(!ContentViewModel.isSupportedProjectImport(parsedSource, xml: sourceXMLText))
        #expect(FrameStore.save(
            subtitleRecords: [
                .init(
                    id: UUID().uuidString,
                    index: 1,
                    startFrame: 0,
                    endFrame: 30,
                    text: subtitle.text,
                    speaker: nil,
                    isGap: false,
                    source: "importedFile"
                )
            ],
            clipRecords: [
                .init(
                    id: "photos-clip",
                    trackID: "video-track",
                    trackType: "video",
                    trackOrder: 0,
                    order: 0,
                    kind: "video",
                    sourceInstanceID: "photos-instance",
                    sourceRef: photoURL.absoluteString,
                    displayName: "Photos source.mov",
                    timelineStartFrame: 0,
                    timelineEndFrame: 600,
                    sourceStartFrame: 0,
                    sourceEndFrame: 600,
                    sourceMediaFrameCount: 600,
                    sourceFPS: fps,
                    sourceWidth: 1920,
                    sourceHeight: 1080
                )
            ],
            fps: fps,
            totalFrames: 600,
            canonicalFCPXMLData: sourceXML,
            canonicalSRTData: sourceSRT,
            saveGeneration: 4,
            projectIdentity: sourceProject.lastPathComponent,
            projectURL: sourceProject
        ))
        #expect(FrameStore.restore(
            projectURL: sourceProject,
            expectedProjectIdentity: "\(stem)_1.fcpxml",
            canonicalFCPXMLData: sourceXML,
            canonicalSRTData: sourceSRT
        ) == .miss(reason: "project_identity_mismatch"))

        let assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: sourceProject)
        let cacheDirectory = assets
            .appendingPathComponent("AudioEnhancement", isDirectory: true)
            .appendingPathComponent("cache-identity", isDirectory: true)
        try fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let cacheManifestURL = cacheDirectory.appendingPathComponent("manifest.json")
        let cacheAssetURL = cacheDirectory.appendingPathComponent("derivative.g1.m4a")
        let cacheManifest = Data(#"{"cache_identity":"cache-identity"}"#.utf8)
        let cacheAsset = Data("independent media derivative".utf8)
        try cacheManifest.write(to: cacheManifestURL)
        try cacheAsset.write(to: cacheAssetURL)

        // An existing managed folder forces importTaptionProject to re-stem the
        // incoming project without touching the already-owned project.
        let existingFolder = projectDirectory.appendingPathComponent(stem, isDirectory: true)
        try fm.createDirectory(at: existingFolder, withIntermediateDirectories: true)
        let existingSentinelURL = existingFolder.appendingPathComponent("owner-data.bin")
        let existingSentinel = Data("existing project data".utf8)
        try existingSentinel.write(to: existingSentinelURL)

        let store = LocalAISSProjectStore(projectDirectoryURL: projectDirectory)
        let importedProject = try store.importTaptionProject(at: sourceProject)
        #expect(importedProject.lastPathComponent == "\(stem)_1.fcpxml")
        #expect(try Data(contentsOf: sourceProject) == sourceXML)
        #expect(try Data(contentsOf: sourceSRTURL) == sourceSRT)
        #expect(try Data(contentsOf: sourceStateURL) == sourceState)
        #expect(try Data(contentsOf: sourceManifestURL) == sourceManifest)
        #expect(try Data(contentsOf: existingSentinelURL) == existingSentinel)

        let importedAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: importedProject)
        let importedCacheDirectory = importedAssets
            .appendingPathComponent("AudioEnhancement", isDirectory: true)
            .appendingPathComponent("cache-identity", isDirectory: true)
        #expect(try Data(contentsOf: importedCacheDirectory.appendingPathComponent("manifest.json")) == cacheManifest)
        #expect(try Data(contentsOf: importedCacheDirectory.appendingPathComponent("derivative.g1.m4a")) == cacheAsset)
        #expect(try Data(contentsOf: TaptionFCPXMLProjectWriter.sidecarURL(for: importedProject)) == sourceState)
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: importedProject) != nil)

        let importedXML = try Data(contentsOf: importedProject)
        let importedSRT = try Data(contentsOf: TaptionFCPXMLProjectWriter.srtSidecarURL(for: importedProject))
        let importedOutcome = FrameStore.restore(
            projectURL: importedProject,
            expectedProjectIdentity: importedProject.lastPathComponent,
            canonicalFCPXMLData: importedXML,
            canonicalSRTData: importedSRT
        )
        guard case .restored(let importedFrames) = importedOutcome else {
            Issue.record("The imported Photos-backed frame sidecar failed after restemming: \(importedOutcome)")
            return
        }
        let sourceFrames = FrameStore.restore(
            projectURL: sourceProject,
            expectedProjectIdentity: sourceProject.lastPathComponent,
            canonicalFCPXMLData: sourceXML,
            canonicalSRTData: sourceSRT
        )
        guard case .restored(let originalFrames) = sourceFrames else {
            Issue.record("The original Photos-backed frame sidecar changed during import: \(sourceFrames)")
            return
        }
        #expect(importedFrames.clips == originalFrames.clips)
        #expect(importedFrames.subtitles == originalFrames.subtitles)
        #expect(importedFrames.manifest.projectIdentity == importedProject.lastPathComponent)
        #expect(importedFrames.manifest.saveGeneration == originalFrames.manifest.saveGeneration)
        #expect(importedXML == sourceXML)
        #expect(importedSRT == sourceSRT)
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

    @Test(arguments: [false, true])
    func deleteProjectRestoresNativePairWhenStagingFailsAndAllowsRetry(failAssetMove: Bool) throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failNextMoveFrom = failAssetMove ? fixture.assets.path : fixture.project.path
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)
        let projectBytes = try Data(contentsOf: fixture.project)
        let before = try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) }

        #expect(throws: CocoaError.self) { try store.deleteProject(at: fixture.project) }

        #expect(try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) } == before)
        #expect(try Data(contentsOf: fixture.project) == projectBytes)
        #expect(store.projectFiles().map(\.url) == [fixture.project])
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)

        #expect(try store.deleteProject(at: fixture.project))
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(!FileManager.default.fileExists(atPath: fixture.assets.path))
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
    }

    @Test func committedDeletionCleanupFailureStaysHiddenAndRetriesCleanup() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failQuarantinedAssetRemoval = true
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)

        #expect(try store.deleteProject(at: fixture.project))

        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(!FileManager.default.fileExists(atPath: fixture.assets.path))
        #expect(store.projectFiles().isEmpty)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
        #expect(try fileManager.contentsOfDirectory(at: fixture.directory, includingPropertiesForKeys: nil)
            .contains { $0.lastPathComponent.hasPrefix(".taption-project-delete-") })

        fileManager.failQuarantinedAssetRemoval = false
        #expect(store.projectFiles().isEmpty)
        #expect(try fileManager.contentsOfDirectory(at: fixture.directory, includingPropertiesForKeys: nil)
            .allSatisfy { !$0.lastPathComponent.hasPrefix(".taption-project-delete-") })
    }

    @Test func emptyProjectContainerCleanupFailureDoesNotUndoLogicalDeletion() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failEmptyContainerRemoval = true
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)

        #expect(try store.deleteProject(at: fixture.project))

        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(!FileManager.default.fileExists(atPath: fixture.assets.path))
        #expect(FileManager.default.fileExists(atPath: fixture.project.deletingLastPathComponent().path))
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
    }

    @Test func indeterminateCommitMarkerPreservesStagedProjectAndAssets() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let quarantine = fixture.directory.appendingPathComponent(
            ".taption-project-delete-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let intent: [String: Any] = [
            "schema": 1,
            "containerName": fixture.project.deletingLastPathComponent().lastPathComponent,
            "projectFilename": fixture.project.lastPathComponent,
            "hasAssets": true
        ]
        let intentBytes = try JSONSerialization.data(withJSONObject: intent, options: [.sortedKeys])
        try intentBytes.write(to: quarantine.appendingPathComponent("deletion.json"))
        let invalidMarker = Data("{ definitely not a commit marker }".utf8)
        try invalidMarker.write(to: quarantine.appendingPathComponent("committed.json"))
        try FileManager.default.moveItem(at: fixture.project, to: quarantine.appendingPathComponent(fixture.project.lastPathComponent))
        try FileManager.default.moveItem(at: fixture.assets, to: quarantine.appendingPathComponent(fixture.assets.lastPathComponent))
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory)

        #expect(store.projectFiles().isEmpty)
        #expect(try !store.isProjectMissing(at: fixture.project))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.project.lastPathComponent)) == Data("<fcpxml/>".utf8))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.assets.lastPathComponent)
            .appendingPathComponent("manifest.json")) == Data("manifest.json".utf8))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent("committed.json")) == invalidMarker)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
    }

    @Test func foreignDeletionJournalCannotEscapeProjectDirectory() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-foreign-delete-\(UUID().uuidString)", isDirectory: true)
        let directory = root.appendingPathComponent("project", isDirectory: true)
        let outside = root.appendingPathComponent("outside", isDirectory: true)
        let outsidePayload = outside.appendingPathComponent("sentinel.txt")
        let quarantine = directory.appendingPathComponent(
            ".taption-project-delete-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        let sentinel = Data("outside data must survive".utf8)
        try sentinel.write(to: outsidePayload)
        try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("Escape"), withDestinationURL: outside)
        let journal: [String: Any] = [
            "schema": 1,
            "containerName": "Escape",
            "projectFilename": "Escape.fcpxml",
            "hasAssets": false
        ]
        try JSONSerialization.data(withJSONObject: journal, options: [.sortedKeys])
            .write(to: quarantine.appendingPathComponent("deletion.json"))
        let quarantinedPayload = Data("foreign quarantine payload".utf8)
        try quarantinedPayload.write(to: quarantine.appendingPathComponent("Escape.fcpxml"))
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)

        #expect(store.projectFiles().isEmpty)
        #expect(try Data(contentsOf: outsidePayload) == sentinel)
        #expect(try Data(contentsOf: quarantine.appendingPathComponent("Escape.fcpxml")) == quarantinedPayload)
        #expect(FileManager.default.fileExists(atPath: quarantine.appendingPathComponent("deletion.json").path))
    }

    @Test(arguments: [true, false], [true, false])
    func unattributedNonemptyDeletionQuarantinePreventsRecentPruning(
        journalPresent: Bool,
        malformedName: Bool
    ) throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let otherFolder = fixture.directory.appendingPathComponent("Other", isDirectory: true)
        let otherProject = otherFolder.appendingPathComponent("Other.fcpxml")
        try FileManager.default.createDirectory(at: otherFolder, withIntermediateDirectories: true)
        try Data("other project".utf8).write(to: otherProject)

        let suiteName = "LocalAISSProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recents = RecentProjectStore(defaults: defaults)
        let entry = try #require(recents.recordProject(url: fixture.project).first)
        let matchingIDs = recents.matchingManagedProjectEntryIDs(for: entry)

        let quarantineSuffix = malformedName ? "interrupted-name" : UUID().uuidString
        let quarantine = fixture.directory.appendingPathComponent(
            ".taption-project-delete-\(quarantineSuffix)", isDirectory: true)
        try FileManager.default.createDirectory(at: quarantine, withIntermediateDirectories: false)
        if journalPresent {
            try Data("corrupt deletion intent".utf8)
                .write(to: quarantine.appendingPathComponent("deletion.json"))
        }
        try FileManager.default.moveItem(at: fixture.project,
            to: quarantine.appendingPathComponent(fixture.project.lastPathComponent))
        try FileManager.default.moveItem(at: fixture.assets,
            to: quarantine.appendingPathComponent(fixture.assets.lastPathComponent))
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory)

        #expect(store.projectFiles().map(\.url) == [otherProject])
        let isMissing = try store.isProjectMissing(at: fixture.project)
        if isMissing {
            _ = recents.removeDeletedProject(entry, matchingIDs: matchingIDs)
        }

        #expect(!isMissing)
        #expect(recents.load().contains(entry))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.project.lastPathComponent))
            == Data("<fcpxml/>".utf8))
        #expect(try Data(contentsOf: quarantine.appendingPathComponent(fixture.assets.lastPathComponent)
            .appendingPathComponent("manifest.json")) == Data("manifest.json".utf8))
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)
    }

    @Test func interruptedRollbackRestoresNativePairBeforeListingAndAllowsRetry() throws {
        let fixture = try LocalProjectDeletionFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let fileManager = ProjectDeletionTransactionFileManager()
        fileManager.failNextMoveFrom = fixture.assets.path
        fileManager.failNativeRollback = true
        let store = LocalAISSProjectStore(projectDirectoryURL: fixture.directory, fileManager: fileManager)
        let projectBytes = try Data(contentsOf: fixture.project)
        let before = try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) }

        #expect(throws: NSError.self) { try store.deleteProject(at: fixture.project) }
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(try !store.isProjectMissing(at: fixture.project))
        #expect(try Data(contentsOf: fixture.assets.appendingPathComponent("manifest.json")) == before[fixture.assets.appendingPathComponent("manifest.json").path])

        fileManager.failNativeRollback = false
        #expect(store.projectFiles().map(\.url) == [fixture.project])
        #expect(try Data(contentsOf: fixture.project) == projectBytes)
        #expect(try fixture.preservedFiles.mapValues { try Data(contentsOf: $0) } == before)
        #expect(try Data(contentsOf: fixture.exportSRT) == fixture.exportSRTBytes)
        #expect(try Data(contentsOf: fixture.exportMOV) == fixture.exportMOVBytes)

        #expect(try store.deleteProject(at: fixture.project))
        #expect(!FileManager.default.fileExists(atPath: fixture.project.path))
        #expect(!FileManager.default.fileExists(atPath: fixture.assets.path))
    }
}

private struct LocalProjectDeletionFixture {
    let root: URL
    let directory: URL
    let project: URL
    let assets: URL
    let exportSRT: URL
    let exportMOV: URL
    let exportSRTBytes = Data("separate subtitles".utf8)
    let exportMOVBytes = Data("separate video".utf8)

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-project-delete-\(UUID().uuidString)", isDirectory: true)
        directory = root.appendingPathComponent("project", isDirectory: true)
        let folder = directory.appendingPathComponent("Native", isDirectory: true)
        project = folder.appendingPathComponent("Native.fcpxml")
        assets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: project)
        exportSRT = folder.appendingPathComponent("Native.srt")
        exportMOV = folder.appendingPathComponent("Native.mov")
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
        try Data("<fcpxml/>".utf8).write(to: project)
        for name in ["manifest.json", "taption-project.json", "Native.srt", "subtitle-autosave.json"] {
            try Data(name.utf8).write(to: assets.appendingPathComponent(name))
        }
        try exportSRTBytes.write(to: exportSRT)
        try exportMOVBytes.write(to: exportMOV)
    }

    var preservedFiles: [String: URL] {
        Dictionary(uniqueKeysWithValues: (try? FileManager.default.contentsOfDirectory(
            at: assets, includingPropertiesForKeys: nil).map { ($0.path, $0) }) ?? [])
    }
}

private final class ProjectDeletionTransactionFileManager: FileManager, @unchecked Sendable {
    var failNextMoveFrom: String?
    var failNativeRollback = false
    var failQuarantinedAssetRemoval = false
    var failEmptyContainerRemoval = false

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if let path = failNextMoveFrom, srcURL.standardizedFileURL.path == path {
            failNextMoveFrom = nil
            throw CocoaError(.fileWriteNoPermission)
        }
        if failNativeRollback,
           srcURL.pathExtension.lowercased() == "fcpxml",
           srcURL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-"),
           !dstURL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-") {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }

    override func removeItem(at URL: URL) throws {
        if failEmptyContainerRemoval,
           URL.lastPathComponent == "Native",
           URL.deletingLastPathComponent().lastPathComponent == "project" {
            throw CocoaError(.fileWriteNoPermission)
        }
        if failQuarantinedAssetRemoval,
           URL.lastPathComponent.hasSuffix(".assets"),
           URL.deletingLastPathComponent().lastPathComponent.hasPrefix(".taption-project-delete-") {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.removeItem(at: URL)
    }
}
