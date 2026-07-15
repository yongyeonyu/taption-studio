import Foundation

/// Scans an opened folder for playable media and turns it into queue items.
///
/// Playability reuses `PairedFileResolver.isVideoFile` (the app's single source
/// of truth for "is this an AVFoundation-playable video") so Batch Studio and
/// the rest of the app agree on which files are eligible. The SRT-exists skip
/// rule reuses the same directory-sibling convention the editor uses when it
/// auto-loads a subtitle next to a video.
enum BatchStudioMediaScanner {
    /// The conventional sibling subtitle URL for a source video:
    /// `<folder>/<name>.srt`. This is the file Batch Studio writes on success
    /// and the one whose prior existence triggers skip-by-default.
    static func siblingSRTURL(for sourceURL: URL) -> URL {
        sourceURL.deletingPathExtension().appendingPathExtension("srt")
    }

    /// Whether `url` is a playable media file Batch Studio can process.
    static func isPlayableMedia(_ url: URL) -> Bool {
        PairedFileResolver.isVideoFile(url)
    }

    /// Builds queue items from an already-enumerated set of candidate URLs.
    ///
    /// Pure and dependency-injected (`srtExists`) so it is unit-testable without
    /// touching disk. Non-media files are dropped. Items are sorted by display
    /// name for a stable table order. An item whose sibling SRT already exists
    /// starts `skippedExistingSRT` and unchecked (skip-by-default); every other
    /// item starts `pending` and checked ("체크박스 기본 전체").
    static func makeItems(
        from candidateURLs: [URL],
        srtExists: (URL) -> Bool
    ) -> [BatchStudioItem] {
        candidateURLs
            .filter(isPlayableMedia)
            .sorted { lhs, rhs in
                lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
            }
            .map { url in
                let alreadyHasSRT = srtExists(url)
                return BatchStudioItem(
                    sourceURL: url,
                    isSelected: !alreadyHasSRT,
                    state: alreadyHasSRT ? .skippedExistingSRT : .pending
                )
            }
    }

    /// Scans the immediate contents of `folderURL` on disk. The caller is
    /// responsible for having started security-scoped access to the folder.
    static func scanFolder(
        _ folderURL: URL,
        fileManager: FileManager = .default
    ) -> [BatchStudioItem] {
        let contents = (try? fileManager.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )) ?? []
        return makeItems(from: contents) { sourceURL in
            fileManager.fileExists(atPath: siblingSRTURL(for: sourceURL).path)
        }
    }
}
