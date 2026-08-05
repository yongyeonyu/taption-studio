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

/// One timeline clip's media reference, carried with its clip id so a refusal
/// can name the offending clip instead of blaming the whole project.
nonisolated struct LumaProjectExportClipSource: Equatable, Sendable {
    let clipID: String
    let sourceURL: URL?

    nonisolated init(clipID: String, sourceURL: URL?) {
        self.clipID = clipID
        self.sourceURL = sourceURL
    }
}

/// Where a clip's media comes from, as the export sees it.
nonisolated enum LumaProjectExportSourceOrigin: String, Equatable, Sendable {
    /// A real file the package can embed.
    case file
    /// A Photos asset (`ph://`): no file to embed.
    case photoLibrary = "photos"
    /// No usable reference at all (no clip URL and no file-backed primary).
    case unresolved
}

/// Why a Luma package cannot be produced from the current media selection.
nonisolated enum LumaProjectExportSourceBlock: Equatable, Sendable {
    /// No media is loaded at all.
    case noVideoLoaded
    /// The only source is a Photos asset: it has no file the package can embed.
    case photoLibraryOnly
    /// One timeline clip has no file the package can embed. Named, because a
    /// multi-clip project is otherwise exportable and the owner needs to know
    /// which clip to replace.
    case unpackageableClip(clipID: String, origin: LumaProjectExportSourceOrigin)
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
    /// | nothing loaded, no clips | `.blocked(.noVideoLoaded)` |
    /// | Photos-only video, no clips | `.blocked(.photoLibraryOnly)` |
    /// | Files video, no edit clips | one source (the primary file) |
    /// | Files video, same-source cuts | one source (packaged once) |
    /// | multi-source Files timeline | one source per distinct file |
    /// | Files timeline whose primary selection is Photos-backed | the timeline's own file sources |
    /// | timeline containing a Photos clip | `.blocked(.unpackageableClip)` naming that clip |
    ///
    /// The timeline's own clip references decide first, and the primary
    /// selection is only a fallback for a clip that carries none. A multi-clip
    /// project keeps `selectedVideoURL == nil` with a Photos identifier whenever
    /// the manifest's primary path no longer resolves or any single clip ever
    /// came from Photos (`projectPhotoLibraryVideoIdentifier`), so judging the
    /// project by that primary reference alone refused Files-backed timelines.
    ///
    /// `scopeCarryingURLs` are the URL objects the app currently holds (the
    /// selected media URL and the active import scopes). A resolved source
    /// prefers the matching held object so security-scoped access can still be
    /// taken for a file outside the app container.
    nonisolated static func resolve(
        primaryVideoURL: URL?,
        photoLibraryVideoIdentifier: String?,
        clipSources: [LumaProjectExportClipSource],
        scopeCarryingURLs: [URL] = []
    ) -> LumaProjectExportSourceResolution {
        let fileBackedPrimaryURL = (primaryVideoURL?.isFileURL == true) ? primaryVideoURL : nil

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

        guard !clipSources.isEmpty else {
            guard let fileBackedPrimaryURL else {
                return .blocked(
                    photoLibraryVideoIdentifier == nil ? .noVideoLoaded : .photoLibraryOnly
                )
            }
            add(fileBackedPrimaryURL)
            return .sources(sources)
        }

        for clipSource in clipSources {
            guard let url = clipSource.sourceURL ?? fileBackedPrimaryURL else {
                return .blocked(
                    .unpackageableClip(clipID: clipSource.clipID, origin: .unresolved)
                )
            }
            guard url.isFileURL else {
                return .blocked(
                    .unpackageableClip(clipID: clipSource.clipID, origin: origin(of: url))
                )
            }
            add(url)
        }
        return .sources(sources)
    }

    /// Convenience for callers that only have ordered clip URLs (the exporter's
    /// own spine input and its tests).
    nonisolated static func resolve(
        primaryVideoURL: URL?,
        photoLibraryVideoIdentifier: String?,
        clipSourceURLs: [URL?],
        scopeCarryingURLs: [URL] = []
    ) -> LumaProjectExportSourceResolution {
        resolve(
            primaryVideoURL: primaryVideoURL,
            photoLibraryVideoIdentifier: photoLibraryVideoIdentifier,
            clipSources: clipSourceURLs.enumerated().map { index, url in
                LumaProjectExportClipSource(clipID: "clip_\(index)", sourceURL: url)
            },
            scopeCarryingURLs: scopeCarryingURLs
        )
    }

    nonisolated static func origin(of url: URL?) -> LumaProjectExportSourceOrigin {
        guard let url else { return .unresolved }
        if url.isFileURL { return .file }
        return url.scheme?.lowercased() == "ph" ? .photoLibrary : .unresolved
    }

    /// Per-clip origin trace for the diagnostics row: `clip_1=file,clip_2=photos`.
    /// Bounded to the first 12 clips so a long timeline cannot inflate the log.
    nonisolated static func originDiagnostics(
        clipSources: [LumaProjectExportClipSource],
        primaryVideoURL: URL?
    ) -> String {
        let fileBackedPrimaryURL = (primaryVideoURL?.isFileURL == true) ? primaryVideoURL : nil
        guard !clipSources.isEmpty else {
            return "primary=\(origin(of: primaryVideoURL).rawValue)"
        }
        let traced = clipSources.prefix(12).map { clipSource in
            "\(clipSource.clipID)=\(origin(of: clipSource.sourceURL ?? fileBackedPrimaryURL).rawValue)"
        }
        let suffix = clipSources.count > 12 ? ",+\(clipSources.count - 12)" : ""
        return traced.joined(separator: ",") + suffix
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
