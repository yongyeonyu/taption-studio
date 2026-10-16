import Foundation

nonisolated struct NLESourceAccessEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let path: String
    let bookmarkData: Data?
    let lastGrantedAt: Date

    var sourceKey: String {
        id
    }

    var displayName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

struct ResolvedNLESourceAccess {
    let sourceKey: String
    let url: URL
    let didAccessSecurityScope: Bool
    let usedBookmark: Bool
    let bookmarkWasStale: Bool

    func stopAccessingIfNeeded() {
        guard didAccessSecurityScope else { return }
        url.stopAccessingSecurityScopedResource()
    }
}

nonisolated struct NLESourceAccessStore {
    static let defaultStorageKey = "taption.nle_source_access.v1"
    static let defaultLimit = 200

    private let defaults: UserDefaults
    private let storageKey: String
    private let limit: Int

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = defaultStorageKey,
        limit: Int = defaultLimit
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.limit = max(1, limit)
    }

    func load() -> [NLESourceAccessEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([NLESourceAccessEntry].self, from: data) else {
            return []
        }
        return normalized(entries)
    }

    @discardableResult
    func recordSource(
        url: URL,
        sourceKey: String? = nil,
        now: Date = Date()
    ) -> [NLESourceAccessEntry] {
        guard url.isFileURL else { return load() }
        let sourceURL = url.standardizedFileURL
        let resolvedSourceKey = sourceKey ?? Self.sourceKey(for: sourceURL)
        guard !resolvedSourceKey.isEmpty else { return load() }

        let entry = NLESourceAccessEntry(
            id: resolvedSourceKey,
            path: sourceURL.path,
            bookmarkData: makeBookmarkData(for: sourceURL),
            lastGrantedAt: now
        )
        let updated = normalized([entry] + load().filter { $0.id != entry.id })
        save(updated)
        return updated
    }

    @discardableResult
    func removeSource(id: String) -> [NLESourceAccessEntry] {
        let sourceKey = Self.normalizedSourceKey(id)
        let updated = load().filter { $0.id != sourceKey }
        save(updated)
        return updated
    }

    @discardableResult
    func pruneSources(keeping sourceKeys: Set<String>) -> [NLESourceAccessEntry] {
        let normalizedKeys = Set(sourceKeys.map(Self.normalizedSourceKey))
        let updated = load().filter { normalizedKeys.contains($0.id) }
        save(updated)
        return updated
    }

    func entry(forSourceKey sourceKey: String) -> NLESourceAccessEntry? {
        let normalizedSourceKey = Self.normalizedSourceKey(sourceKey)
        return load().first { $0.id == normalizedSourceKey }
    }

    func resolvedAccess(
        sourceKey: String,
        fallbackURL: URL? = nil
    ) -> ResolvedNLESourceAccess? {
        let normalizedSourceKey = Self.normalizedSourceKey(sourceKey)
        let entry = load().first { $0.id == normalizedSourceKey }
        let bookmarkResolution = entry.flatMap(resolveBookmark)
        let resolvedURL = bookmarkResolution?.url
            ?? fallbackURL?.standardizedFileURL
            ?? entry.map(storedURL)
        guard let resolvedURL else { return nil }

        let didAccessSecurityScope = resolvedURL.startAccessingSecurityScopedResource()
        return ResolvedNLESourceAccess(
            sourceKey: normalizedSourceKey,
            url: resolvedURL,
            didAccessSecurityScope: didAccessSecurityScope,
            usedBookmark: bookmarkResolution != nil,
            bookmarkWasStale: bookmarkResolution?.isStale ?? false
        )
    }

    func resolvedAccess(forSourceKey sourceKey: String) -> ResolvedNLESourceAccess? {
        resolvedAccess(sourceKey: sourceKey)
    }

    func resolvedURL(forSourceKey sourceKey: String) -> URL? {
        let normalizedSourceKey = Self.normalizedSourceKey(sourceKey)
        guard let entry = load().first(where: { $0.id == normalizedSourceKey }) else {
            return nil
        }
        return resolveBookmark(for: entry)?.url ?? storedURL(for: entry)
    }

    nonisolated static func sourceKey(for url: URL) -> String {
        normalizedSourceKey(url.standardizedFileURL.path)
    }

    nonisolated static func normalizedSourceKey(_ sourceKey: String) -> String {
        sourceKey
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private func save(_ entries: [NLESourceAccessEntry]) {
        guard let data = try? JSONEncoder().encode(normalized(entries)) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func normalized(_ entries: [NLESourceAccessEntry]) -> [NLESourceAccessEntry] {
        var seen = Set<String>()
        return entries
            .map { entry in
                NLESourceAccessEntry(
                    id: Self.normalizedSourceKey(entry.id),
                    path: entry.path,
                    bookmarkData: entry.bookmarkData,
                    lastGrantedAt: entry.lastGrantedAt
                )
            }
            .sorted { lhs, rhs in
                lhs.lastGrantedAt > rhs.lastGrantedAt
            }
            .filter { entry in
                guard !seen.contains(entry.id) else { return false }
                seen.insert(entry.id)
                return true
            }
            .prefix(limit)
            .map { $0 }
    }

    private func storedURL(for entry: NLESourceAccessEntry) -> URL {
        URL(fileURLWithPath: entry.path).standardizedFileURL
    }

    private func makeBookmarkData(for url: URL) -> Data? {
        #if os(macOS)
        let primaryOptions: URL.BookmarkCreationOptions = [.withSecurityScope, .securityScopeAllowOnlyReadAccess]
        let secondaryOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
        #else
        let primaryOptions: URL.BookmarkCreationOptions = []
        let secondaryOptions: URL.BookmarkCreationOptions = []
        #endif

        return (try? url.bookmarkData(
            options: primaryOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )) ?? (try? url.bookmarkData(
            options: secondaryOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )) ?? (try? url.bookmarkData(
            options: [.minimalBookmark],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ))
    }

    private func resolveBookmark(for entry: NLESourceAccessEntry) -> ResolvedNLEBookmark? {
        guard let bookmarkData = entry.bookmarkData else { return nil }

        var isStale = false
        guard let resolved = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: nleSourceBookmarkResolutionOptions,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }

        return ResolvedNLEBookmark(url: resolved.standardizedFileURL, isStale: isStale)
    }
}

private struct ResolvedNLEBookmark {
    let url: URL
    let isStale: Bool
}

private let nleSourceBookmarkResolutionOptions: URL.BookmarkResolutionOptions = {
    #if os(macOS)
    return [.withoutUI, .withSecurityScope]
    #else
    return [.withoutUI]
    #endif
}()
