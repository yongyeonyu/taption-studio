import Foundation

/// Owner (07-29) home task: the Home "Recent Projects" row shows exactly four
/// things — the video frame the project was last *edited* at, the project name,
/// the last save timestamp, and the save location. Everything the row needs
/// beyond the name lives on disk (the project sidecar + the project file's
/// modification date), so it is resolved here, **off the main actor**, and
/// cached per recent-entry identity.
///
/// The Home screen must not pay a stat / JSON decode during its first paint:
/// `placeholder(for:)` is a pure, allocation-cheap value derived from the
/// recent entry alone, and rows render it immediately while
/// `resolveMetadata(for:)` runs on a background task and refines it.
nonisolated struct HomeRecentProjectRowMetadata: Equatable, Sendable {
    /// Local file path of the linked video, when one is readable now.
    let videoPath: String?
    /// Photos-library local identifier, when the media lives in Photos.
    let photoLibraryIdentifier: String?
    /// The project's **edit point**: the timeline frame the playhead was left at
    /// when the project was last saved
    /// (`edit_environment.editor.last_playhead_frame`, written by every project
    /// save). `nil` when the recent entry has no project sidecar — a raw
    /// video+subtitle media session never persists an edit point, so its poster
    /// falls back to the provider's default near-start frame.
    let posterFrame: Int?
    /// When the project file was last written. Falls back to the recent entry's
    /// own timestamp when the file is unreadable.
    let savedAt: Date
    /// Where the project is saved, as a Documents-relative folder path
    /// (`project/My Video`) for in-container projects, or the absolute folder
    /// path for anything outside the app container.
    let locationText: String

    var savedAtDisplayText: String {
        RecentProjectEntry.lastEditedTimestamp(savedAt)
    }
}

nonisolated enum HomeRecentProjectMetadataResolver {
    private final class Box: NSObject {
        let value: HomeRecentProjectRowMetadata

        init(_ value: HomeRecentProjectRowMetadata) {
            self.value = value
        }
    }

    private static let cache = NSCache<NSString, Box>()

    private static var defaultDocumentsURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }

    /// Recent-entry ids embed the open/save timestamp
    /// (`RecentProjectStore.historyID`), so a re-save mints a new key and the
    /// stale row metadata is never reused.
    static func cacheKey(for entry: RecentProjectEntry) -> String {
        "\(entry.id)|path=\(entry.path)"
    }

    /// Synchronous cache peek — safe inside a SwiftUI body / `.task` prologue.
    /// Never touches disk.
    static func cachedMetadata(for entry: RecentProjectEntry) -> HomeRecentProjectRowMetadata? {
        cache.object(forKey: cacheKey(for: entry) as NSString)?.value
    }

    /// Disk-free first-paint value: the name row can render immediately, and the
    /// resolved value replaces it without changing the row's height.
    static func placeholder(
        for entry: RecentProjectEntry,
        documentsURL: URL? = defaultDocumentsURL
    ) -> HomeRecentProjectRowMetadata {
        HomeRecentProjectRowMetadata(
            videoPath: entry.videoPath?.nilIfBlank,
            photoLibraryIdentifier: entry.photoLibraryVideoIdentifier?.nilIfBlank,
            posterFrame: entry.thumbnailFrame,
            savedAt: entry.lastOpenedAt,
            locationText: locationDisplayText(forPath: entry.path, documentsURL: documentsURL)
        )
    }

    /// Reads the sidecar + file modification date and caches the result.
    /// **Must not be called on the main actor** — it performs file I/O.
    @discardableResult
    static func resolveMetadata(
        for entry: RecentProjectEntry,
        fileManager: FileManager = .default,
        documentsURL: URL? = defaultDocumentsURL
    ) -> HomeRecentProjectRowMetadata {
        let resolved = readMetadata(
            for: entry,
            fileManager: fileManager,
            documentsURL: documentsURL
        )
        cache.setObject(Box(resolved), forKey: cacheKey(for: entry) as NSString)
        return resolved
    }

    /// Uncached resolution (the unit-testable core).
    static func readMetadata(
        for entry: RecentProjectEntry,
        fileManager: FileManager = .default,
        documentsURL: URL? = defaultDocumentsURL
    ) -> HomeRecentProjectRowMetadata {
        let savedAt = modificationDate(forPath: entry.path, fileManager: fileManager)
            ?? entry.lastOpenedAt
        var videoPath = entry.videoPath?.nilIfBlank
        var photoLibraryIdentifier = entry.photoLibraryVideoIdentifier?.nilIfBlank
        var posterFrame = entry.thumbnailFrame

        // Recent entries recorded by `RecentProjectStore.recordProject` carry no
        // media/edit-point columns; the project sidecar is the only place the
        // edit point is persisted. Missing sidecar → all-nil descriptor, and the
        // resolver caches that negative by project path + mtime.
        if posterFrame == nil || (videoPath == nil && photoLibraryIdentifier == nil) {
            let descriptor = ProjectBrowserVideoPathResolver.resolveMediaDescriptor(
                forProjectAt: entry.path,
                modifiedAt: savedAt
            )
            posterFrame = posterFrame ?? descriptor.posterFrame
            videoPath = videoPath ?? descriptor.videoPath
            photoLibraryIdentifier = photoLibraryIdentifier ?? descriptor.photoLibraryIdentifier
        }

        return HomeRecentProjectRowMetadata(
            videoPath: videoPath,
            photoLibraryIdentifier: photoLibraryIdentifier,
            posterFrame: posterFrame,
            savedAt: savedAt,
            locationText: locationDisplayText(forPath: entry.path, documentsURL: documentsURL)
        )
    }

    /// The folder the project is saved in. Inside the app's Documents container
    /// this is the Documents-relative path (`project/My Video`) because the
    /// absolute container path is an unreadable UUID soup; outside it the
    /// absolute folder path is returned unchanged.
    static func locationDisplayText(
        forPath path: String,
        documentsURL: URL? = defaultDocumentsURL
    ) -> String {
        guard !path.isEmpty else { return "" }
        let folderPath = URL(fileURLWithPath: path)
            .standardizedFileURL
            .deletingLastPathComponent()
            .path
        guard let documentsURL else { return folderPath }
        let documentsPath = documentsURL.standardizedFileURL.path
        if folderPath == documentsPath {
            return documentsURL.lastPathComponent
        }
        guard folderPath.hasPrefix(documentsPath + "/") else { return folderPath }
        return String(folderPath.dropFirst(documentsPath.count + 1))
    }

    private static func modificationDate(
        forPath path: String,
        fileManager: FileManager
    ) -> Date? {
        guard !path.isEmpty else { return nil }
        guard let attributes = try? fileManager.attributesOfItem(atPath: path) else { return nil }
        return attributes[.modificationDate] as? Date
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : self
    }
}
