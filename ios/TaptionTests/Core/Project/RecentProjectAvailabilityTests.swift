import Foundation
import Testing
@testable import Taption

/// Owner (2026-10-19, iPad): Home listed three 최근 프로젝트 rows that the
/// project browser could not open (trashed SRT, deleted `Documents/UserMedia`).
/// A recent row is shown only when it opens now; files are never deleted.
struct RecentProjectAvailabilityTests {
    private struct Workspace {
        let root: URL
        let defaults: UserDefaults
        let suiteName: String
        let store: RecentProjectStore

        func tearDown() {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func makeWorkspace(managedProjectDirectoryURL: URL? = nil) throws -> Workspace {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecentProjectAvailability-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suiteName = "RecentProjectAvailabilityTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let store = RecentProjectStore(
            defaults: defaults,
            managedProjectDirectoryURL: managedProjectDirectoryURL
                ?? root.appendingPathComponent("unused-project-root", isDirectory: true)
        )
        return Workspace(root: root, defaults: defaults, suiteName: suiteName, store: store)
    }

    @discardableResult
    private func writeMediaSession(
        in directory: URL,
        stem: String,
        store: RecentProjectStore,
        now: Date,
        videoStem: String? = nil
    ) throws -> (subtitle: URL, video: URL) {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let subtitle = directory.appendingPathComponent("\(stem).srt")
        let video = directory.appendingPathComponent("\(videoStem ?? stem).MP4")
        try "1\n00:00:00,000 --> 00:00:01,000\n\(stem)\n".write(to: subtitle, atomically: true, encoding: .utf8)
        try Data("video".utf8).write(to: video)
        _ = store.recordMediaSession(
            subtitleURL: subtitle,
            videoURL: video,
            photoLibraryVideoIdentifier: nil,
            displayName: stem,
            autosaveContext: nil,
            now: now
        )
        return (subtitle, video)
    }

    private func fileCount(under root: URL) -> Int {
        (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects.count) ?? -1
    }

