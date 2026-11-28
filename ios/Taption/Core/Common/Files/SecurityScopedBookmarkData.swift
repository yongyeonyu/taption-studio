import Foundation

/// Bookmark bytes for a user-granted file or folder. Tries the read-only
/// security scope first, then the plain scope, then a minimal bookmark.
nonisolated enum SecurityScopedBookmarkData {
    static func make(for url: URL) -> Data? {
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
}
