import Foundation

nonisolated struct RecentProjectEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let displayName: String
    let path: String
    let bookmarkData: Data?
    let lastOpenedAt: Date

    var folderDisplayName: String {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        return parent.isEmpty ? path : parent
    }
}

struct ResolvedRecentProjectAccess {
    let url: URL
    let didAccessSecurityScope: Bool
    let usedBookmark: Bool
    let bookmarkWasStale: Bool

    func stopAccessingIfNeeded() {
        guard didAccessSecurityScope else { return }
        url.stopAccessingSecurityScopedResource()
    }
}

struct RecentProjectStore {
    static let defaultStorageKey = "easy_caption.recent_projects.v1"
    static let defaultLimit = 10

    private let defaults: UserDefaults
    private let storageKey: String
    private let limit: Int

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "easy_caption.recent_projects.v1",
        limit: Int = 10
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.limit = max(1, limit)
    }

    func load() -> [RecentProjectEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([RecentProjectEntry].self, from: data) else {
            return []
        }
        return normalized(entries)
    }

    @discardableResult
    func recordProject(url: URL, now: Date = Date()) -> [RecentProjectEntry] {
        let path = normalizedPath(for: url)
        guard !path.isEmpty else { return load() }

        let entry = RecentProjectEntry(
            id: path,
            displayName: url.deletingPathExtension().lastPathComponent,
            path: path,
            bookmarkData: makeBookmarkData(for: url),
            lastOpenedAt: now
        )
        let updated = normalized([entry] + load().filter { $0.id != entry.id })
        save(updated)
        return updated
    }

    @discardableResult
    func removeProject(id: String) -> [RecentProjectEntry] {
        let updated = load().filter { $0.id != id }
        save(updated)
        return updated
    }

    func resolvedURL(for entry: RecentProjectEntry) -> URL {
        resolveBookmark(for: entry)?.url ?? storedURL(for: entry)
    }

    func resolvedAccess(for entry: RecentProjectEntry) -> ResolvedRecentProjectAccess {
        let bookmarkResolution = resolveBookmark(for: entry)
        let url = bookmarkResolution?.url ?? storedURL(for: entry)
        let didAccessSecurityScope = url.startAccessingSecurityScopedResource()
        return ResolvedRecentProjectAccess(
            url: url,
            didAccessSecurityScope: didAccessSecurityScope,
            usedBookmark: bookmarkResolution != nil,
            bookmarkWasStale: bookmarkResolution?.isStale ?? false
        )
    }

    private func save(_ entries: [RecentProjectEntry]) {
        guard let data = try? JSONEncoder().encode(normalized(entries)) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func normalized(_ entries: [RecentProjectEntry]) -> [RecentProjectEntry] {
        var seen = Set<String>()
        return entries
            .sorted { lhs, rhs in
                lhs.lastOpenedAt > rhs.lastOpenedAt
            }
            .filter { entry in
                guard !seen.contains(entry.id) else { return false }
                seen.insert(entry.id)
                return true
            }
            .prefix(limit)
            .map { $0 }
    }

    private func makeBookmarkData(for url: URL) -> Data? {
        return try? url.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    private func normalizedPath(for url: URL) -> String {
        url.standardizedFileURL.path
    }

    private func storedURL(for entry: RecentProjectEntry) -> URL {
        URL(fileURLWithPath: entry.path).standardizedFileURL
    }

    private func resolveBookmark(for entry: RecentProjectEntry) -> ResolvedBookmark? {
        guard let bookmarkData = entry.bookmarkData else { return nil }

        var isStale = false
        guard let resolved = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }

        return ResolvedBookmark(url: resolved.standardizedFileURL, isStale: isStale)
    }
}

private struct ResolvedBookmark {
    let url: URL
    let isStale: Bool
}
