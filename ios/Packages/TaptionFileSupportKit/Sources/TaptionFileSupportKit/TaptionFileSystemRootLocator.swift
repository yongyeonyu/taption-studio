import Foundation

/// How a writable root directory is chosen when the preferred one is
/// unavailable (for example on a device where the Documents folder has not
/// been provisioned yet).
///
/// The app historically hand-rolled these fallback chains in five places with
/// three different orders. **The order is part of the behaviour**: a caller
/// that used `applicationSupportThenTemporary` must not silently start writing
/// into Documents, because Documents is user-visible in the Files app and is
/// included in device backups. That is why the resolution is passed in
/// explicitly instead of being unified behind one "best" answer.
public enum TaptionFileSystemRootResolution: String, CaseIterable, Codable, Sendable {
    case documentsThenApplicationSupportThenTemporary
    case applicationSupportThenTemporary
    case documentsThenTemporary
}

/// Single home for "where does this feature keep its files" questions.
public enum TaptionFileSystemRootLocator: Sendable {
    /// Resolves the root directory for `resolution` without creating anything.
    public static func url(
        for resolution: TaptionFileSystemRootResolution,
        fileManager: FileManager = .default
    ) -> URL {
        switch resolution {
        case .documentsThenApplicationSupportThenTemporary:
            return firstURL(
                fileManager: fileManager,
                searches: [.documentDirectory, .applicationSupportDirectory]
            )
        case .applicationSupportThenTemporary:
            return firstURL(
                fileManager: fileManager,
                searches: [.applicationSupportDirectory]
            )
        case .documentsThenTemporary:
            return firstURL(
                fileManager: fileManager,
                searches: [.documentDirectory]
            )
        }
    }

    /// Resolves the root and appends `components` as directories, mirroring the
    /// `appendingPathComponent(_:isDirectory: true)` chains that used to be
    /// repeated at every call site.
    public static func url(
        for resolution: TaptionFileSystemRootResolution,
        appendingPathComponents components: [String],
        fileManager: FileManager = .default
    ) -> URL {
        var url = url(for: resolution, fileManager: fileManager)
        for component in components {
            url.appendPathComponent(component, isDirectory: true)
        }
        return url
    }

    private static func firstURL(
        fileManager: FileManager,
        searches: [FileManager.SearchPathDirectory]
    ) -> URL {
        for directory in searches {
            if let url = fileManager.urls(for: directory, in: .userDomainMask).first {
                return url
            }
        }
        return fileManager.temporaryDirectory
    }
}
