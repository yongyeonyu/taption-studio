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

    @Test func recordProjectKeepsChronologicalHistoryForSameProjectFile() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults, limit: 5)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let projectURL = directory.appending(path: "Repeat History.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        _ = store.recordProject(url: projectURL, now: Date(timeIntervalSince1970: 1))
        let entries = store.recordProject(url: projectURL, now: Date(timeIntervalSince1970: 2))

        #expect(entries.count == 2)
        #expect(entries.map(\.path) == [
            projectURL.standardizedFileURL.path,
            projectURL.standardizedFileURL.path
        ])
        #expect(Set(entries.map(\.id)).count == 2)
        #expect(entries.map(\.lastOpenedAt) == [
            Date(timeIntervalSince1970: 2),
            Date(timeIntervalSince1970: 1)
        ])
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
        #expect(entries.map(\.sourceKind) == [.aissProject, .aissProject])
        #expect(entries.map(\.path) == [
            existingURL.standardizedFileURL.path,
            folderURL.standardizedFileURL.path
        ])
        #expect(store.load() == entries)
    }

    @Test func mergeManagedProjectsToleratesDuplicateStoredIDsWithoutRefreshingRecency() throws {
        let suiteName = "RecentProjectStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let projectURL = directory.appending(path: "Duplicate Safe.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let path = projectURL.standardizedFileURL.path
        let duplicateEntries = [
            RecentProjectEntry(
                id: path,
                displayName: "Duplicate Safe",
                path: path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 2)
            ),
            RecentProjectEntry(
                id: path,
                displayName: "Duplicate Safe",
                path: path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 1)
            )
        ]
        let data = try JSONEncoder().encode(duplicateEntries)
        defaults.set(data, forKey: RecentProjectStore.defaultStorageKey)

        let entries = store.mergeManagedProjects([
            LocalAISSProjectFile(url: projectURL, modifiedAt: Date(timeIntervalSince1970: 3))
        ])

        #expect(entries.count == 1)
        #expect(entries.first?.path == path)
        #expect(entries.first?.lastOpenedAt == Date(timeIntervalSince1970: 2))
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

    @Test func loadDefaultsLegacyEntriesToAISSProjectKind() throws {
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

        #expect(entries.count == 1)
        #expect(entries[0].sourceKind == .aissProject)
        #expect(entries[0].subtitlePath == nil)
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
}
