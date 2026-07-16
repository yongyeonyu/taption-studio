import Foundation

nonisolated enum RecentProjectSourceKind: String, Codable, Equatable, Sendable {
    case aissProject
    case mediaSession
    /// A Taption-authored `.fcpxml` project (native FCPXML default-save format).
    case fcpxmlProject
}

nonisolated struct RecentProjectEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let displayName: String
    let path: String
    let bookmarkData: Data?
    let lastOpenedAt: Date
    let sourceKind: RecentProjectSourceKind
    let autosaveContext: SubtitleAutosaveBackupContext?
    let lastTemporarySaveAt: Date?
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
        case lastTemporarySaveAt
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
        lastTemporarySaveAt: Date? = nil,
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
        self.lastTemporarySaveAt = lastTemporarySaveAt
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
        lastTemporarySaveAt = try container.decodeIfPresent(Date.self, forKey: .lastTemporarySaveAt)
        subtitlePath = try container.decodeIfPresent(String.self, forKey: .subtitlePath)
        videoPath = try container.decodeIfPresent(String.self, forKey: .videoPath)
        photoLibraryVideoIdentifier = try container.decodeIfPresent(String.self, forKey: .photoLibraryVideoIdentifier)
    }

    var folderDisplayName: String {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        return parent.isEmpty ? path : parent
    }

    var lastTemporarySaveDisplayText: String? {
        guard let lastTemporarySaveAt else { return nil }
        return Self.temporarySaveTimestamp(lastTemporarySaveAt)
    }

    static func temporarySaveTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }
}

