import Foundation
import Testing
@testable import Taption

struct NLESourceAccessStoreTests {
    @Test func recordSourceKeepsLatestFirstDeduplicatesBySourceKeyAndCaps() throws {
        let suiteName = "NLESourceAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = NLESourceAccessStore(defaults: defaults, limit: 2)

        let root = try makeNLESourceAccessTestRoot()
        let first = try makeNLESourceAccessTestFile(root: root, name: "First.mov")
        let second = try makeNLESourceAccessTestFile(root: root, name: "Second.mov")
        let third = try makeNLESourceAccessTestFile(root: root, name: "Third.mov")

        _ = store.recordSource(url: first, now: Date(timeIntervalSince1970: 0))
        _ = store.recordSource(url: second, now: Date(timeIntervalSince1970: 1))
        var entries = store.recordSource(url: third, now: Date(timeIntervalSince1970: 2))

        #expect(entries.map(\.displayName) == ["Third.mov", "Second.mov"])

        entries = store.recordSource(url: second, now: Date(timeIntervalSince1970: 100))
        #expect(entries.map(\.displayName) == ["Second.mov", "Third.mov"])
        #expect(entries.filter { $0.id == NLESourceAccessStore.sourceKey(for: second) }.count == 1)
    }

    @Test func recordSourceIgnoresPhotoLibrarySourceURL() throws {
        let suiteName = "NLESourceAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = NLESourceAccessStore(defaults: defaults)

        _ = store.recordSource(url: try #require(URL(string: "ph://photo-local-id")))

        #expect(store.load().isEmpty)
    }

    @Test func normalizedSourceKeyMatchesCurrentSecurityScopeKeyContract() throws {
        let url = URL(fileURLWithPath: "/tmp/Taption Source/Clip A.MOV")
        let expectedKey = url.standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()

        #expect(NLESourceAccessStore.sourceKey(for: url) == expectedKey)
    }

    @Test func resolvedURLFallsBackToStoredPathWhenBookmarkMissing() throws {
        let suiteName = "NLESourceAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = NLESourceAccessStore(defaults: defaults)

        let root = try makeNLESourceAccessTestRoot()
        let source = try makeNLESourceAccessTestFile(root: root, name: "Stored.mov")
        let sourceKey = NLESourceAccessStore.sourceKey(for: source)
        let entry = NLESourceAccessEntry(
            id: sourceKey,
            path: source.path,
            bookmarkData: nil,
            lastGrantedAt: Date(timeIntervalSince1970: 0)
        )
        defaults.set(try JSONEncoder().encode([entry]), forKey: NLESourceAccessStore.defaultStorageKey)

        #expect(store.resolvedURL(forSourceKey: sourceKey)?.standardizedFileURL.path == source.standardizedFileURL.path)
    }

    @Test func resolvedAccessPrefersBookmarkWhenStoredPathChanges() throws {
        let suiteName = "NLESourceAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = NLESourceAccessStore(defaults: defaults)

        let root = try makeNLESourceAccessTestRoot()
        let source = try makeNLESourceAccessTestFile(root: root, name: "Current.mov")
        let recorded = try #require(store.recordSource(url: source).first)
        let shifted = NLESourceAccessEntry(
            id: recorded.id,
            path: root.appending(path: "Moved.mov", directoryHint: .notDirectory).path,
            bookmarkData: recorded.bookmarkData,
            lastGrantedAt: recorded.lastGrantedAt
        )
        defaults.set(try JSONEncoder().encode([shifted]), forKey: NLESourceAccessStore.defaultStorageKey)

        let resolved = try #require(store.resolvedAccess(forSourceKey: recorded.id))
        defer { resolved.stopAccessingIfNeeded() }

        #expect(resolved.usedBookmark)
        #expect(resolved.url.standardizedFileURL.path == source.standardizedFileURL.path)
    }

    @Test func removeAndPruneUseNormalizedSourceKeys() throws {
        let suiteName = "NLESourceAccessStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = NLESourceAccessStore(defaults: defaults)

        let root = try makeNLESourceAccessTestRoot()
        let first = try makeNLESourceAccessTestFile(root: root, name: "First.mov")
        let second = try makeNLESourceAccessTestFile(root: root, name: "Second.mov")
        _ = store.recordSource(url: first, now: Date(timeIntervalSince1970: 0))
        _ = store.recordSource(url: second, now: Date(timeIntervalSince1970: 1))

        var entries = store.removeSource(id: NLESourceAccessStore.sourceKey(for: first).uppercased())
        #expect(entries.map(\.id) == [NLESourceAccessStore.sourceKey(for: second)])

        _ = store.recordSource(url: first, now: Date(timeIntervalSince1970: 2))
        entries = store.pruneSources(keeping: [NLESourceAccessStore.sourceKey(for: first).uppercased()])
        #expect(entries.map(\.id) == [NLESourceAccessStore.sourceKey(for: first)])
    }
}

private func makeNLESourceAccessTestRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "NLESourceAccessStoreTests", directoryHint: .isDirectory)
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

private func makeNLESourceAccessTestFile(root: URL, name: String) throws -> URL {
    let url = root.appending(path: name, directoryHint: .notDirectory)
    try Data(name.utf8).write(to: url)
    return url.standardizedFileURL
}
