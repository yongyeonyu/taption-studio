import Foundation

/// One media file the generated LumaFusion package must embed.
///
/// A `.lfpackage` clip can only reference media that travels inside the package
/// (`file://~DOC~/UserMedia/Finder/<packagedFilename>`), so every source the
/// timeline uses has to be copied into the archive under a name the clip
/// references. `url` is deliberately the URL object the app still holds for that
/// source — a document-picker or bookmark URL carries its sandbox extension only
/// on the original object, so re-deriving it (for example through
/// `standardizedFileURL`) loses the right to read a Files-imported video that
/// lives outside the app container.
nonisolated struct LumaProjectExportMediaSource: Equatable, Sendable {
    let packagedFilename: String
    let url: URL

    nonisolated init(packagedFilename: String, url: URL) {
        self.packagedFilename = packagedFilename
        self.url = url
    }
}

/// Why a Luma package cannot be produced from the current media selection.
nonisolated enum LumaProjectExportSourceBlock: Equatable, Sendable {
    /// No media is loaded at all.
    case noVideoLoaded
    /// The only source is a Photos asset: it has no file the package can embed.
    case photoLibraryOnly
    /// A multi-source timeline mixes in a Photos-backed clip.
    case photoLibraryClipInTimeline
}

nonisolated enum LumaProjectExportSourceResolution: Equatable, Sendable {
    case sources([LumaProjectExportMediaSource])
    case blocked(LumaProjectExportSourceBlock)
}

