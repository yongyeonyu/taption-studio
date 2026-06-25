import Foundation

nonisolated enum RecentProjectSourceKind: String, Codable, Equatable, Sendable {
    case aissProject
    case mediaSession
}

nonisolated struct RecentProjectEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let displayName: String
    let path: String
    let bookmarkData: Data?
    let lastOpenedAt: Date
    let sourceKind: RecentProjectSourceKind
    let autosaveContext: SubtitleAutosaveBackupContext?
    let subtitlePath: String?
    let videoPath: String?
    let photoLibraryVideoIdentifier: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case displayName
        case path
        case bookmarkData
        case lastOpenedAt
        case sourceKind
        case autosaveContext
        case subtitlePath
        case videoPath
        case photoLibraryVideoIdentifier
    }

    init(
        id: String,
        displayName: String,
        path: String,
        bookmarkData: Data?,
        lastOpenedAt: Date,
        sourceKind: RecentProjectSourceKind = .aissProject,
        autosaveContext: SubtitleAutosaveBackupContext? = nil,
        subtitlePath: String? = nil,
        videoPath: String? = nil,
        photoLibraryVideoIdentifier: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.path = path
        self.bookmarkData = bookmarkData
        self.lastOpenedAt = lastOpenedAt
        self.sourceKind = sourceKind
        self.autosaveContext = autosaveContext
        self.subtitlePath = subtitlePath
        self.videoPath = videoPath
        self.photoLibraryVideoIdentifier = photoLibraryVideoIdentifier
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        path = try container.decode(String.self, forKey: .path)
        bookmarkData = try container.decodeIfPresent(Data.self, forKey: .bookmarkData)
        lastOpenedAt = try container.decode(Date.self, forKey: .lastOpenedAt)
        sourceKind = try container.decodeIfPresent(RecentProjectSourceKind.self, forKey: .sourceKind) ?? .aissProject
        autosaveContext = try container.decodeIfPresent(SubtitleAutosaveBackupContext.self, forKey: .autosaveContext)
        subtitlePath = try container.decodeIfPresent(String.self, forKey: .subtitlePath)
        videoPath = try container.decodeIfPresent(String.self, forKey: .videoPath)
        photoLibraryVideoIdentifier = try container.decodeIfPresent(String.self, forKey: .photoLibraryVideoIdentifier)
    }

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
    func mergeManagedProjects(_ projects: [LocalAISSProjectFile]) -> [RecentProjectEntry] {
        guard !projects.isEmpty else { return load() }
        let current = load()
        let currentByID = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let projectEntries = projects.compactMap { project -> RecentProjectEntry? in
            let path = normalizedPath(for: project.url)
            guard !path.isEmpty else { return nil }
            let existing = currentByID[path]
            return RecentProjectEntry(
                id: path,
                displayName: project.url.deletingPathExtension().lastPathComponent,
                path: path,
                bookmarkData: existing?.bookmarkData ?? makeBookmarkData(for: project.url),
                lastOpenedAt: max(existing?.lastOpenedAt ?? project.modifiedAt, project.modifiedAt),
                sourceKind: .aissProject
            )
        }
        let projectIDs = Set(projectEntries.map(\.id))
        let updated = normalized(projectEntries + current.filter { !projectIDs.contains($0.id) })
        save(updated)
        return updated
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
            lastOpenedAt: now,
            sourceKind: .aissProject
        )
        let updated = normalized([entry] + load().filter { $0.id != entry.id })
        save(updated)
        return updated
    }

    @discardableResult
    func recordMediaSession(
        subtitleURL: URL,
        videoURL: URL?,
        photoLibraryVideoIdentifier: String?,
        displayName: String,
        autosaveContext: SubtitleAutosaveBackupContext?,
        now: Date = Date()
    ) -> [RecentProjectEntry] {
        let subtitlePath = normalizedPath(for: subtitleURL)
        guard !subtitlePath.isEmpty else { return load() }
        let videoPath = videoURL.map { normalizedPath(for: $0) }
        let photoIdentifier = photoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        guard videoPath?.isEmpty == false || photoIdentifier != nil else {
            return load()
        }

        let identity = Self.mediaSessionIdentity(
            subtitlePath: subtitlePath,
            videoPath: videoPath,
            photoLibraryVideoIdentifier: photoIdentifier
        )
        let entry = RecentProjectEntry(
            id: identity,
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? subtitleURL.deletingPathExtension().lastPathComponent,
            path: subtitlePath,
            bookmarkData: makeBookmarkData(for: subtitleURL),
            lastOpenedAt: now,
            sourceKind: .mediaSession,
            autosaveContext: autosaveContext,
            subtitlePath: subtitlePath,
            videoPath: videoPath,
            photoLibraryVideoIdentifier: photoIdentifier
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

    private static func mediaSessionIdentity(
        subtitlePath: String,
        videoPath: String?,
        photoLibraryVideoIdentifier: String?
    ) -> String {
        [
            "mediaSession",
            "subtitle:\(subtitlePath)",
            "video:\(videoPath ?? "")",
            "photo:\(photoLibraryVideoIdentifier ?? "")"
        ].joined(separator: "|")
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

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
