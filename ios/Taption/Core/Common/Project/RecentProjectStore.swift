import Foundation

nonisolated enum RecentProjectSourceKind: String, Codable, Equatable, Sendable {
    case mediaSession
    /// A `.finalier` project package: the only native project format.
    case finalierProject
    case collectionProject
    case collectionChildProject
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
    let thumbnailFrame: Int?
    let photoLibraryVideoIdentifier: String?
    let memo: String?

    var isGroupProject: Bool { sourceKind == .collectionProject }
    var isFinalierProject: Bool { sourceKind == .finalierProject || sourceKind == .collectionChildProject }
    var isCollectionEntry: Bool { isGroupProject || sourceKind == .collectionChildProject }
    var collectionIdentity: String? {
        let parts = id.components(separatedBy: "|opened:")[0].split(separator: ":")
        guard parts.count >= 2, parts[0] == "collection", UUID(uuidString: String(parts[1])) != nil else { return nil }
        return "collection:\(parts[1])"
    }
    var collectionChildID: UUID? {
        let parts = id.components(separatedBy: "|opened:")[0].split(separator: ":")
        guard parts.count == 4, parts[2] == "child" else { return nil }
        return UUID(uuidString: String(parts[3]))
    }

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
        case thumbnailFrame
        case photoLibraryVideoIdentifier
        case memo
    }

    init(
        id: String,
        displayName: String,
        path: String,
        bookmarkData: Data?,
        lastOpenedAt: Date,
        sourceKind: RecentProjectSourceKind = .finalierProject,
        autosaveContext: SubtitleAutosaveBackupContext? = nil,
        lastTemporarySaveAt: Date? = nil,
        subtitlePath: String? = nil,
        videoPath: String? = nil,
        thumbnailFrame: Int? = nil,
        photoLibraryVideoIdentifier: String? = nil,
        memo: String? = nil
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
        self.thumbnailFrame = thumbnailFrame
        self.photoLibraryVideoIdentifier = photoLibraryVideoIdentifier
        self.memo = memo
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        path = try container.decode(String.self, forKey: .path)
        bookmarkData = try container.decodeIfPresent(Data.self, forKey: .bookmarkData)
        lastOpenedAt = try container.decode(Date.self, forKey: .lastOpenedAt)
        // A row without a readable kind (rows persisted by removed project formats)
        // fails here and is dropped by `lossyEntries`, never failing its siblings.
        sourceKind = try container.decode(RecentProjectSourceKind.self, forKey: .sourceKind)
        autosaveContext = try container.decodeIfPresent(SubtitleAutosaveBackupContext.self, forKey: .autosaveContext)
        lastTemporarySaveAt = try container.decodeIfPresent(Date.self, forKey: .lastTemporarySaveAt)
        subtitlePath = try container.decodeIfPresent(String.self, forKey: .subtitlePath)
        videoPath = try container.decodeIfPresent(String.self, forKey: .videoPath)
        thumbnailFrame = try container.decodeIfPresent(Int.self, forKey: .thumbnailFrame)
        photoLibraryVideoIdentifier = try container.decodeIfPresent(String.self, forKey: .photoLibraryVideoIdentifier)
        memo = try container.decodeIfPresent(String.self, forKey: .memo)
    }

    var folderDisplayName: String {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        return parent.isEmpty ? path : parent
    }

    var lastTemporarySaveDisplayText: String? {
        guard let lastTemporarySaveAt else { return nil }
        return Self.temporarySaveTimestamp(lastTemporarySaveAt)
    }

    /// Project-browser entries use the project's modification time for
    /// `lastOpenedAt`, so this is the durable save date rather than the time the
    /// browser happened to be presented.
    var lastSavedDisplayText: String {
        Self.lastEditedTimestamp(lastOpenedAt)
    }

    static func temporarySaveTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    static func lastEditedTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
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