nonisolated struct ResolvedRecentProjectAccess: Sendable {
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
        return normalized(entries.filter { $0.sourceKind != .aissProject })
    }

    @discardableResult
    func mergeManagedProjects(_ projects: [LocalAISSProjectFile]) -> [RecentProjectEntry] {
        guard !projects.isEmpty else { return load() }
        let current = load()
        let currentByPath = Dictionary(current.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
        let projectEntries = projects.compactMap { project -> RecentProjectEntry? in
            let path = normalizedPath(for: project.url)
            guard !path.isEmpty else { return nil }
            let existing = currentByPath[path]
            return RecentProjectEntry(
                id: path,
                displayName: project.url.deletingPathExtension().lastPathComponent,
                path: path,
                bookmarkData: existing?.bookmarkData ?? makeBookmarkData(for: project.url),
                lastOpenedAt: existing?.lastOpenedAt ?? project.modifiedAt,
                sourceKind: .fcpxmlProject,
                autosaveContext: existing?.autosaveContext,
                lastTemporarySaveAt: existing?.lastTemporarySaveAt
            )
        }
        let projectPaths = Set(projectEntries.map(\.path))
        let updated = normalized(projectEntries + current.filter { !projectPaths.contains($0.path) })
        save(updated)
        return updated
    }

    @discardableResult
    func recordProject(
        url: URL,
        now: Date = Date(),
        autosaveContext: SubtitleAutosaveBackupContext? = nil,
        lastTemporarySaveAt: Date? = nil,
        sourceKind: RecentProjectSourceKind = .fcpxmlProject,
        displayName: String? = nil
    ) -> [RecentProjectEntry] {
        let path = normalizedPath(for: url)
        let current = load()
        guard !path.isEmpty else { return current }
        let existing = current.first { $0.path == path && $0.sourceKind == sourceKind }

        let trimmedDisplayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDisplayName = (trimmedDisplayName?.isEmpty == false)
            ? trimmedDisplayName!
            : url.deletingPathExtension().lastPathComponent
        let entry = RecentProjectEntry(
            id: Self.historyID(identity: path, openedAt: now),
            displayName: resolvedDisplayName,
            path: path,
            bookmarkData: makeBookmarkData(for: url),
            lastOpenedAt: now,
            sourceKind: sourceKind,
            autosaveContext: autosaveContext ?? existing?.autosaveContext,
            lastTemporarySaveAt: lastTemporarySaveAt ?? existing?.lastTemporarySaveAt
        )
        let updated = normalized([entry] + current)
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
        lastTemporarySaveAt: Date? = nil,
        now: Date = Date()
    ) -> [RecentProjectEntry] {
        let subtitlePath = normalizedPath(for: subtitleURL)
        let current = load()
        guard !subtitlePath.isEmpty else { return current }
        let videoPath = videoURL.map { normalizedPath(for: $0) }
        let photoIdentifier = photoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty
        guard videoPath?.isEmpty == false || photoIdentifier != nil else {
            return current
        }

        let identity = Self.mediaSessionIdentity(
            subtitlePath: subtitlePath,
            videoPath: videoPath,
            photoLibraryVideoIdentifier: photoIdentifier
        )
        let existing = current.first {
            $0.sourceKind == .mediaSession && Self.mediaSessionIdentity(for: $0) == identity
        }
        let entry = RecentProjectEntry(
            id: Self.historyID(identity: identity, openedAt: now),
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
                ?? subtitleURL.deletingPathExtension().lastPathComponent,
            path: subtitlePath,
            bookmarkData: makeBookmarkData(for: subtitleURL),
            lastOpenedAt: now,
            sourceKind: .mediaSession,
            autosaveContext: autosaveContext,
            lastTemporarySaveAt: lastTemporarySaveAt ?? existing?.lastTemporarySaveAt,
            subtitlePath: subtitlePath,
            videoPath: videoPath,
            photoLibraryVideoIdentifier: photoIdentifier
        )
        let updated = normalized([entry] + current)
        save(updated)
        return updated
    }

    @discardableResult
    func updateTemporarySave(
        for autosaveContext: SubtitleAutosaveBackupContext,
        savedAt: Date?
    ) -> [RecentProjectEntry] {
        let current = load()
        var didUpdate = false
        let updated = current.map { entry -> RecentProjectEntry in
            guard entry.autosaveContext == autosaveContext else { return entry }
            didUpdate = true
            return RecentProjectEntry(
                id: entry.id,
                displayName: entry.displayName,
                path: entry.path,
                bookmarkData: entry.bookmarkData,
                lastOpenedAt: entry.lastOpenedAt,
                sourceKind: entry.sourceKind,
                autosaveContext: entry.autosaveContext,
                lastTemporarySaveAt: savedAt,
                subtitlePath: entry.subtitlePath,
                videoPath: entry.videoPath,
                photoLibraryVideoIdentifier: entry.photoLibraryVideoIdentifier
            )
        }
        guard didUpdate else { return current }
        save(updated)
        return load()
    }

    /// Rewrites Recent-list entries whose managed project moved on disk — used when
    /// a legacy loose `.fcpxml` migrates into a `.taptionproj` document package. The
    /// open history (`lastOpenedAt`) survives; the stored path/id/bookmark and the
    /// path-derived autosave context are refreshed to the new location so the Recent
    /// list stays consistent with the migrated package (and with the disk-derived
    /// browser grid). No-op when nothing referenced `oldURL`.
    @discardableResult
    func remapProjectPath(from oldURL: URL, to newURL: URL) -> [RecentProjectEntry] {
        let oldPath = normalizedPath(for: oldURL)
        let newPath = normalizedPath(for: newURL)
        guard oldPath != newPath else { return load() }
        let current = load()
        guard current.contains(where: { $0.path == oldPath }) else { return current }

        let refreshedContext = SubtitleAutosaveBackupStore.projectContext(for: newURL)
        var seenPaths = Set<String>()
        var remapped: [RecentProjectEntry] = []
        for entry in current {
            guard entry.path == oldPath else {
                if seenPaths.insert(entry.path).inserted { remapped.append(entry) }
                continue
            }
            guard seenPaths.insert(newPath).inserted else { continue }
            remapped.append(
                RecentProjectEntry(
                    id: newPath,
                    displayName: entry.displayName,
                    path: newPath,
                    bookmarkData: makeBookmarkData(for: newURL),
                    lastOpenedAt: entry.lastOpenedAt,
                    sourceKind: entry.sourceKind,
                    autosaveContext: refreshedContext,
                    lastTemporarySaveAt: entry.lastTemporarySaveAt,
                    subtitlePath: entry.subtitlePath,
                    videoPath: entry.videoPath,
                    photoLibraryVideoIdentifier: entry.photoLibraryVideoIdentifier
                )
            )
        }
        save(remapped)
        return load()
    }

    @discardableResult
    func removeProject(id: String) -> [RecentProjectEntry] {
        let updated = load().filter { $0.id != id }
        save(updated)
        return updated
    }

    @discardableResult
    func removeProjects(path: String) -> [RecentProjectEntry] {
        let normalizedPath = URL(fileURLWithPath: path).standardizedFileURL.path
        let updated = load().filter { $0.path != normalizedPath }
        save(updated)
        return updated
    }

    @discardableResult
    func clear() -> [RecentProjectEntry] {
        defaults.removeObject(forKey: storageKey)
        return []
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
        return entries
            .sorted { lhs, rhs in
                lhs.lastOpenedAt > rhs.lastOpenedAt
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

    private static func mediaSessionIdentity(for entry: RecentProjectEntry) -> String {
        mediaSessionIdentity(
            subtitlePath: entry.subtitlePath ?? entry.path,
            videoPath: entry.videoPath,
            photoLibraryVideoIdentifier: entry.photoLibraryVideoIdentifier
        )
    }

    private static func historyID(identity: String, openedAt: Date) -> String {
        "\(identity)|opened:\(Int64((openedAt.timeIntervalSince1970 * 1_000_000).rounded()))"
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
