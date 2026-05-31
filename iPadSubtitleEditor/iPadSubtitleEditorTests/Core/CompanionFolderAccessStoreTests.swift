import Foundation
import Testing
@testable import iPadSubtitleEditor

struct CompanionFolderAccessStoreTests {
    @Test func recordFolderKeepsLatestFirstDeduplicatesAndCaps() throws {
        let suiteName = "CompanionFolderAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = CompanionFolderAccessStore(defaults: defaults, limit: 2)

        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let folder0 = root.appending(path: "Folder 0", directoryHint: .isDirectory)
        let folder1 = root.appending(path: "Folder 1", directoryHint: .isDirectory)
        let folder2 = root.appending(path: "Folder 2", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder0, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder1, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder2, withIntermediateDirectories: true)

        _ = store.recordFolder(url: folder0, now: Date(timeIntervalSince1970: 0))
        _ = store.recordFolder(url: folder1, now: Date(timeIntervalSince1970: 1))
        var entries = store.recordFolder(url: folder2, now: Date(timeIntervalSince1970: 2))

        #expect(entries.map(\.displayName) == ["Folder 2", "Folder 1"])

        entries = store.recordFolder(url: folder1, now: Date(timeIntervalSince1970: 100))
        #expect(entries.map(\.displayName) == ["Folder 1", "Folder 2"])
        #expect(entries.filter { $0.path == folder1.standardizedFileURL.path }.count == 1)
    }

    @Test func resolvedAccessesPreferBookmarkWhenStoredPathChanges() throws {
        let suiteName = "CompanionFolderAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = CompanionFolderAccessStore(defaults: defaults)

        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let folder = root.appending(path: "Captions", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let recorded = try #require(store.recordFolder(url: folder).first)
        let shifted = CompanionFolderAccessEntry(
            id: recorded.id,
            path: root.appending(path: "Moved", directoryHint: .isDirectory).path,
            bookmarkData: recorded.bookmarkData,
            lastGrantedAt: recorded.lastGrantedAt
        )

        let encoded = try JSONEncoder().encode([shifted])
        defaults.set(encoded, forKey: CompanionFolderAccessStore.defaultStorageKey)

        let resolved = try #require(CompanionFolderAccessStore(defaults: defaults).resolvedAccesses().first)
        defer { resolved.stopAccessingIfNeeded() }

        #expect(resolved.url.standardizedFileURL.path == folder.standardizedFileURL.path)
    }

    @Test func recordFolderKeepsSelectedDirectoryWhenURLLacksDirectoryHint() throws {
        let suiteName = "CompanionFolderAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = CompanionFolderAccessStore(defaults: defaults)

        let root = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let folder = root.appending(path: "SelectedFolder", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let folderWithoutDirectoryHint = URL(fileURLWithPath: folder.path, isDirectory: false)
        let recorded = try #require(store.recordFolder(url: folderWithoutDirectoryHint).first)

        #expect(recorded.path == folder.standardizedFileURL.path)
    }
}