/// Whether a recent row can be opened right now through the same resolution
/// the open path uses (`resolvedAccess(for:)`), so Home and the project browser
/// never show a row that tapping would only remove.
nonisolated enum RecentProjectAvailability: Equatable, Sendable {
    case available
    case unavailable(RecentProjectUnavailableReason)

    var isAvailable: Bool { self == .available }
}

nonisolated enum RecentProjectUnavailableReason: String, Equatable, Sendable {
    /// The subtitle file of a media session is gone from its stored and
    /// bookmarked locations.
    case subtitleMissing
    /// The subtitle file still exists but inside a `.Trash` directory: the
    /// user discarded it, so the session is not offered again.
    case subtitleTrashed
    /// The `.finalier` package directory is gone from every known location.
    case packageMissing
    /// The group's `collection.json` is gone or the group is not registered.
    case collectionManifestMissing
}

nonisolated struct RecentProjectAvailabilityPrune: Equatable, Sendable {
    let kept: [RecentProjectEntry]
    let removed: [(entry: RecentProjectEntry, reason: RecentProjectUnavailableReason)]

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kept == rhs.kept
            && lhs.removed.map(\.entry) == rhs.removed.map(\.entry)
            && lhs.removed.map(\.reason) == rhs.removed.map(\.reason)
    }
}

nonisolated struct RecentProjectCanonicalIdentity: Equatable, Sendable {
    let projectPaths: Set<String>
    let containerPaths: Set<String>

    func matches(_ other: RecentProjectCanonicalIdentity) -> Bool {
        !projectPaths.isDisjoint(with: other.projectPaths)
            || !containerPaths.isDisjoint(with: other.containerPaths)
    }
}

struct RecentProjectStore {
    static let defaultStorageKey = "easy_caption.recent_projects.v1"
    static let defaultLimit = 10

