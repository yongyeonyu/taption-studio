import Foundation

struct CompanionFolderAccessEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let path: String
    let bookmarkData: Data?
    let lastGrantedAt: Date

    var displayName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }
}

struct ResolvedCompanionFolderAccess {
    let url: URL
    let didAccessSecurityScope: Bool
    let bookmarkWasStale: Bool

    nonisolated func stopAccessingIfNeeded() {
        guard didAccessSecurityScope else { return }
        url.stopAccessingSecurityScopedResource()
    }
}

struct CompanionFolderAccessStore {
    static let defaultStorageKey = "taption.companion_folder_access.v1"
    static let defaultLimit = 10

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

    func load() -> [CompanionFolderAccessEntry] {
        guard let data = defaults.data(forKey: storageKey),
              let entries = try? JSONDecoder().decode([CompanionFolderAccessEntry].self, from: data) else {
            return []
        }
        return normalized(entries)
    }

    @discardableResult
    func recordFolder(url: URL, now: Date = Date()) -> [CompanionFolderAccessEntry] {
        let folderURL = normalizedFolderURL(for: url)
        let path = folderURL.standardizedFileURL.path
        guard !path.isEmpty else { return load() }

        let entry = CompanionFolderAccessEntry(
            id: path,
            path: path,
            bookmarkData: makeBookmarkData(for: folderURL),
            lastGrantedAt: now
        )
        let updated = normalized([entry] + load().filter { $0.id != entry.id })
        save(updated)
        return updated
    }

    @discardableResult
    func removeFolder(id: String) -> [CompanionFolderAccessEntry] {
        let updated = load().filter { $0.id != id }
        save(updated)
        return updated
    }

    func resolvedAccesses() -> [ResolvedCompanionFolderAccess] {
        load().map { entry in
            let bookmarkResolution = resolveBookmark(for: entry)
            let url = bookmarkResolution?.url ?? storedURL(for: entry)
            let didAccessSecurityScope = url.startAccessingSecurityScopedResource()
            return ResolvedCompanionFolderAccess(
                url: url,
                didAccessSecurityScope: didAccessSecurityScope,
                bookmarkWasStale: bookmarkResolution?.isStale ?? false
            )
        }
    }

    private func save(_ entries: [CompanionFolderAccessEntry]) {
        guard let data = try? JSONEncoder().encode(normalized(entries)) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func normalized(_ entries: [CompanionFolderAccessEntry]) -> [CompanionFolderAccessEntry] {
        var seen = Set<String>()
        return entries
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

    private func normalizedFolderURL(for url: URL) -> URL {
        let standardizedURL = url.standardizedFileURL
        let candidate = Self.isDirectoryURL(standardizedURL)
            ? URL(fileURLWithPath: standardizedURL.path, isDirectory: true)
            : standardizedURL.deletingLastPathComponent()
        return candidate.standardizedFileURL
    }

    private static func isDirectoryURL(_ url: URL) -> Bool {
        if url.hasDirectoryPath {
            return true
        }
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return true
        }
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) &&
            isDirectory.boolValue
    }

    private func storedURL(for entry: CompanionFolderAccessEntry) -> URL {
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

    private func resolveBookmark(for entry: CompanionFolderAccessEntry) -> ResolvedBookmark? {
        guard let bookmarkData = entry.bookmarkData else { return nil }

        var isStale = false
        guard let resolved = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: bookmarkResolutionOptions,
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

private let bookmarkResolutionOptions: URL.BookmarkResolutionOptions = {
    #if os(macOS)
    return [.withoutUI, .withSecurityScope]
    #else
    return [.withoutUI]
    #endif
}()