/// Decides which media files a new LumaFusion package must embed, and under
/// which packaged filename each timeline clip references them.
nonisolated enum LumaProjectExportSourcePolicy {
    /// Resolution table:
    ///
    /// | selection | result |
    /// |---|---|
    /// | nothing loaded | `.blocked(.noVideoLoaded)` |
    /// | Photos-only video | `.blocked(.photoLibraryOnly)` |
    /// | Files video, no edit clips | one source (the primary file) |
    /// | Files video, same-source cuts | one source (packaged once) |
    /// | multi-source Files timeline | one source per distinct file |
    /// | timeline containing a Photos clip | `.blocked(.photoLibraryClipInTimeline)` |
    ///
    /// `scopeCarryingURLs` are the URL objects the app currently holds (the
    /// selected media URL and the active import scopes). A resolved source
    /// prefers the matching held object so security-scoped access can still be
    /// taken for a file outside the app container.
    nonisolated static func resolve(
        primaryVideoURL: URL?,
        photoLibraryVideoIdentifier: String?,
        clipSourceURLs: [URL?],
        scopeCarryingURLs: [URL] = []
    ) -> LumaProjectExportSourceResolution {
        guard let primaryVideoURL, primaryVideoURL.isFileURL else {
            return .blocked(
                photoLibraryVideoIdentifier == nil ? .noVideoLoaded : .photoLibraryOnly
            )
        }
        if clipSourceURLs.contains(where: { url in
            guard let url else { return false }
            return !url.isFileURL
        }) {
            return .blocked(.photoLibraryClipInTimeline)
        }

        var sources: [LumaProjectExportMediaSource] = []
        var indexByKey: [String: Int] = [:]
        var usedFilenames: Set<String> = []

        func add(_ url: URL) {
            let resolvedURL = scopeCarryingURL(for: url, in: scopeCarryingURLs)
            let key = sourceKey(for: resolvedURL)
            guard indexByKey[key] == nil else { return }
            let filename = uniqueFilename(
                for: resolvedURL.lastPathComponent,
                used: &usedFilenames
            )
            indexByKey[key] = sources.count
            sources.append(
                LumaProjectExportMediaSource(packagedFilename: filename, url: resolvedURL)
            )
        }

        if clipSourceURLs.isEmpty {
            add(primaryVideoURL)
        } else {
            for clipSourceURL in clipSourceURLs {
                add(clipSourceURL ?? primaryVideoURL)
            }
        }
        return .sources(sources)
    }

    /// Packaged filename a clip must reference. `nil` clip sources fall back to
    /// the primary video, matching the single-clip export.
    nonisolated static func packagedFilename(
        forClipSource clipSourceURL: URL?,
        primaryVideoURL: URL,
        in sources: [LumaProjectExportMediaSource]
    ) -> String {
        let url = clipSourceURL ?? primaryVideoURL
        let key = sourceKey(for: url)
        if let match = sources.first(where: { sourceKey(for: $0.url) == key }) {
            return match.packagedFilename
        }
        return url.lastPathComponent
    }

    nonisolated static func sourceKey(for url: URL) -> String {
        url.standardizedFileURL.path
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    private nonisolated static func scopeCarryingURL(
        for url: URL,
        in candidates: [URL]
    ) -> URL {
        let key = sourceKey(for: url)
        return candidates.first { sourceKey(for: $0) == key } ?? url
    }

    /// Two different files named `clip.mov` must not collapse onto one packaged
    /// entry, or the second clip would silently play the first file's media.
    private nonisolated static func uniqueFilename(
        for filename: String,
        used: inout Set<String>
    ) -> String {
        let base = filename.isEmpty ? "media" : filename
        if used.insert(base.lowercased()).inserted {
            return base
        }
        let name = (base as NSString).deletingPathExtension
        let ext = (base as NSString).pathExtension
        var suffix = 2
        while true {
            let candidate = ext.isEmpty ? "\(name)-\(suffix)" : "\(name)-\(suffix).\(ext)"
            if used.insert(candidate.lowercased()).inserted {
                return candidate
            }
            suffix += 1
        }
    }
}

/// Why a resolved source set cannot be written into a package right now.
nonisolated enum LumaProjectExportPreflightFailure: Equatable, Sendable {
    case unreadableSource(filename: String)
    case mediaTooLarge(filename: String)
    case packageTooLarge
    case insufficientFreeSpace(requiredByteCount: Int64, availableByteCount: Int64)
}

/// Size, readability and free-space gate for a Luma package write.
nonisolated enum LumaProjectExportPreflight {
    /// The `.lfpackage` store-ZIP writer is 32-bit: a single entry and the whole
    /// package must both stay inside `UInt32` sizes/offsets.
    nonisolated static let maximumEntryByteCount = Int64(UInt32.max)
    nonisolated static let freeSpaceHeadroomByteCount: Int64 = 64 * 1024 * 1024

    /// `availableByteCount == nil` means the free-space sample is unavailable and
    /// the write proceeds, matching the model-download preflight contract.
    nonisolated static func evaluate(
        sources: [LumaProjectExportMediaSource],
        byteCount: (URL) -> Int64?,
        availableByteCount: Int64?
    ) -> LumaProjectExportPreflightFailure? {
        var totalByteCount: Int64 = 0
        for source in sources {
            guard let size = byteCount(source.url) else {
                return .unreadableSource(filename: source.packagedFilename)
            }
            guard size <= maximumEntryByteCount else {
                return .mediaTooLarge(filename: source.packagedFilename)
            }
            totalByteCount += size
        }
        guard totalByteCount <= maximumEntryByteCount else {
            return .packageTooLarge
        }
        guard let availableByteCount else { return nil }
        let requiredByteCount = totalByteCount + freeSpaceHeadroomByteCount
        guard availableByteCount < requiredByteCount else { return nil }
        return .insufficientFreeSpace(
            requiredByteCount: requiredByteCount,
            availableByteCount: availableByteCount
        )
    }

    /// Byte count of a readable regular file; `nil` when the file is missing or
    /// the current sandbox cannot open it.
    nonisolated static func readableByteCount(
        at url: URL,
        fileManager: FileManager = .default
    ) -> Int64? {
        guard let size = (try? fileManager.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?
            .int64Value else {
            return nil
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        try? handle.close()
        return size
    }
}