    private let defaults: UserDefaults
    private let storageKey: String
    private let limit: Int
    private let managedProjectDirectoryURL: URL?

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "easy_caption.recent_projects.v1",
        limit: Int = 10,
        managedProjectDirectoryURL: URL? = nil
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.limit = max(1, limit)
        self.managedProjectDirectoryURL = (managedProjectDirectoryURL ?? Self.defaultManagedProjectDirectoryURL())?.standardizedFileURL
    }

    func load() -> [RecentProjectEntry] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        return normalized(Self.lossyEntries(from: data))
    }

    /// Decodes each persisted row independently: a row written by a removed
    /// project format (or otherwise unreadable) is dropped without discarding
    /// any valid row.
    static func lossyEntries(from data: Data) -> [RecentProjectEntry] {
        struct Row: Decodable {
            let entry: RecentProjectEntry?
            init(from decoder: Decoder) throws {
                entry = try? RecentProjectEntry(from: decoder)
            }
        }
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else { return [] }
        return rows.compactMap(\.entry)
    }

    /// The project browser retains registered groups/edited children even when
    /// they age out of the bounded recent-history window.
    func collectionProjects() -> [RecentProjectEntry] {
        guard let data = defaults.data(forKey: storageKey + ".collections") else { return [] }
        let entries = Self.lossyEntries(from: data)
        var seen = Set<String>()
        return entries.filter(\.isCollectionEntry)
            .sorted { $0.lastOpenedAt > $1.lastOpenedAt }
            .filter { seen.insert(Self.entryIdentity(for: $0)).inserted }
    }

    func registerCollectionProjects(_ entries: [RecentProjectEntry]) {
        var seen = Set<String>()
        let catalog = (entries.filter(\.isCollectionEntry) + collectionProjects())
            .filter { seen.insert(Self.entryIdentity(for: $0)).inserted }
        if let data = try? JSONEncoder().encode(catalog) {
            defaults.set(data, forKey: storageKey + ".collections")
        }
    }

    @discardableResult
    func mergeManagedProjects(_ projects: [LocalAISSProjectFile]) -> [RecentProjectEntry] {
        guard !projects.isEmpty else { return load() }
        let current = load()
        let projectEntries = projects.compactMap { project -> RecentProjectEntry? in
            let path = normalizedPath(for: project.url)
            guard !path.isEmpty else { return nil }
            let existing = current.first { $0.path == path }
                ?? current.first { matchesManagedProject($0, path: path, sourceKind: .finalierProject) }
            let wasRelocated = existing.map { $0.path != path } ?? false
            return RecentProjectEntry(
                id: existing?.id ?? path,
                displayName: project.url.deletingPathExtension().lastPathComponent,
                path: path,
                bookmarkData: wasRelocated
                    ? (makeBookmarkData(for: project.url) ?? existing?.bookmarkData)
                    : (existing?.bookmarkData ?? makeBookmarkData(for: project.url)),
                lastOpenedAt: existing?.lastOpenedAt ?? project.modifiedAt,
                sourceKind: .finalierProject,
                autosaveContext: existing?.autosaveContext,
                lastTemporarySaveAt: existing?.lastTemporarySaveAt,
                subtitlePath: existing?.subtitlePath,
                videoPath: existing?.videoPath,
                thumbnailFrame: existing?.thumbnailFrame,
                photoLibraryVideoIdentifier: existing?.photoLibraryVideoIdentifier,
                memo: existing?.memo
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
        sourceKind: RecentProjectSourceKind = .finalierProject,
        displayName: String? = nil,
        projectIdentity: String? = nil,
        bookmarkData: Data? = nil
    ) -> [RecentProjectEntry] {
        let path = normalizedPath(for: url)
        let current = load()
        guard !path.isEmpty else { return current }
        let existing = (current + collectionProjects()).first { $0.path == path }
            ?? current.first {
                guard sourceKind == .finalierProject, $0.sourceKind == .finalierProject,
                      let bookmarkedURL = resolveBookmark(for: $0)?.url else { return false }
                return normalizedPath(for: bookmarkedURL) == path
            }
            ?? (current + collectionProjects()).first {
                matchesManagedProject($0, path: path, sourceKind: sourceKind)
            }
        let resolvedSourceKind = sourceKind == .finalierProject && existing?.sourceKind == .collectionChildProject
            ? .collectionChildProject : sourceKind
        guard resolvedSourceKind == .collectionChildProject || !Self.isPrivateQueueProject(path: path) else {
            return current
        }

        let trimmedDisplayName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedDisplayName = (trimmedDisplayName?.isEmpty == false)
            ? trimmedDisplayName!
            : url.deletingPathExtension().lastPathComponent
        let entry = RecentProjectEntry(
            id: Self.historyID(identity: projectIdentity ?? existing?.id.components(separatedBy: "|opened:").first ?? path, openedAt: now),
            displayName: resolvedDisplayName,
            path: path,
            bookmarkData: bookmarkData ?? makeBookmarkData(for: url) ?? existing?.bookmarkData,
            lastOpenedAt: now,
            sourceKind: resolvedSourceKind,
            autosaveContext: autosaveContext ?? existing?.autosaveContext,
            lastTemporarySaveAt: lastTemporarySaveAt ?? existing?.lastTemporarySaveAt,
            subtitlePath: existing?.subtitlePath,
            videoPath: existing?.videoPath,
            thumbnailFrame: existing?.thumbnailFrame,
            photoLibraryVideoIdentifier: existing?.photoLibraryVideoIdentifier,
            memo: existing?.memo
        )
        let replacedEntryID = sourceKind == .finalierProject && existing?.sourceKind == .finalierProject
            ? existing?.id : nil
        let updated = normalized([entry] + current.filter { $0.id != replacedEntryID })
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
        // The Help tutorial's sample is not the reader's work: it never becomes a recent entry.
        guard !HelpPracticeSampleLocation.contains(subtitleURL),
              !HelpPracticeSampleLocation.contains(videoURL) else {
            return current
        }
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
            thumbnailFrame: existing?.thumbnailFrame,
            photoLibraryVideoIdentifier: photoIdentifier,
            memo: existing?.memo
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
                thumbnailFrame: entry.thumbnailFrame,
                photoLibraryVideoIdentifier: entry.photoLibraryVideoIdentifier,
                memo: entry.memo
            )
        }
        guard didUpdate else { return current }
        save(updated)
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

    /// Resolves every durable path spelling for a managed project while the
    /// project still exists. Deletion callers capture the matching ids before
    /// removing the folder so a bookmark or symlink cannot become
    /// unresolvable between the filesystem mutation and the recent-list purge.
    func matchingManagedProjectEntryIDs(for entry: RecentProjectEntry) -> Set<String> {
        let deletedIdentity = canonicalProjectIdentity(for: entry)
        return Set((load() + collectionProjects()).compactMap { candidate in
            if entry.isCollectionEntry, let identity = entry.collectionIdentity,
               candidate.collectionIdentity == identity {
                return entry.isGroupProject || candidate.collectionChildID == entry.collectionChildID ? candidate.id : nil
            }
            guard candidate.sourceKind != .mediaSession,
                  deletedIdentity.matches(canonicalProjectIdentity(for: candidate)) else {
                return nil
            }
            return candidate.id
        })
    }

    @discardableResult
    func removeProjects(ids: Set<String>) -> [RecentProjectEntry] {
        guard !ids.isEmpty else { return load() }
        let updated = load().filter { !ids.contains($0.id) }
        save(updated)
        return updated
    }

    /// Actual deletion differs from removing an opening from recent history.
    /// The durable group catalog must forget its children in the same change.
    @discardableResult
    func removeDeletedProject(_ entry: RecentProjectEntry, matchingIDs: Set<String>) -> [RecentProjectEntry] {
        func matches(_ candidate: RecentProjectEntry) -> Bool {
            if matchingIDs.contains(candidate.id) { return true }
            guard entry.isCollectionEntry, let identity = entry.collectionIdentity,
                  candidate.collectionIdentity == identity else { return false }
            return entry.isGroupProject || candidate.collectionChildID == entry.collectionChildID
        }
        let updated = load().filter { !matches($0) }
        let catalog = collectionProjects().filter { !matches($0) }
        // Persist the purge before save() merges any retained recent entries.
        if let data = try? JSONEncoder().encode(catalog) {
            defaults.set(data, forKey: storageKey + ".collections")
        }
        save(updated)
        return updated
    }

    @discardableResult
    func clear() -> [RecentProjectEntry] {
        defaults.removeObject(forKey: storageKey)
        return []
    }

    func resolvedURL(for entry: RecentProjectEntry) -> URL {
        let bookmarkResolution = resolveBookmark(for: entry)
        return selectedURL(for: entry, bookmarkResolution: bookmarkResolution).url
    }

    func resolvedAccess(for entry: RecentProjectEntry) -> ResolvedRecentProjectAccess {
        let bookmarkResolution = resolveBookmark(for: entry)
        let selection = selectedURL(for: entry, bookmarkResolution: bookmarkResolution)
        let didAccessSecurityScope = selection.url.startAccessingSecurityScopedResource()
        return ResolvedRecentProjectAccess(
            url: selection.url,
            didAccessSecurityScope: didAccessSecurityScope,
            usedBookmark: !selection.wasRelocated && bookmarkResolution != nil,
            bookmarkWasStale: !selection.wasRelocated && (bookmarkResolution?.isStale ?? false)
        )
    }

    /// Owner (2026-10-19, iPad): Home listed three 최근 프로젝트 rows while the
    /// project browser had nothing to open. All three were media sessions whose
    /// SRT had been trashed or whose `Documents/UserMedia` folder no longer
    /// existed; rows were only validated when tapped. This mirrors the open
    /// path exactly: the same `resolvedAccess` (bookmark, relocation, security
    /// scope started while checking) and the same existence test, plus the
    /// `.Trash` rule for subtitles. A missing companion video or Photos asset
    /// does not make a session unavailable: the open path degrades to the
    /// subtitle alone and this must not drop a row that still opens.
    func availability(
        of entry: RecentProjectEntry,
        fileManager: FileManager = .default,
        registeredCollections: [RecentProjectEntry]? = nil
    ) -> RecentProjectAvailability {
        if entry.isCollectionEntry {
            let catalog = registeredCollections ?? collectionProjects()
            let group: RecentProjectEntry? = entry.isGroupProject
                ? entry
                : catalog.first { $0.isGroupProject && $0.collectionIdentity == entry.collectionIdentity }
            guard let group else { return .unavailable(.collectionManifestMissing) }
            let access = resolvedAccess(for: group)
            defer { access.stopAccessingIfNeeded() }
            let manifest = access.url.lastPathComponent == "collection.json"
                ? access.url : access.url.appendingPathComponent("collection.json")
            return fileManager.fileExists(atPath: manifest.path)
                ? .available : .unavailable(.collectionManifestMissing)
        }
        let access = resolvedAccess(for: entry)
        defer { access.stopAccessingIfNeeded() }
        switch entry.sourceKind {
        case .mediaSession:
            guard fileManager.fileExists(atPath: access.url.path) else {
                return .unavailable(.subtitleMissing)
            }
            return Self.isInsideTrash(access.url) ? .unavailable(.subtitleTrashed) : .available
        case .finalierProject, .collectionChildProject:
            return fileManager.fileExists(atPath: access.url.path)
                ? .available : .unavailable(.packageMissing)
        case .collectionProject:
            return .unavailable(.collectionManifestMissing)
        }
    }

    /// Pure split of `entries` into openable rows and dropped rows. Touches no
    /// user file and writes nothing.
    func availabilityPrune(
        _ entries: [RecentProjectEntry],
        fileManager: FileManager = .default
    ) -> RecentProjectAvailabilityPrune {
        let catalog = collectionProjects()
        var kept: [RecentProjectEntry] = []
        var removed: [(entry: RecentProjectEntry, reason: RecentProjectUnavailableReason)] = []
        for entry in entries {
            switch availability(of: entry, fileManager: fileManager, registeredCollections: catalog) {
            case .available:
                kept.append(entry)
            case .unavailable(let reason):
                removed.append((entry, reason))
            }
        }
        return RecentProjectAvailabilityPrune(kept: kept, removed: removed)
    }

    /// Loads, drops every row that is not openable now and persists the result
    /// when anything changed. Only list rows are removed: the registered group
    /// catalog and every file on disk stay untouched. Idempotent.
    @discardableResult
    func pruneUnavailableEntries(fileManager: FileManager = .default) -> RecentProjectAvailabilityPrune {
        let prune = availabilityPrune(load(), fileManager: fileManager)
        guard !prune.removed.isEmpty else { return prune }
        if let data = try? JSONEncoder().encode(normalized(prune.kept)) {
            defaults.set(data, forKey: storageKey)
        }
        return prune
    }

    static func isInsideTrash(_ url: URL) -> Bool {
        url.standardizedFileURL.pathComponents.contains(".Trash")
    }

    func canonicalProjectIdentity(for entry: RecentProjectEntry) -> RecentProjectCanonicalIdentity {
        let bookmarkResolution = resolveBookmark(for: entry)
        var urls = [storedURL(for: entry)]
        if let bookmarkedURL = bookmarkResolution?.url {
            urls.append(bookmarkedURL)
            if entry.sourceKind == .finalierProject,
               case .some = Self.managedProjectLocation(for: entry.path),
               Self.canonicalComparablePath(entry.path) != Self.canonicalComparablePath(bookmarkedURL.path) {
                urls = [bookmarkedURL]
            }
        }
        if let relocatedURL = relocatedManagedProjectURL(for: entry) {
            urls.append(relocatedURL)
        }

        var projectPaths = Set<String>()
        var containerPaths = Set<String>()
        for url in urls {
            let standardized = url.standardizedFileURL
            let resolved = standardized.resolvingSymlinksInPath()
            for candidate in [standardized, resolved] {
                projectPaths.insert(candidate.path)
                let stem = candidate.deletingPathExtension().lastPathComponent
                let parent = candidate.deletingLastPathComponent().standardizedFileURL
                if candidate.pathExtension.isEmpty || parent.lastPathComponent == stem {
                    containerPaths.insert(
                        (candidate.pathExtension.isEmpty ? candidate : parent).path
                    )
                }
            }
        }
        return RecentProjectCanonicalIdentity(
            projectPaths: projectPaths,
            containerPaths: containerPaths
        )
    }

    private func save(_ entries: [RecentProjectEntry]) {
        guard let data = try? JSONEncoder().encode(normalized(entries)) else { return }
        defaults.set(data, forKey: storageKey)
        let collections = entries.filter(\.isCollectionEntry)
        guard !collections.isEmpty else { return }
        var seen = Set<String>()
        let catalog = (collections + collectionProjects())
            .sorted { $0.lastOpenedAt > $1.lastOpenedAt }
            .filter { seen.insert(Self.entryIdentity(for: $0)).inserted }
        if let catalogData = try? JSONEncoder().encode(catalog) {
            defaults.set(catalogData, forKey: storageKey + ".collections")
        }
    }

    /// Newest first, ONE row per durable project identity, then capped.
    ///
    /// Owner (2026-08-04, screenshot): Home showed five 최근 프로젝트 rows with
    /// the same name and the same save time. Every open and every save calls
    /// `recordProject` / `recordMediaSession`, and each call minted a fresh
    /// history id (`historyID` embeds the timestamp) for the SAME project path.
    /// Nothing collapsed them, so one project silently filled all ten slots —
    /// the device log for that session shows 30 `fcpxml_project_saved` rows for
    /// a single `.fcpxml` and `recent_count` saturated at 10. The rows looked
    /// identical because `HomeRecentProjectMetadataResolver` reads the PROJECT
    /// FILE's modification date, so every duplicate reported the last save.
    ///
    /// Collapsing here (rather than only in `recordProject`) is deliberate:
    /// `normalized` runs on both `save` and `load`, so already-persisted
    /// duplicates disappear on the next read instead of aging out one slot at
    /// a time. The surviving row is the most recent one, which carries the
    /// freshest bookmark and autosave context.
    private func normalized(_ entries: [RecentProjectEntry]) -> [RecentProjectEntry] {
        var seenIdentities = Set<String>()
        return entries
            .filter { $0.sourceKind == .collectionChildProject || !Self.isPrivateQueueProject(path: $0.path) }
            .sorted { lhs, rhs in
                // Deterministic tiebreak: two rows recorded in the same
                // microsecond must not order differently between runs.
                if lhs.lastOpenedAt == rhs.lastOpenedAt {
                    return lhs.id < rhs.id
                }
                return lhs.lastOpenedAt > rhs.lastOpenedAt
            }
            .filter { seenIdentities.insert(entryIdentity(for: $0)).inserted }
            .prefix(limit)
            .map { $0 }
    }

    /// What makes two recent rows the SAME project to the user. A media session
    /// keeps its subtitle/video/photo identity (two Photos videos sharing one
    /// subtitle file are different sessions); everything else is the project
    /// file itself. The source kind is part of the key because the two rows
    /// open through different routes.
    static func entryIdentity(for entry: RecentProjectEntry) -> String {
        if entry.isCollectionEntry {
            let identity = entry.id.components(separatedBy: "|opened:")[0]
            let components = identity.split(separator: ":")
            if (components.count == 2 || (components.count == 4 && components[2] == "child"
                    && UUID(uuidString: String(components[3])) != nil)), components[0] == "collection",
               UUID(uuidString: String(components[1])) != nil {
                return identity
            }
        }
        switch entry.sourceKind {
        case .mediaSession:
            return "\(entry.sourceKind.rawValue)|\(mediaSessionIdentity(for: entry))"
        case .collectionProject:
            return "\(entry.sourceKind.rawValue)|\(entry.path)"
        case .finalierProject:
            return "finalierProject|\(entry.path)"
        case .collectionChildProject:
            // One individual row per group child, including new analysis generations.
            let parts = URL(fileURLWithPath: entry.path).pathComponents
            if let child = parts.lastIndex(of: "children"), child + 1 < parts.count,
               UUID(uuidString: parts[child + 1]) != nil {
                return "collectionChildProject|\(NSString.path(withComponents: Array(parts.prefix(child + 2))))"
            }
            return "finalierProject|\(entry.path)"
        }
    }

    private static func isPrivateQueueProject(path: String) -> Bool {
        let parts = URL(fileURLWithPath: path).standardizedFileURL.pathComponents
        for index in parts.indices {
            if parts[index] == "BatchCaptionQueue", index + 2 < parts.count,
               UUID(uuidString: parts[index + 1]) != nil,
               ["items", "editing", "inputs"].contains(parts[index + 2]) { return true }
            if parts[index] == "children", index + 2 < parts.count,
               UUID(uuidString: parts[index + 1]) != nil,
               ["revisions", "edits", "inputs"].contains(parts[index + 2]) { return true }
        }
        return false
    }

    private static func defaultManagedProjectDirectoryURL() -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("project", isDirectory: true)
    }

    private func selectedURL(
        for entry: RecentProjectEntry,
        bookmarkResolution: ResolvedBookmark?
    ) -> (url: URL, wasRelocated: Bool) {
        let selectedURL = bookmarkResolution?.url ?? storedURL(for: entry)
        guard entry.sourceKind == .finalierProject,
              let relocatedURL = relocatedManagedProjectURL(
                fromPath: bookmarkResolution?.url.path ?? entry.path
              ) else {
            return (selectedURL, false)
        }
        return (relocatedURL, true)
    }

    private func relocatedManagedProjectURL(for entry: RecentProjectEntry) -> URL? {
        guard entry.sourceKind == .finalierProject else { return nil }
        let bookmarkResolution = resolveBookmark(for: entry)
        return relocatedManagedProjectURL(fromPath: bookmarkResolution?.url.path ?? entry.path)
    }

    private func relocatedManagedProjectURL(fromPath sourcePath: String) -> URL? {
        guard !FileManager.default.fileExists(atPath: sourcePath),
              let currentRoot = managedProjectDirectoryURL,
              let source = Self.managedProjectLocation(for: sourcePath),
              let currentRootDescriptor = Self.managedProjectRoot(for: currentRoot.path),
              source.applicationParent == currentRootDescriptor.applicationParent,
              source.containerIdentifier != currentRootDescriptor.containerIdentifier,
              !source.relativeComponents.isEmpty else {
            return nil
        }

        var target = currentRoot
        for component in source.relativeComponents {
            target.appendPathComponent(component)
        }
        target = target.standardizedFileURL

        // A `.finalier` package is a directory; any existing item is the project.
        guard FileManager.default.fileExists(atPath: target.path) else {
            return nil
        }

        let canonicalRoot = currentRoot.resolvingSymlinksInPath().standardizedFileURL
        let canonicalTarget = target.resolvingSymlinksInPath().standardizedFileURL
        guard Self.isDescendant(canonicalTarget, of: canonicalRoot) else { return nil }
        return target
    }

    private func matchesManagedProject(
        _ entry: RecentProjectEntry,
        path: String,
        sourceKind: RecentProjectSourceKind
    ) -> Bool {
        guard entry.sourceKind == .finalierProject, sourceKind == .finalierProject else { return false }
        let normalizedPath = URL(fileURLWithPath: path).standardizedFileURL.path
        if let relocatedPath = Self.canonicalComparablePath(relocatedManagedProjectURL(for: entry)?.path),
           let candidatePath = Self.canonicalComparablePath(normalizedPath),
           relocatedPath == candidatePath {
            return true
        }
        // A successfully decoded bookmark is the selected location. Do not let a
        // stored managed path create a relocation alias behind an external bookmark.
        guard resolveBookmark(for: entry) == nil,
              let relocatedPath = Self.canonicalComparablePath(relocatedManagedProjectURL(fromPath: path)?.path),
              let entryPath = Self.canonicalComparablePath(entry.path) else {
            return false
        }
        return relocatedPath == entryPath
    }

    private func entryIdentity(for entry: RecentProjectEntry) -> String {
        guard entry.sourceKind == .finalierProject,
              Self.managedProjectLocation(for: entry.path) != nil else {
            return Self.entryIdentity(for: entry)
        }
        let bookmarkResolution = resolveBookmark(for: entry)
        let selectedPath = bookmarkResolution?.url.path ?? entry.path
        let canonicalPath = relocatedManagedProjectURL(fromPath: selectedPath)?.path ?? selectedPath
        guard let path = Self.canonicalComparablePath(canonicalPath) else {
            return Self.entryIdentity(for: entry)
        }
        return "finalierProject|\(path)"
    }

    private static func managedProjectLocation(
        for path: String
    ) -> (applicationParent: [String], containerIdentifier: UUID, relativeComponents: [String])? {
        guard let components = canonicalPathComponents(for: path),
              components.count > 7 else {
            return nil
        }
        let rootCandidates = components.indices.dropFirst(1).filter { index in
            index + 6 <= components.count
                && components[index] == "Containers"
                && components[index + 1] == "Data"
                && components[index + 2] == "Application"
                && UUID(uuidString: components[index + 3]) != nil
                && components[index + 4] == "Documents"
                && components[index + 5] == "project"
        }
        guard rootCandidates.count == 1, let projectIndex = rootCandidates.first,
              let root = managedProjectRoot(from: components, endingAt: projectIndex + 6) else {
            return nil
        }
        let relativeStart = projectIndex + 6
        guard relativeStart < components.count else { return nil }
        let relative = Array(components[relativeStart...])
        guard !relative.isEmpty,
              !relative.contains(where: { $0 == "." || $0 == ".." }) else {
            return nil
        }
        return (root.applicationParent, root.containerIdentifier, relative)
    }

    private static func managedProjectRoot(
        for path: String
    ) -> (applicationParent: [String], containerIdentifier: UUID)? {
        guard let components = canonicalPathComponents(for: path) else { return nil }
        return managedProjectRoot(from: components, endingAt: components.count)
    }

    private static func managedProjectRoot(
        from components: [String],
        endingAt endIndex: Int
    ) -> (applicationParent: [String], containerIdentifier: UUID)? {
        guard endIndex >= 7 else { return nil }
        let suffixStart = endIndex - 6
        guard components[suffixStart] == "Containers",
              components[suffixStart + 1] == "Data",
              components[suffixStart + 2] == "Application",
              let containerIdentifier = UUID(uuidString: components[suffixStart + 3]),
              components[suffixStart + 4] == "Documents",
              components[suffixStart + 5] == "project" else {
            return nil
        }
        return (Array(components[..<suffixStart]), containerIdentifier)
    }

    private static func canonicalPathComponents(for path: String) -> [String]? {
        guard path.hasPrefix("/") else { return nil }
        var components = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !components.contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        if components.count >= 2, components[0] == "private", components[1] == "var" {
            components.removeFirst()
        }
        return ["/"] + components
    }

    private static func canonicalComparablePath(_ path: String?) -> String? {
        guard let path, let components = canonicalPathComponents(for: path) else { return nil }
        return "/" + components.dropFirst().joined(separator: "/")
    }

    private static func isDescendant(_ candidate: URL, of root: URL) -> Bool {
        guard let candidateComponents = canonicalPathComponents(for: candidate.path),
              let rootComponents = canonicalPathComponents(for: root.path),
              candidateComponents.count > rootComponents.count else {
            return false
        }
        return candidateComponents.starts(with: rootComponents)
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
