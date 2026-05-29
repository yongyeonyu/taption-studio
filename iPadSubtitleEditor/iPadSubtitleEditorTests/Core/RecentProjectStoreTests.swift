import Foundation
import Testing
@testable import iPadSubtitleEditor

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
