import Foundation
import TaptionFinalierPackageIO
import TaptionProjectFormatKit

/// Security-scoped bookmark helpers for `media.json`. A bookmark is device/app
/// bound; when it does not resolve the caller relinks. Bookmarks are never
/// replaced by a bare path.
nonisolated enum FinalierMediaBookmarks {
    /// Written when no real bookmark can be produced (file already missing and
    /// no earlier record). It never resolves, so open falls through to the last
    /// known path and then to relink.
    static let pathHintPrefix = Data("taption-path-hint:".utf8)

    static func isPathHint(_ data: Data) -> Bool {
        data.starts(with: pathHintPrefix)
    }

    static func makeBookmark(for url: URL) -> Data? {
        let attempts: [URL.BookmarkCreationOptions] = [[], [.minimalBookmark]]
        for options in attempts {
            if let data = try? url.bookmarkData(
                options: options,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                return data
            }
        }
        return nil
    }

    static func pathHint(for url: URL) -> Data {
        pathHintPrefix + Data(url.standardizedFileURL.path.utf8)
    }

    struct Resolution: Equatable, Sendable {
        let url: URL?
        /// True when the stored bookmark did not (or only stale) resolve.
        let needsRelink: Bool
        let bookmarkWasStale: Bool
    }

    /// Managed media resolves inside the package; external media through its
    /// bookmark, then through the last known path. The returned URL may not exist
    /// (the editor already degrades to a missing-media timeline).
    static func resolve(
        record: TaptionFinalierMediaRecord,
        packageURL: URL,
        fileManager: FileManager = .default
    ) -> Resolution {
        if record.mode == .managed {
            let url = FinalierProjectPaths.managedMediaURL(packageURL: packageURL, record: record)
            return Resolution(
                url: url,
                needsRelink: url.map { !fileManager.fileExists(atPath: $0.path) } ?? true,
                bookmarkWasStale: false
            )
        }
        if let bookmark = record.bookmark, !isPathHint(bookmark) {
            var stale = false
            if let resolved = try? URL(
                resolvingBookmarkData: bookmark,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ) {
                return Resolution(
                    url: resolved.standardizedFileURL,
                    needsRelink: false,
                    bookmarkWasStale: stale
                )
            }
        }
        if let path = record.lastKnownPath, !path.isEmpty {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            return Resolution(
                url: url,
                needsRelink: !fileManager.fileExists(atPath: url.path),
                bookmarkWasStale: false
            )
        }
        return Resolution(url: nil, needsRelink: true, bookmarkWasStale: false)
    }
}

