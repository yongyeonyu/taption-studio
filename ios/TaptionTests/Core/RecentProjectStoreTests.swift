import Foundation
import Testing
@testable import Taption

struct RecentProjectStoreTests {
    @Test func recordProjectKeepsLatestFirstDeduplicatesAndCaps() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, limit: 3)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let urls = try (0..<5).map { index in
            let url = directory.appending(path: "Project \(index).aissproj")
            try "{}".write(to: url, atomically: true, encoding: .utf8)
            return url
        }

        for (index, url) in urls.enumerated() {
            _ = store.recordProject(
                url: url,
                now: Date(timeIntervalSince1970: TimeInterval(index))
            )
        }

        var entries = store.load()
        #expect(entries.map(\.displayName) == ["Project 4", "Project 3", "Project 2"])
        #expect(entries.count == 3)

        entries = store.recordProject(
            url: urls[2],
            now: Date(timeIntervalSince1970: 100)
        )

        #expect(entries.map(\.displayName) == ["Project 2", "Project 4", "Project 3"])
        #expect(entries.filter { $0.path == urls[2].standardizedFileURL.path }.count == 1)
        #expect(RecentProjectStore(defaults: defaults, limit: 3).load() == entries)
    }

    @Test func resolvedURLFallsBackToStoredPath() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Desktop Sample.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        let entry = try #require(store.recordProject(url: projectURL).first)
        let resolved = store.resolvedURL(for: entry)

        #expect(resolved.standardizedFileURL.path == projectURL.standardizedFileURL.path)
        #expect(entry.folderDisplayName == directory.lastPathComponent)
    }

    /// Owner (2026-08-04): Home showed FIVE 최근 프로젝트 rows with the same
    /// name and the same save time. Repeated opens/saves of ONE project each
    /// minted a fresh history id, and nothing collapsed them, so a single
    /// project filled every slot. One project is one row; the surviving row is
    /// the most recent record.
    @Test func recordProjectCollapsesRepeatedRecordsOfTheSameProjectFile() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, limit: 5)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Repeat History.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        // The owner's session: open, save, open, save ... one project.
        for second in 1...5 {
            _ = store.recordProject(
                url: projectURL,
                now: Date(timeIntervalSince1970: TimeInterval(second))
            )
        }
        let entries = store.load()

        #expect(entries.count == 1)
        #expect(entries.first?.path == projectURL.standardizedFileURL.path)
        #expect(entries.first?.lastOpenedAt == Date(timeIntervalSince1970: 5))
        // A re-record still mints a new id (the Home row's metadata cache key
        // must change so a re-save refreshes the poster/timestamp).
        #expect(entries.first?.id.hasSuffix("|opened:5000000") == true)
    }

    /// Already-persisted duplicates must disappear on the next read, not age
    /// out one slot at a time — the owner's device stored ten rows for one
    /// project, and the Home card renders the first five of them.
    @Test func loadCollapsesAlreadyPersistedDuplicateHistoryRows() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let path = "/taption-test-root/project/One Project/One Project.fcpxml"
        let stored = (1...10).map { index in
            RecentProjectEntry(
                id: "\(path)|opened:\(index)",
                displayName: "One Project",
                path: path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: TimeInterval(index)),
                sourceKind: .finalierProject
            )
        }
        defaults.set(
            try JSONEncoder().encode(stored),
            forKey: RecentProjectStore.defaultStorageKey
        )

        let entries = RecentProjectStore(defaults: defaults).load()

        #expect(entries.count == 1)
        #expect(entries.first?.id == "\(path)|opened:10")
        // The Home card shows `entries.prefix(5)`; one project can no longer
        // occupy five identical rows.
        #expect(entries.prefix(5).count == 1)
    }

    /// A media session and a project bundle are different rows even when their
    /// stored paths collide, and two Photos videos sharing one subtitle file
    /// stay two sessions.
    @Test func collapseKeepsDistinctIdentitiesApart() {
        let path = "/taption-test-root/Documents/clip.srt"
        let session = RecentProjectEntry(
            id: "a",
            displayName: "clip",
            path: path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .mediaSession,
            subtitlePath: path,
            photoLibraryVideoIdentifier: "photos-A"
        )
        let otherPhotoSession = RecentProjectEntry(
            id: "b",
            displayName: "clip",
            path: path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 2),
            sourceKind: .mediaSession,
            subtitlePath: path,
            photoLibraryVideoIdentifier: "photos-B"
        )
        let project = RecentProjectEntry(
            id: "c",
            displayName: "clip",
            path: path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 3),
            sourceKind: .finalierProject
        )

        #expect(
            RecentProjectStore.entryIdentity(for: session)
                != RecentProjectStore.entryIdentity(for: otherPhotoSession)
        )
        #expect(
            RecentProjectStore.entryIdentity(for: session)
                != RecentProjectStore.entryIdentity(for: project)
        )
        #expect(
            RecentProjectStore.entryIdentity(for: session)
                == RecentProjectStore.entryIdentity(
                    for: RecentProjectEntry(
                        id: "d",
                        displayName: "clip",
                        path: path,
                        bookmarkData: nil,
                        lastOpenedAt: Date(timeIntervalSince1970: 9),
                        sourceKind: .mediaSession,
                        subtitlePath: path,
                        photoLibraryVideoIdentifier: "photos-A"
                    )
                )
        )
    }

    @Test func mergeManagedProjectsAddsProjectFolderFilesAndPreservesExistingRecency() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let existingURL = directory.appending(path: "Existing.aissproj")
        let folderURL = directory.appending(path: "Folder Managed.aissproj")
        try "{}".write(to: existingURL, atomically: true, encoding: .utf8)
        try "{}".write(to: folderURL, atomically: true, encoding: .utf8)
        _ = store.recordProject(url: existingURL, now: Date(timeIntervalSince1970: 100))

        let entries = store.mergeManagedProjects([
            LocalAISSProjectFile(url: folderURL, modifiedAt: Date(timeIntervalSince1970: 50)),
            LocalAISSProjectFile(url: existingURL, modifiedAt: Date(timeIntervalSince1970: 1))
        ])

        #expect(entries.map(\.displayName) == ["Existing", "Folder Managed"])
        #expect(entries.map(\.sourceKind) == [.finalierProject, .finalierProject])
        #expect(entries.map(\.path) == [
            existingURL.standardizedFileURL.path,
            folderURL.standardizedFileURL.path
        ])
        #expect(store.load() == entries)
    }

    @Test func mergeManagedProjectsCollapsesDuplicateHistoryAndUsesPackageDateForNewPackages() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let projectURL = directory.appending(path: "Duplicate Safe.finalier", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: projectURL, withIntermediateDirectories: true)
        let freshURL = directory.appending(path: "Fresh.finalier", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: freshURL, withIntermediateDirectories: true)
        let path = projectURL.standardizedFileURL.path
        let duplicateEntries = [
            RecentProjectEntry(
                id: path,
                displayName: "Duplicate Safe",
                path: path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 2),
                sourceKind: .finalierProject
            ),
            RecentProjectEntry(
                id: path,
                displayName: "Duplicate Safe",
                path: path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 1),
                sourceKind: .finalierProject
            )
        ]
        let data = try JSONEncoder().encode(duplicateEntries)
        defaults.set(data, forKey: RecentProjectStore.defaultStorageKey)

        let entries = store.mergeManagedProjects([
            LocalAISSProjectFile(url: projectURL, modifiedAt: Date(timeIntervalSince1970: 3)),
            LocalAISSProjectFile(url: freshURL, modifiedAt: Date(timeIntervalSince1970: 3))
        ])

        #expect(entries.count == 2)
        #expect(entries.filter { $0.path == path }.count == 1)
        #expect(entries.first { $0.path == freshURL.standardizedFileURL.path }?.lastOpenedAt
            == Date(timeIntervalSince1970: 3))
    }

    @Test func recordMediaSessionUsesSubtitleAndPhotoIdentifierIdentity() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let subtitleURL = directory.appending(path: "Mixed Session.srt")
        try "1\n00:00:00,000 --> 00:00:01,000\nHello\n".write(to: subtitleURL, atomically: true, encoding: .utf8)

        _ = store.recordMediaSession(
            subtitleURL: subtitleURL,
            videoURL: nil,
            photoLibraryVideoIdentifier: "photos-A",
            displayName: "Mixed Session",
            autosaveContext: SubtitleAutosaveBackupContext(displayStem: "Mixed Session", rawIdentity: "A"),
            now: Date(timeIntervalSince1970: 1)
        )
        let entries = store.recordMediaSession(
            subtitleURL: subtitleURL,
            videoURL: nil,
            photoLibraryVideoIdentifier: "photos-B",
            displayName: "Mixed Session",
            autosaveContext: SubtitleAutosaveBackupContext(displayStem: "Mixed Session", rawIdentity: "B"),
            now: Date(timeIntervalSince1970: 2)
        )

        #expect(entries.count == 2)
        #expect(entries.map(\.sourceKind) == [.mediaSession, .mediaSession])
        #expect(entries.map(\.photoLibraryVideoIdentifier) == ["photos-B", "photos-A"])
        #expect(Set(entries.map(\.id)).count == 2)
        #expect(entries.allSatisfy { $0.path == subtitleURL.standardizedFileURL.path })
    }

    @Test func updateTemporarySaveMarksAndClearsMatchingAutosaveContext() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Temporary Sample.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let context = SubtitleAutosaveBackupContext(displayStem: "Temporary Sample", rawIdentity: projectURL.path)
        _ = store.recordProject(url: projectURL, autosaveContext: context)
        let savedAt = Date(timeIntervalSince1970: 1_777_777_777)

        var entries = store.updateTemporarySave(for: context, savedAt: savedAt)

        #expect(entries.first?.lastTemporarySaveAt == savedAt)
        #expect(entries.first?.lastTemporarySaveDisplayText != nil)

        entries = store.updateTemporarySave(for: context, savedAt: nil)

        #expect(entries.first?.lastTemporarySaveAt == nil)
    }

    @Test func metadataSurvivesRecentProjectRefreshAndTemporarySaveUpdates() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let projectURL = directory.appending(path: "Metadata Safe.fcpxml")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "Metadata Safe",
            rawIdentity: projectURL.path
        )
        let stored = RecentProjectEntry(
            id: "stored",
            displayName: "Metadata Safe",
            path: projectURL.standardizedFileURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject,
            autosaveContext: context,
            lastTemporarySaveAt: Date(timeIntervalSince1970: 2),
            subtitlePath: "/metadata/subtitles.srt",
            videoPath: "/metadata/video.mp4",
            thumbnailFrame: 42,
            photoLibraryVideoIdentifier: "photos-metadata",
            memo: "Keep this memo"
        )
        defaults.set(
            try JSONEncoder().encode([stored]),
            forKey: RecentProjectStore.defaultStorageKey
        )

        var refreshed = try #require(
            store.recordProject(
                url: projectURL,
                now: Date(timeIntervalSince1970: 3),
                sourceKind: .finalierProject
            ).first
        )
        assertMetadataIsPreserved(refreshed)

        refreshed = try #require(
            store.updateTemporarySave(
                for: context,
                savedAt: Date(timeIntervalSince1970: 4)
            ).first
        )
        assertMetadataIsPreserved(refreshed)

        refreshed = try #require(
            store.mergeManagedProjects([
                LocalAISSProjectFile(
                    url: projectURL,
                    modifiedAt: Date(timeIntervalSince1970: 5)
                )
            ]).first
        )
        assertMetadataIsPreserved(refreshed)

        let subtitleURL = directory.appending(path: "Metadata Safe.srt")
        try "1\n00:00:00,000 --> 00:00:01,000\nHello\n".write(
            to: subtitleURL,
            atomically: true,
            encoding: .utf8
        )
        let mediaStored = RecentProjectEntry(
            id: "media-stored",
            displayName: "Metadata Safe",
            path: subtitleURL.standardizedFileURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 6),
            sourceKind: .mediaSession,
            subtitlePath: subtitleURL.standardizedFileURL.path,
            thumbnailFrame: 73,
            photoLibraryVideoIdentifier: "photos-media",
            memo: "Keep media memo"
        )
        defaults.set(
            try JSONEncoder().encode([mediaStored]),
            forKey: RecentProjectStore.defaultStorageKey
        )

        let mediaRefreshed = try #require(
            store.recordMediaSession(
                subtitleURL: subtitleURL,
                videoURL: nil,
                photoLibraryVideoIdentifier: "photos-media",
                displayName: "Metadata Safe",
                autosaveContext: nil,
                now: Date(timeIntervalSince1970: 7)
            ).first
        )
        #expect(mediaRefreshed.thumbnailFrame == 73)
        #expect(mediaRefreshed.memo == "Keep media memo")
    }

    @Test func clearRemovesStoredRecentProjects() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Clear Recent.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        _ = store.recordProject(url: projectURL)

        let entries = store.clear()

        #expect(entries.isEmpty)
        #expect(store.load().isEmpty)
        #expect(defaults.data(forKey: RecentProjectStore.defaultStorageKey) == nil)
    }

    private func assertMetadataIsPreserved(_ entry: RecentProjectEntry) {
        #expect(entry.subtitlePath == "/metadata/subtitles.srt")
        #expect(entry.videoPath == "/metadata/video.mp4")
        #expect(entry.thumbnailFrame == 42)
        #expect(entry.photoLibraryVideoIdentifier == "photos-metadata")
        #expect(entry.memo == "Keep this memo")
    }

    @Test func loadDropsLegacyProjectEntriesWithoutBackwardCompatibility() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let data = try JSONSerialization.data(withJSONObject: [[
            "id": "/tmp/Legacy.aissproj",
            "displayName": "Legacy",
            "path": "/tmp/Legacy.aissproj",
            "lastOpenedAt": 0
        ]])
        defaults.set(data, forKey: RecentProjectStore.defaultStorageKey)

        let entries = RecentProjectStore(defaults: defaults).load()

        #expect(entries.isEmpty)
    }

    @Test func resolvedURLPrefersBookmarkWhenStoredPathIsOutdated() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Bookmark Sample.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        let recordedEntry = try #require(store.recordProject(url: projectURL).first)
        let mismatchedEntry = RecentProjectEntry(
            id: recordedEntry.id,
            displayName: recordedEntry.displayName,
            path: directory.appending(path: "Moved Elsewhere.aissproj").path,
            bookmarkData: recordedEntry.bookmarkData,
            lastOpenedAt: recordedEntry.lastOpenedAt
        )

        let resolved = store.resolvedURL(for: mismatchedEntry)
        let access = store.resolvedAccess(for: mismatchedEntry)
        defer { access.stopAccessingIfNeeded() }

        #expect(resolved.standardizedFileURL.path == projectURL.standardizedFileURL.path)
        #expect(access.url.standardizedFileURL.path == projectURL.standardizedFileURL.path)
        #expect(access.usedBookmark == true)
    }

    @Test func resolvedAccessRelocatesManagedProjectWithoutBookmark() throws {
        try assertManagedRelocation(bookmarkKind: .none)
    }

    @Test func resolvedAccessRelocatesManagedProjectWithInvalidBookmark() throws {
        try assertManagedRelocation(bookmarkKind: .invalid)
    }

    @Test func resolvedAccessRelocatesManagedProjectWithMissingOldContainerBookmark() throws {
        try assertManagedRelocation(bookmarkKind: .oldContainer)
    }

    @Test func resolvedAccessKeepsMissingExternalBookmarkSelectionWhenItDecodes() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml current managed/>".utf8).write(to: fixture.currentURL)
        let externalURL = fixture.baseURL.appendingPathComponent("external/Missing.fcpxml")
        try FileManager.default.createDirectory(at: externalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml external/>".utf8).write(to: externalURL)
        let bookmark = try externalURL.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        try FileManager.default.removeItem(at: externalURL)
        var isStale = false
        let decodedExternalURL = try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)

        let access = store.resolvedAccess(for: recentManagedEntry(path: fixture.oldURL.path, bookmarkData: bookmark))
        defer { access.stopAccessingIfNeeded() }

        if let decodedExternalURL {
            #expect(access.url.standardizedFileURL == decodedExternalURL.standardizedFileURL)
            #expect(access.usedBookmark == true)
        } else {
            #expect(access.url.standardizedFileURL == fixture.currentURL.standardizedFileURL)
            #expect(access.usedBookmark == false)
        }
    }

    @Test func resolvedAccessKeepsExistingExternalBookmarkSelection() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml current managed/>".utf8).write(to: fixture.currentURL)
        let externalURL = fixture.baseURL.appendingPathComponent("external/Existing.fcpxml")
        try FileManager.default.createDirectory(at: externalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml external/>".utf8).write(to: externalURL)
        let bookmark = try externalURL.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)

        let access = store.resolvedAccess(for: recentManagedEntry(path: fixture.oldURL.path, bookmarkData: bookmark))
        defer { access.stopAccessingIfNeeded() }

        #expect(access.url.standardizedFileURL == externalURL.standardizedFileURL)
        #expect(access.usedBookmark == true)
    }

    private enum ManagedBookmarkKind {
        case none
        case invalid
        case oldContainer
    }

    private func assertManagedRelocation(bookmarkKind: ManagedBookmarkKind) throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml current/>".utf8).write(to: fixture.currentURL)

        var bookmarkData: Data?
        switch bookmarkKind {
        case .none:
            bookmarkData = nil
        case .invalid:
            bookmarkData = Data([0x01, 0x02, 0x03])
        case .oldContainer:
            try FileManager.default.createDirectory(at: fixture.oldURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("<fcpxml old/>".utf8).write(to: fixture.oldURL)
            bookmarkData = try fixture.oldURL.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
            try FileManager.default.removeItem(at: fixture.oldURL)
        }

        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let access = store.resolvedAccess(for: recentManagedEntry(path: fixture.oldURL.path, bookmarkData: bookmarkData))
        defer { access.stopAccessingIfNeeded() }

        #expect(access.url.standardizedFileURL == fixture.currentURL.standardizedFileURL)
        #expect(access.usedBookmark == false)
    }

    @Test func resolvedAccessDoesNotRelocateByBasenameAtAnotherRelativePath() throws {
        let fixture = try makeManagedContainerFixture(relativePath: "Original/IMG_1348.fcpxml")
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        let decoy = fixture.currentRoot.appendingPathComponent("Decoy/IMG_1348.fcpxml")
        try FileManager.default.createDirectory(at: decoy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml decoy/>".utf8).write(to: decoy)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)

        let access = store.resolvedAccess(for: recentManagedEntry(path: fixture.oldURL.path))
        defer { access.stopAccessingIfNeeded() }

        #expect(access.url.standardizedFileURL == fixture.oldURL.standardizedFileURL)
        #expect(access.url.standardizedFileURL != decoy.standardizedFileURL)
    }

    @Test func resolvedAccessRejectsManagedProjectSymlinkEscape() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        let outside = fixture.baseURL.appendingPathComponent("outside.fcpxml")
        try Data("<fcpxml outside/>".utf8).write(to: outside)
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: fixture.currentURL, withDestinationURL: outside)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)

        let access = store.resolvedAccess(for: recentManagedEntry(path: fixture.oldURL.path))
        defer { access.stopAccessingIfNeeded() }

        #expect(access.url.standardizedFileURL == fixture.oldURL.standardizedFileURL)
    }

    @Test func recordProjectCollapsesOnlyExistingRelocatedTargetAndPreservesHistoryIdentityAndMetadata() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml/>".utf8).write(to: fixture.currentURL)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let originalID = "\(fixture.oldURL.path)|opened:1000000"
        let original = RecentProjectEntry(
            id: originalID, displayName: "IMG_1348", path: fixture.oldURL.path,
            bookmarkData: nil, lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject, subtitlePath: "/metadata/captions.srt",
            videoPath: "/metadata/source.mov", thumbnailFrame: 12, memo: "retain me"
        )
        defaults.set(try JSONEncoder().encode([original]), forKey: RecentProjectStore.defaultStorageKey)

        let entries = store.recordProject(url: fixture.currentURL, now: Date(timeIntervalSince1970: 2))

        #expect(entries.count == 1)
        #expect(entries.first?.path == fixture.currentURL.standardizedFileURL.path)
        #expect(entries.first?.id == "\(fixture.oldURL.path)|opened:2000000")
        #expect(entries.first?.subtitlePath == "/metadata/captions.srt")
        #expect(entries.first?.videoPath == "/metadata/source.mov")
        #expect(entries.first?.thumbnailFrame == 12)
        #expect(entries.first?.memo == "retain me")
        #expect(store.load() == entries)
    }

    @Test func mergeManagedProjectsPreservesRelocatedRowIDAndMetadata() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml/>".utf8).write(to: fixture.currentURL)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, storageKey: suiteName, managedProjectDirectoryURL: fixture.currentRoot)
        let original = RecentProjectEntry(
            id: "\(fixture.oldURL.path)|opened:1000000", displayName: "IMG_1348",
            path: fixture.oldURL.path, bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1), sourceKind: .finalierProject,
            subtitlePath: "/metadata/captions.srt", memo: "retain me"
        )
        defaults.set(try JSONEncoder().encode([original]), forKey: suiteName)

        let entries = store.mergeManagedProjects([
            LocalAISSProjectFile(url: fixture.currentURL, modifiedAt: Date(timeIntervalSince1970: 3))
        ])

        #expect(entries.count == 1)
        #expect(entries.first?.path == fixture.currentURL.standardizedFileURL.path)
        #expect(entries.first?.id == original.id)
        #expect(entries.first?.subtitlePath == "/metadata/captions.srt")
        #expect(entries.first?.memo == "retain me")
        #expect(store.load() == entries)
    }

    @Test func managedDeletionMatchesOnlyProvenRelocatedCurrentTarget() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml/>".utf8).write(to: fixture.currentURL)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, storageKey: suiteName, managedProjectDirectoryURL: fixture.currentRoot)
        let oldEntry = recentManagedEntry(path: fixture.oldURL.path)
        defaults.set(try JSONEncoder().encode([oldEntry]), forKey: suiteName)
        let currentEntry = recentManagedEntry(path: fixture.currentURL.path)

        #expect(store.matchingManagedProjectEntryIDs(for: currentEntry) == Set([oldEntry.id]))
    }

    @Test func existingOldManagedPathIsNotRelocatedOrMerged() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.oldURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml old/>".utf8).write(to: fixture.oldURL)
        try Data("<fcpxml current/>".utf8).write(to: fixture.currentURL)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let oldEntry = recentManagedEntry(path: fixture.oldURL.path, openedAt: 1)
        defaults.set(try JSONEncoder().encode([oldEntry]), forKey: RecentProjectStore.defaultStorageKey)

        let oldAccess = store.resolvedAccess(for: oldEntry)
        defer { oldAccess.stopAccessingIfNeeded() }
        #expect(oldAccess.url.standardizedFileURL == fixture.oldURL.standardizedFileURL)
        #expect(oldAccess.usedBookmark == false)

        let entries = store.recordProject(url: fixture.currentURL, now: Date(timeIntervalSince1970: 2))
        #expect(entries.count == 2)
        #expect(Set(entries.map(\.path)) == Set([fixture.oldURL.path, fixture.currentURL.path]))
        let currentEntry = try #require(entries.first { $0.path == fixture.currentURL.path })
        #expect(store.matchingManagedProjectEntryIDs(for: currentEntry) == Set([currentEntry.id]))
    }

    @Test func externalBookmarkOnOldManagedPathDoesNotMergeCurrentProjectHistory() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml current/>".utf8).write(to: fixture.currentURL)
        let externalURL = fixture.baseURL.appendingPathComponent("external/Selected.fcpxml")
        try FileManager.default.createDirectory(at: externalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml external/>".utf8).write(to: externalURL)
        let externalBookmark = try externalURL.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let externalEntry = RecentProjectEntry(
            id: "external-managed-old", displayName: "External selected",
            path: fixture.oldURL.path, bookmarkData: externalBookmark,
            lastOpenedAt: Date(timeIntervalSince1970: 1), sourceKind: .finalierProject,
            memo: "keep external metadata"
        )
        defaults.set(try JSONEncoder().encode([externalEntry]), forKey: RecentProjectStore.defaultStorageKey)

        #expect(store.resolvedURL(for: externalEntry).standardizedFileURL == externalURL.standardizedFileURL)
        let recorded = store.recordProject(url: fixture.currentURL, now: Date(timeIntervalSince1970: 2))
        #expect(recorded.count == 2)
        #expect(recorded.first(where: { $0.id == externalEntry.id })?.memo == "keep external metadata")
        #expect(recorded.first(where: { $0.path == fixture.currentURL.path })?.memo == nil)
        let currentEntry = try #require(recorded.first { $0.path == fixture.currentURL.path })
        #expect(store.matchingManagedProjectEntryIDs(for: currentEntry) == Set([currentEntry.id]))

        let merged = store.mergeManagedProjects([
            LocalAISSProjectFile(url: fixture.currentURL, modifiedAt: Date(timeIntervalSince1970: 3))
        ])
        #expect(merged.count == 2)
        #expect(merged.first(where: { $0.id == externalEntry.id })?.memo == "keep external metadata")
        #expect(merged.first(where: { $0.path == fixture.currentURL.path })?.memo == nil)
    }

    @Test func externalBookmarkOnCurrentPathBlocksReverseRelocationIdentityAndDeletion() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml current/>".utf8).write(to: fixture.currentURL)
        let externalURL = fixture.baseURL.appendingPathComponent("external/Selected.fcpxml")
        try FileManager.default.createDirectory(at: externalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml external/>".utf8).write(to: externalURL)
        let externalBookmark = try externalURL.bookmarkData(options: [.minimalBookmark], includingResourceValuesForKeys: nil, relativeTo: nil)
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let externalEntry = RecentProjectEntry(
            id: "external-current", displayName: "External selected",
            path: fixture.currentURL.path, bookmarkData: externalBookmark,
            lastOpenedAt: Date(timeIntervalSince1970: 1), sourceKind: .finalierProject,
            memo: "keep external metadata"
        )
        defaults.set(try JSONEncoder().encode([externalEntry]), forKey: RecentProjectStore.defaultStorageKey)

        let recorded = store.recordProject(url: fixture.oldURL, now: Date(timeIntervalSince1970: 2))
        #expect(recorded.count == 2)
        #expect(recorded.first(where: { $0.id == externalEntry.id })?.memo == "keep external metadata")
        #expect(recorded.first(where: { $0.path == fixture.oldURL.path })?.memo == nil)
        let oldEntry = try #require(recorded.first { $0.path == fixture.oldURL.path })
        #expect(store.matchingManagedProjectEntryIDs(for: oldEntry) == Set([oldEntry.id]))
    }

    @Test func recordProjectPreservesHistoryMetadataWhenRecordingDecodedExternalBookmarkURL() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        try FileManager.default.createDirectory(at: fixture.currentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml managed current/>".utf8).write(to: fixture.currentURL)
        let externalURL = fixture.baseURL.appendingPathComponent("external/Selected.fcpxml")
        try FileManager.default.createDirectory(at: externalURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("<fcpxml selected external/>".utf8).write(to: externalURL)
        let externalBookmark = try externalURL.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        var bookmarkWasStale = false
        let decodedExternalURL = try #require(try? URL(
            resolvingBookmarkData: externalBookmark,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &bookmarkWasStale
        ))
        #expect(decodedExternalURL.standardizedFileURL == externalURL.standardizedFileURL)

        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        let openedAt = Date(timeIntervalSince1970: 1)
        let temporarySaveAt = Date(timeIntervalSince1970: 1.5)
        let autosaveContext = SubtitleAutosaveBackupContext(
            displayStem: "Selected External",
            rawIdentity: "managed-history-identity"
        )
        let original = RecentProjectEntry(
            id: "managed-history-identity|opened:1000000",
            displayName: "Selected External",
            path: fixture.oldURL.path,
            bookmarkData: externalBookmark,
            lastOpenedAt: openedAt,
            sourceKind: .finalierProject,
            autosaveContext: autosaveContext,
            lastTemporarySaveAt: temporarySaveAt,
            subtitlePath: "/metadata/captions.srt",
            videoPath: "/metadata/source.mov",
            thumbnailFrame: 27,
            memo: "retain external history"
        )
        defaults.set(try JSONEncoder().encode([original]), forKey: RecentProjectStore.defaultStorageKey)
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(FileManager.default.fileExists(atPath: fixture.currentURL.path))

        let entries = store.recordProject(
            url: decodedExternalURL,
            now: Date(timeIntervalSince1970: 2),
            sourceKind: .finalierProject
        )

        #expect(entries.count == 1)
        let recorded = try #require(entries.first)
        #expect(recorded.path == externalURL.standardizedFileURL.path)
        #expect(recorded.id == "managed-history-identity|opened:2000000")
        #expect(recorded.autosaveContext == autosaveContext)
        #expect(recorded.lastTemporarySaveAt == temporarySaveAt)
        #expect(recorded.subtitlePath == "/metadata/captions.srt")
        #expect(recorded.videoPath == "/metadata/source.mov")
        #expect(recorded.thumbnailFrame == 27)
        #expect(recorded.memo == "retain external history")
        #expect(store.resolvedURL(for: recorded).standardizedFileURL == externalURL.standardizedFileURL)
    }

    @Test func missingCurrentManagedTargetDoesNotMergeContainerPaths() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)
        defaults.set(try JSONEncoder().encode([
            recentManagedEntry(path: fixture.oldURL.path, openedAt: 1),
            recentManagedEntry(path: fixture.currentURL.path, openedAt: 2)
        ]), forKey: RecentProjectStore.defaultStorageKey)

        #expect(store.load().count == 2)
    }

    @Test func relocatedDeduplicationKeepsDifferentCollectionGroupIDs() throws {
        let fixture = try makeManagedContainerFixture()
        defer { try? FileManager.default.removeItem(at: fixture.baseURL) }
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let groups = [UUID(), UUID()].map { id in
            RecentProjectEntry(
                id: "collection:\(id.uuidString)", displayName: "Same name",
                path: fixture.currentURL.path, bookmarkData: nil,
                lastOpenedAt: Date(), sourceKind: .collectionProject
            )
        }
        defaults.set(try JSONEncoder().encode(groups), forKey: RecentProjectStore.defaultStorageKey)
        let store = RecentProjectStore(defaults: defaults, managedProjectDirectoryURL: fixture.currentRoot)

        #expect(Set(store.load().map(\.id)) == Set(groups.map(\.id)))
    }

    private struct ManagedContainerFixture {
        let baseURL: URL
        let currentRoot: URL
        let oldURL: URL
        let currentURL: URL
    }

    private func makeManagedContainerFixture(relativePath: String = "IMG_1348/IMG_1348.fcpxml") throws -> ManagedContainerFixture {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("RecentProjectRelocation-\(UUID().uuidString)", isDirectory: true)
        let applicationParent = base.appendingPathComponent("var/mobile/Containers/Data/Application", isDirectory: true)
        try FileManager.default.createDirectory(at: applicationParent, withIntermediateDirectories: true)
        let oldRoot = applicationParent.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents/project", isDirectory: true)
        let currentRoot = applicationParent.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("Documents/project", isDirectory: true)
        return ManagedContainerFixture(
            baseURL: base, currentRoot: currentRoot,
            oldURL: oldRoot.appendingPathComponent(relativePath),
            currentURL: currentRoot.appendingPathComponent(relativePath)
        )
    }

    private func recentManagedEntry(path: String, bookmarkData: Data? = nil, openedAt: TimeInterval = 1) -> RecentProjectEntry {
        RecentProjectEntry(
            id: "\(path)|opened:\(Int64(openedAt * 1_000_000))",
            displayName: "IMG_1348", path: path, bookmarkData: bookmarkData,
            lastOpenedAt: Date(timeIntervalSince1970: openedAt), sourceKind: .finalierProject
        )
    }

    @Test func managedDeletionPurgesPathSymlinkAndBookmarkAliasesButKeepsUnrelatedRows() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let projectFolder = root.appending(path: "Same Name", directoryHint: .isDirectory)
        let projectURL = projectFolder.appending(path: "Same Name.fcpxml")
        let aliasURL = root.appending(path: "project-alias.fcpxml")
        let unrelatedFolder = root.appending(path: "Copy", directoryHint: .isDirectory)
        let unrelatedURL = unrelatedFolder.appending(path: "Copy.fcpxml")
        try FileManager.default.createDirectory(at: projectFolder, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: unrelatedFolder, withIntermediateDirectories: true)
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        try "{}".write(to: unrelatedURL, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: aliasURL, withDestinationURL: projectURL)
        defer { try? FileManager.default.removeItem(at: root) }

        let recorded = try #require(store.recordProject(url: projectURL).first)
        let entries = [
            recorded,
            RecentProjectEntry(
                id: "symlink",
                displayName: "Same Name",
                path: aliasURL.path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 2),
                sourceKind: .finalierProject
            ),
            RecentProjectEntry(
                id: "bookmark",
                displayName: "Renamed History",
                path: root.appending(path: "Old Name.fcpxml").path,
                bookmarkData: recorded.bookmarkData,
                lastOpenedAt: Date(timeIntervalSince1970: 3),
                sourceKind: .finalierProject
            ),
            RecentProjectEntry(
                id: "unrelated",
                displayName: "Same Name",
                path: unrelatedURL.path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 4),
                sourceKind: .finalierProject
            ),
            RecentProjectEntry(
                id: "media-session",
                displayName: "Same Name",
                path: projectURL.path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 5),
                sourceKind: .mediaSession,
                subtitlePath: projectURL.path,
                videoPath: root.appending(path: "video.mp4").path
            )
        ]
        defaults.set(
            try JSONEncoder().encode(entries),
            forKey: RecentProjectStore.defaultStorageKey
        )
        let browserEntry = RecentProjectEntry(
            id: projectURL.path,
            displayName: "Same Name",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(),
            sourceKind: .finalierProject
        )

        let matchingIDs = store.matchingManagedProjectEntryIDs(for: browserEntry)
        #expect(matchingIDs == Set([recorded.id, "symlink", "bookmark"]))

        let remaining = store.removeProjects(ids: matchingIDs)
        #expect(Set(remaining.map(\.id)) == Set(["unrelated", "media-session"]))
        #expect(RecentProjectStore(defaults: defaults).load() == remaining)
    }

    @Test func folderBackedIdentityMatchesItsCanonicalProjectFile() {
        let store = RecentProjectStore()
        let folderURL = URL(fileURLWithPath: "/taption-test-root/project/Folder Project")
        let fileURL = folderURL.appending(path: "Folder Project.fcpxml")
        let folderEntry = RecentProjectEntry(
            id: "folder",
            displayName: "Folder Project",
            path: folderURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(),
            sourceKind: .finalierProject
        )
        let fileEntry = RecentProjectEntry(
            id: "file",
            displayName: "Folder Project",
            path: fileURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(),
            sourceKind: .finalierProject
        )

        #expect(
            store.canonicalProjectIdentity(for: folderEntry)
                .matches(store.canonicalProjectIdentity(for: fileEntry))
        )
    }

    @Test func mediaSessionVideoRebasesOnlyItsSiblingAfterSubtitleBookmarkMoves() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("recent-video-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let old = root.appendingPathComponent("old-app/KEY011E397")
        let current = root.appendingPathComponent("current-app/KEY011E397")
        try FileManager.default.createDirectory(at: current, withIntermediateDirectories: true)
        let subtitle = current.appendingPathComponent("keyboard.srt")
        let companion = current.appendingPathComponent("keyboard.mov")
        try Data("1".utf8).write(to: subtitle)
        try Data("video".utf8).write(to: companion)

        #expect(RecentMediaSessionVideoRecovery.availableURL(
            storedVideoPath: old.appendingPathComponent("keyboard.mov").path,
            storedSubtitlePath: old.appendingPathComponent("keyboard.srt").path,
            resolvedSubtitleURL: subtitle
        ) == companion)
        #expect(RecentMediaSessionVideoRecovery.availableURL(
            storedVideoPath: root.appendingPathComponent("other-app/keyboard.mov").path,
            storedSubtitlePath: old.appendingPathComponent("keyboard.srt").path,
            resolvedSubtitleURL: subtitle
        ) == nil)
        #expect(RecentMediaSessionVideoRecovery.availableURL(
            storedVideoPath: old.appendingPathComponent("keyboard.mov").path,
            storedSubtitlePath: old.appendingPathComponent("keyboard.srt").path,
            resolvedSubtitleURL: root.appendingPathComponent("unrelated/keyboard.srt")
        ) == nil)
    }

    @Test func rowsOfRemovedProjectFormatsAreDroppedWithoutLosingValidRows() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = "recents.lossy"
        let store = RecentProjectStore(defaults: defaults, storageKey: key)
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: "Valid \(UUID().uuidString).finalier", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: projectURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: projectURL) }
        let valid = try #require(store.recordProject(url: projectURL, now: Date(timeIntervalSince1970: 50)).first)

        // Persisted rows written by the removed `.aissproj` / FCPXML formats.
        var rows = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode([valid])) as? [[String: Any]]
        )
        for (index, kind) in ["aissProject", "fcpxmlProject"].enumerated() {
            rows.append([
                "id": "legacy-\(index)",
                "displayName": "Legacy \(index)",
                "path": "/tmp/legacy-\(index)",
                "lastOpenedAt": 100.0 + Double(index),
                "sourceKind": kind
            ])
        }
        defaults.set(try JSONSerialization.data(withJSONObject: rows), forKey: key)
        defaults.set(try JSONSerialization.data(withJSONObject: rows), forKey: key + ".collections")

        let reloaded = RecentProjectStore(defaults: defaults, storageKey: key)
        #expect(reloaded.load().map(\.id) == [valid.id])
        #expect(reloaded.load().first?.sourceKind == .finalierProject)
        #expect(reloaded.collectionProjects().isEmpty)
    }
}