    @Test func trashedSubtitleRowIsDroppedAndNoFileIsDeleted() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let trashed = try writeMediaSession(
            in: workspace.root.appendingPathComponent(".Trash", isDirectory: true),
            stem: "DJI_20260619142342_0075_D 2",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 3)
        )
        let live = try writeMediaSession(
            in: workspace.root.appendingPathComponent("UserMedia/I7", isDirectory: true),
            stem: "DJI_20260619142342_0075_D",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 2)
        )
        #expect(workspace.store.load().count == 2)
        let before = fileCount(under: workspace.root)

        let trashedEntry = try #require(workspace.store.load().first { $0.subtitlePath == trashed.subtitle.standardizedFileURL.path })
        #expect(workspace.store.availability(of: trashedEntry) == .unavailable(.subtitleTrashed))
        let prune = workspace.store.pruneUnavailableEntries()

        #expect(prune.removed.map(\.reason) == [.subtitleTrashed])
        #expect(prune.kept.map(\.subtitlePath) == [live.subtitle.standardizedFileURL.path])
        #expect(workspace.store.load().map(\.subtitlePath) == [live.subtitle.standardizedFileURL.path])
        #expect(FileManager.default.fileExists(atPath: trashed.subtitle.path))
        #expect(FileManager.default.fileExists(atPath: trashed.video.path))
        #expect(fileCount(under: workspace.root) == before)
    }

    @Test func missingSubtitleRowIsDroppedWhileExistingSiblingStays() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let gone = try writeMediaSession(
            in: workspace.root.appendingPathComponent("UserMedia/I7", isDirectory: true),
            stem: "gone",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 2)
        )
        let kept = try writeMediaSession(
            in: workspace.root.appendingPathComponent("UserMedia/I8", isDirectory: true),
            stem: "kept",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 1)
        )
        // The whole folder disappears, as `Documents/UserMedia` did on the iPad.
        try FileManager.default.removeItem(at: gone.subtitle.deletingLastPathComponent())

        let prune = workspace.store.pruneUnavailableEntries()

        #expect(prune.removed.map(\.reason) == [.subtitleMissing])
        #expect(prune.removed.map(\.entry.displayName) == ["gone"])
        #expect(prune.kept.map(\.displayName) == ["kept"])
        #expect(workspace.store.load().map(\.displayName) == ["kept"])
        #expect(FileManager.default.fileExists(atPath: kept.subtitle.path))
    }

    /// The open path degrades to the subtitle when the companion video is gone;
    /// a row that still opens is never dropped.
    @Test func missingCompanionVideoKeepsRowThatStillOpens() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let session = try writeMediaSession(
            in: workspace.root.appendingPathComponent("UserMedia/I7", isDirectory: true),
            stem: "subtitle-only",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 1),
            videoStem: "DJI_20260619142135_0074_D"
        )
        try FileManager.default.removeItem(at: session.video)

        let entry = try #require(workspace.store.load().first)
        #expect(workspace.store.availability(of: entry) == .available)
        let prune = workspace.store.pruneUnavailableEntries()
        #expect(prune.removed.isEmpty)
        #expect(prune.kept.map(\.displayName) == ["subtitle-only"])
        #expect(workspace.store.load().map(\.displayName) == ["subtitle-only"])
    }

    @Test func relocatedManagedFinalierRowStillResolvesAndIsKept() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecentProjectAvailabilityRelocation-\(UUID().uuidString)", isDirectory: true)
        let applicationParent = base.appendingPathComponent("var/mobile/Containers/Data/Application", isDirectory: true)
        let oldRoot = applicationParent.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents/project", isDirectory: true)
        let currentRoot = applicationParent.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents/project", isDirectory: true)
        let currentPackage = currentRoot.appendingPathComponent("Interview/Interview.finalier", isDirectory: true)
        try FileManager.default.createDirectory(at: currentPackage, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: currentPackage.appendingPathComponent("manifest.json"))
        let suiteName = "RecentProjectAvailabilityTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: base)
        }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: currentRoot)
        let oldPath = oldRoot.appendingPathComponent("Interview/Interview.finalier", isDirectory: true).standardizedFileURL.path
        let relocated = RecentProjectEntry(
            id: "\(oldPath)|opened:1000000", displayName: "Interview", path: oldPath,
            bookmarkData: nil, lastOpenedAt: Date(timeIntervalSince1970: 1), sourceKind: .finalierProject
        )
        let vanished = RecentProjectEntry(
            id: "\(oldPath)-vanished|opened:2000000", displayName: "Vanished",
            path: oldRoot.appendingPathComponent("Vanished/Vanished.finalier", isDirectory: true).standardizedFileURL.path,
            bookmarkData: nil, lastOpenedAt: Date(timeIntervalSince1970: 2), sourceKind: .finalierProject
        )
        defaults.set(try JSONEncoder().encode([vanished, relocated]), forKey: RecentProjectStore.defaultStorageKey)
        #expect(!FileManager.default.fileExists(atPath: oldPath))

        #expect(store.availability(of: relocated) == .available)
        #expect(store.availability(of: vanished) == .unavailable(.packageMissing))
        let prune = store.pruneUnavailableEntries()

        #expect(prune.kept.map(\.displayName) == ["Interview"])
        #expect(prune.removed.map(\.entry.displayName) == ["Vanished"])
        #expect(store.load().map(\.displayName) == ["Interview"])
        #expect(store.resolvedURL(for: relocated).standardizedFileURL == currentPackage.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: currentPackage.path))
    }

    /// An external row whose stored path went stale but whose bookmark still
    /// resolves (the file was moved) opens through the bookmark and stays.
    @Test func bookmarkedRowMovedOnDiskIsKeptThroughItsBookmark() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let session = try writeMediaSession(
            in: workspace.root.appendingPathComponent("External", isDirectory: true),
            stem: "moved",
            store: workspace.store,
            now: Date(timeIntervalSince1970: 1)
        )
        let recorded = try #require(workspace.store.load().first)
        let movedDirectory = workspace.root.appendingPathComponent("External Renamed", isDirectory: true)
        try FileManager.default.moveItem(at: session.subtitle.deletingLastPathComponent(), to: movedDirectory)
        #expect(!FileManager.default.fileExists(atPath: session.subtitle.path))
        let bookmark = try #require(recorded.bookmarkData)
        var isStale = false
        let bookmarkResolves = (try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale
        )).map { FileManager.default.fileExists(atPath: $0.path) } ?? false

        let availability = workspace.store.availability(of: recorded)
        let prune = workspace.store.pruneUnavailableEntries()

        if bookmarkResolves {
            #expect(availability == .available)
            #expect(prune.kept.map(\.id) == [recorded.id])
            #expect(workspace.store.load().map(\.id) == [recorded.id])
        } else {
            // This volume does not track moved files through minimal bookmarks;
            // the row is then exactly as unopenable as the open path finds it.
            #expect(availability == .unavailable(.subtitleMissing))
            #expect(prune.kept.isEmpty)
        }
        #expect(FileManager.default.fileExists(atPath: movedDirectory.appendingPathComponent("moved.srt").path))
    }

    @Test func finalierPackagePresentIsKeptAndAbsentIsDropped() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let present = workspace.root.appendingPathComponent("Present.finalier", isDirectory: true)
        let absent = workspace.root.appendingPathComponent("Absent.finalier", isDirectory: true)
        for package in [present, absent] {
            try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: package.appendingPathComponent("manifest.json"))
        }
        _ = workspace.store.recordProject(url: present, now: Date(timeIntervalSince1970: 1))
        _ = workspace.store.recordProject(url: absent, now: Date(timeIntervalSince1970: 2))
        try FileManager.default.removeItem(at: absent)
        #expect(workspace.store.load().map(\.displayName) == ["Absent", "Present"])

        let prune = workspace.store.pruneUnavailableEntries()

        #expect(prune.removed.map(\.reason) == [.packageMissing])
        #expect(prune.kept.map(\.displayName) == ["Present"])
        #expect(workspace.store.load().map(\.displayName) == ["Present"])
        #expect(FileManager.default.fileExists(atPath: present.appendingPathComponent("manifest.json").path))
    }

    @Test func pruneIsIdempotentAndPersistsAcrossReload() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        try writeMediaSession(
            in: workspace.root.appendingPathComponent(".Trash", isDirectory: true),
            stem: "trashed", store: workspace.store, now: Date(timeIntervalSince1970: 3)
        )
        let gone = try writeMediaSession(
            in: workspace.root.appendingPathComponent("gone", isDirectory: true),
            stem: "gone", store: workspace.store, now: Date(timeIntervalSince1970: 2)
        )
        try writeMediaSession(
            in: workspace.root.appendingPathComponent("kept", isDirectory: true),
            stem: "kept", store: workspace.store, now: Date(timeIntervalSince1970: 1)
        )
        try FileManager.default.removeItem(at: gone.subtitle)
        let rawBefore = workspace.defaults.data(forKey: RecentProjectStore.defaultStorageKey)

        let first = workspace.store.pruneUnavailableEntries()
        let rawAfterFirst = workspace.defaults.data(forKey: RecentProjectStore.defaultStorageKey)
        let second = workspace.store.pruneUnavailableEntries()
        let rawAfterSecond = workspace.defaults.data(forKey: RecentProjectStore.defaultStorageKey)

        #expect(first.removed.count == 2)
        #expect(Set(first.removed.map(\.reason)) == [.subtitleTrashed, .subtitleMissing])
        #expect(first.kept.map(\.displayName) == ["kept"])
        #expect(second.removed.isEmpty)
        #expect(second.kept == first.kept)
        #expect(rawBefore != rawAfterFirst)
        #expect(rawAfterFirst == rawAfterSecond)
        #expect(RecentProjectStore(defaults: workspace.defaults).load().map(\.displayName) == ["kept"])
    }

    @Test func collectionRowsFollowGroupRegistryAndCatalogIsUntouched() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        let groupID = UUID()
        let groupDirectory = workspace.root.appendingPathComponent("BatchCaptionQueue/\(groupID.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: groupDirectory, withIntermediateDirectories: true)
        let manifest = groupDirectory.appendingPathComponent("collection.json")
        try Data("{}".utf8).write(to: manifest)
        let group = RecentProjectEntry(
            id: "collection:\(groupID.uuidString)", displayName: "Group", path: manifest.standardizedFileURL.path,
            bookmarkData: nil, lastOpenedAt: Date(timeIntervalSince1970: 5), sourceKind: .collectionProject
        )
        let orphanID = UUID()
        let orphanChild = RecentProjectEntry(
            id: "collection:\(orphanID.uuidString):child:\(UUID().uuidString)", displayName: "Orphan Child",
            path: workspace.root.appendingPathComponent("BatchCaptionQueue/\(orphanID.uuidString)/children/x/Child.finalier").path,
            bookmarkData: nil, lastOpenedAt: Date(timeIntervalSince1970: 4), sourceKind: .collectionChildProject
        )
        workspace.store.registerCollectionProjects([group])
        _ = workspace.store.recordProject(
            url: manifest, now: Date(timeIntervalSince1970: 5), sourceKind: .collectionProject,
            displayName: group.displayName, projectIdentity: group.id
        )
        var rows = workspace.store.load()
        rows.append(orphanChild)
        workspace.defaults.set(try JSONEncoder().encode(rows), forKey: RecentProjectStore.defaultStorageKey)
        let catalogBefore = workspace.defaults.data(forKey: RecentProjectStore.defaultStorageKey + ".collections")
        #expect(workspace.store.load().count == 2)

        let prune = workspace.store.pruneUnavailableEntries()

        #expect(prune.kept.map(\.displayName) == ["Group"])
        #expect(prune.removed.map(\.reason) == [.collectionManifestMissing])
        #expect(workspace.defaults.data(forKey: RecentProjectStore.defaultStorageKey + ".collections") == catalogBefore)
        #expect(workspace.store.collectionProjects().map(\.displayName) == ["Group"])
        #expect(FileManager.default.fileExists(atPath: manifest.path))
    }

    @MainActor
    @Test func contentViewModelLaunchAndBrowserPresentationHideUnopenableRows() throws {
        let workspace = try makeWorkspace()
        defer { workspace.tearDown() }
        try writeMediaSession(
            in: workspace.root.appendingPathComponent(".Trash", isDirectory: true),
            stem: "trashed", store: workspace.store, now: Date(timeIntervalSince1970: 3)
        )
        let kept = try writeMediaSession(
            in: workspace.root.appendingPathComponent("UserMedia/I7", isDirectory: true),
            stem: "kept", store: workspace.store, now: Date(timeIntervalSince1970: 2)
        )
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: workspace.store,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )
        #expect(model.recentProjects.map(\.displayName) == ["kept"])
        #expect(workspace.store.load().map(\.displayName) == ["kept"])

        try FileManager.default.removeItem(at: kept.subtitle)
        model.presentProjectBrowser()

        #expect(model.recentProjects.isEmpty)
        #expect(model.isProjectBrowserPresented)
        let event = try #require(recorder.events.last { $0.0 == "recent_projects_unavailable_pruned" })
        #expect(event.1["removed_reasons"] == .string("subtitleMissing"))
        #expect(event.1["recent_count"] == .int(0))
    }
}