/// Builds the `media.json` catalog for one save: stable media ids across saves,
/// bookmark data stored (never a bare path), fingerprints only recomputed when
/// the file size changed.
nonisolated enum FinalierMediaCatalogBuilder {
    struct Result: Sendable {
        let catalog: TaptionFinalierMediaCatalog
        /// Standardized file path -> media id, for every file clip.
        let mediaIDByPath: [String: UUID]
    }

    static func build(
        clips: [AISSProjectMappedClip],
        packageURL: URL,
        previous: TaptionFinalierMediaCatalog?,
        bookmarkProvider: (URL) -> Data? = { url in
            NLESourceAccessStore().entry(forSourceKey: NLESourceAccessStore.sourceKey(for: url))?
                .bookmarkData ?? FinalierMediaBookmarks.makeBookmark(for: url)
        },
        fileManager: FileManager = .default
    ) -> Result {
        let packagePath = packageURL.standardizedFileURL.path
        let mediaRoot = packagePath + "/" + TaptionFinalierPackageLayout.mediaDirectoryName + "/"
        var previousByPath: [String: TaptionFinalierMediaRecord] = [:]
        var previousByID: [UUID: TaptionFinalierMediaRecord] = [:]
        for record in previous?.records ?? [] {
            previousByID[record.mediaID] = record
            if let path = record.lastKnownPath { previousByPath[path] = record }
        }

        var records: [TaptionFinalierMediaRecord] = []
        var ids: [String: UUID] = [:]
        var firstClipForPath: [String: AISSProjectMappedClip] = [:]
        var orderedPaths: [String] = []
        for clip in clips {
            guard let url = clip.sourceURL, url.isFileURL else { continue }
            let path = url.standardizedFileURL.path
            if firstClipForPath[path] == nil {
                firstClipForPath[path] = clip
                orderedPaths.append(path)
            }
        }

        for path in orderedPaths {
            guard let clip = firstClipForPath[path] else { continue }
            let url = URL(fileURLWithPath: path)
            if path.hasPrefix(mediaRoot) {
                // Managed media referenced through its package path.
                let component = path.dropFirst(mediaRoot.count).split(separator: "/").first
                if let component, let id = UUID(uuidString: String(component)),
                   let record = previousByID[id], record.mode == .managed {
                    records.append(record)
                    ids[path] = id
                    continue
                }
            }
            let attributes = try? fileManager.attributesOfItem(atPath: path)
            let size: Int64? = (attributes?[.size] as? NSNumber)?.int64Value
            let existing = previousByPath[path]
            if let existing, existing.mode == .managed,
               let managedURL = FinalierProjectPaths.managedMediaURL(packageURL: packageURL, record: existing),
               fileManager.fileExists(atPath: managedURL.path) {
                // Consolidated, but the editor still references the original
                // path (it reopens after the media generation). Keep the
                // managed record; never re-mint it as external.
                records.append(withClipMetadata(existing, clip: clip))
                ids[path] = existing.mediaID
                continue
            }
            if let existing, existing.mode == .external,
               size == nil || size == existing.byteSize {
                // Unchanged (or temporarily unreadable): keep the record and its
                // bookmark verbatim so media identity stays stable.
                records.append(withClipMetadata(existing, clip: clip))
                ids[path] = existing.mediaID
                continue
            }
            let mediaID = existing?.mediaID ?? UUID()
            let fileName = url.lastPathComponent
            guard TaptionFinalierPackageLayout.isSafeFileName(fileName) else { continue }
            let fingerprint = size.flatMap { fingerprint(at: url, size: $0) }
                ?? TaptionFinalierMediaFingerprint(byteSize: 0, head: Data(), tail: Data())
            let byteSize = size ?? 0
            let bookmark: Data = (size != nil ? bookmarkProvider(url) : nil)
                ?? existing?.bookmark
                ?? FinalierMediaBookmarks.pathHint(for: url)
            let rate = FrameTimeQuantizer.rate(for: clip.fps)
            records.append(
                TaptionFinalierMediaRecord(
                    mediaID: mediaID,
                    mode: .external,
                    fileName: fileName,
                    byteSize: byteSize,
                    bookmark: bookmark,
                    lastKnownPath: path,
                    fingerprint: fingerprint,
                    durationFrames: max(0, clip.sourceMediaFrameCount),
                    fpsNumerator: Int(rate.numerator),
                    fpsDenominator: Int(rate.denominator),
                    width: Int((clip.sourceSize?.width ?? 0).rounded()),
                    height: Int((clip.sourceSize?.height ?? 0).rounded())
                )
            )
            ids[path] = mediaID
        }

        // Records of media no clip references any more are dropped, except
        // managed copies that still exist inside the package (never lose bytes
        // the user consolidated).
        let referenced = Set(ids.values)
        for record in previous?.records ?? []
        where record.mode == .managed && !referenced.contains(record.mediaID) {
            records.append(record)
        }
        return Result(
            catalog: TaptionFinalierMediaCatalog(records: records),
            mediaIDByPath: ids
        )
    }

    private static func withClipMetadata(
        _ record: TaptionFinalierMediaRecord,
        clip: AISSProjectMappedClip
    ) -> TaptionFinalierMediaRecord {
        let rate = FrameTimeQuantizer.rate(for: clip.fps)
        return TaptionFinalierMediaRecord(
            mediaID: record.mediaID,
            mode: record.mode,
            fileName: record.fileName,
            byteSize: record.byteSize,
            bookmark: record.bookmark,
            originBookmark: record.originBookmark,
            lastKnownPath: record.lastKnownPath,
            relativePath: record.relativePath,
            fingerprint: record.fingerprint,
            durationFrames: clip.sourceMediaFrameCount > 0
                ? clip.sourceMediaFrameCount
                : record.durationFrames,
            fpsNumerator: Int(rate.numerator),
            fpsDenominator: Int(rate.denominator),
            width: record.width,
            height: record.height
        )
    }

    static func fingerprint(at url: URL, size: Int64) -> TaptionFinalierMediaFingerprint? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let sample = TaptionFinalierMediaFingerprint.sampleLength
        guard let head = try? handle.read(upToCount: sample) else { return nil }
        do { try handle.seek(toOffset: UInt64(max(0, size - Int64(sample)))) } catch { return nil }
        guard let tail = try? handle.read(upToCount: sample) else { return nil }
        return TaptionFinalierMediaFingerprint(byteSize: size, head: head, tail: tail)
    }
}
