import Foundation

/// Document-package (bundle) layout for a Taption project — the `.fcpbundle`-style
/// wrapper that makes a project a *single* item in Files while keeping its internal
/// folder structure. A package directory `<name>.taptionproj` contains exactly one
/// `.fcpxml` spine plus its sibling `<name>.assets/` tree (srt / manifest /
/// `taption-project.json` / VAD / markers / recorded audio / …).
///
/// The inner `.fcpxml` URL — not the package URL — remains the project's identity
/// everywhere in the app: `TaptionFCPXMLProjectWriter` derives `<name>.assets`
/// as a sibling of the `.fcpxml`, so nesting both inside the package keeps the
/// writer/reader untouched and incremental save intact. This enum only owns the
/// package↔inner mapping and the one-time migration of legacy *loose* projects
/// (a top-level `<name>.fcpxml` + sibling `<name>.assets/` sitting directly in the
/// managed project directory) into packages.
nonisolated enum TaptionProjectPackage {
    /// The document-package extension. Declared as a `com.apple.package`-conforming
    /// UTType in Info.plist so Files/iCloud treat it as one file.
    static let fileExtension = "taptionproj"

    /// The canonical spine extension carried inside a package (and used by legacy
    /// loose projects).
    static let innerProjectExtension = "fcpxml"

    /// True when `url` names a `.taptionproj` package directory.
    static func isPackageURL(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == fileExtension
    }

    /// True when `fcpxmlURL` lives directly inside a `.taptionproj` package.
    static func isPackagedInnerFCPXMLURL(_ fcpxmlURL: URL) -> Bool {
        enclosingPackageURL(forInnerFCPXML: fcpxmlURL) != nil
    }

    /// The enclosing `.taptionproj` package for an inner `.fcpxml`, or `nil` when
    /// the `.fcpxml` is a legacy loose project (parent is not a package).
    static func enclosingPackageURL(forInnerFCPXML fcpxmlURL: URL) -> URL? {
        let parent = fcpxmlURL.deletingLastPathComponent()
        return isPackageURL(parent) ? parent.standardizedFileURL : nil
    }

    /// Resolves the single canonical `.fcpxml` spine inside a package directory.
    /// Prefers `<stem>.fcpxml` (the name minted for new packages) but falls back to
    /// the sole `.fcpxml` present, so a migrated project whose inner name differs
    /// from the package stem still resolves. Returns `nil` when the package holds no
    /// `.fcpxml`.
    static func innerFCPXMLURL(
        forPackage packageURL: URL,
        fileManager: FileManager = .default
    ) -> URL? {
        let stem = packageURL.deletingPathExtension().lastPathComponent
        let preferred = packageURL.appendingPathComponent("\(stem).\(innerProjectExtension)")
        if fileManager.fileExists(atPath: preferred.path) {
            return preferred.standardizedFileURL
        }
        guard let entries = try? fileManager.contentsOfDirectory(
            at: packageURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        return entries
            .filter { $0.pathExtension.lowercased() == innerProjectExtension }
            .map { $0.standardizedFileURL }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first
    }

    /// The inner `.fcpxml` URL to mint for a *new* package named `stem` in
    /// `directory`. The package itself is created lazily by the writer (which makes
    /// the `.fcpxml`'s parent directory).
    static func newInnerFCPXMLURL(stem: String, in directory: URL) -> URL {
        let packageURL = directory
            .appendingPathComponent("\(stem).\(fileExtension)", isDirectory: true)
        return packageURL
            .appendingPathComponent("\(stem).\(innerProjectExtension)")
            .standardizedFileURL
    }

    /// One legacy→package move, recorded so callers can remap absolute-path state
    /// (Recent list entries, bookmarks) that referenced the pre-migration `.fcpxml`.
    struct Migration: Equatable, Sendable {
        /// The loose `<name>.fcpxml` URL before migration.
        let previousInnerURL: URL
        /// The inner `<name>.fcpxml` URL after it moved into the package.
        let newInnerURL: URL
        /// The enclosing `.taptionproj` package.
        let packageURL: URL
    }

    /// Wraps a single loose `<name>.fcpxml` (+ sibling `<name>.assets/`) into a
    /// `<name>.taptionproj` package, moving both inside. Idempotent: a `.fcpxml`
    /// already inside a package is returned unchanged (no `Migration`). Uses cheap
    /// same-directory renames with best-effort rollback so a mid-move failure leaves
    /// the original loose layout intact rather than a half-formed package.
    @discardableResult
    static func migrateLooseProject(
        fcpxmlURL: URL,
        fileManager: FileManager = .default
    ) throws -> Migration? {
        let looseURL = fcpxmlURL.standardizedFileURL
        // Already packaged (or not an `.fcpxml`): nothing to do.
        guard looseURL.pathExtension.lowercased() == innerProjectExtension,
              enclosingPackageURL(forInnerFCPXML: looseURL) == nil,
              fileManager.fileExists(atPath: looseURL.path) else {
            return nil
        }

        let directory = looseURL.deletingLastPathComponent()
        let stem = looseURL.deletingPathExtension().lastPathComponent
        let packageURL = uniquePackageURL(stem: stem, in: directory, fileManager: fileManager)

        try fileManager.createDirectory(at: packageURL, withIntermediateDirectories: true)

        let movedFCPXMLURL = packageURL.appendingPathComponent(looseURL.lastPathComponent)
        do {
            try fileManager.moveItem(at: looseURL, to: movedFCPXMLURL)
        } catch {
            // Package dir is still empty — remove it so we don't leave a stray shell.
            try? fileManager.removeItem(at: packageURL)
            throw error
        }

        // Move the sibling assets tree (srt / manifest / state / backups / audio).
        let looseAssetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: looseURL)
        if fileManager.fileExists(atPath: looseAssetsURL.path) {
            let movedAssetsURL = packageURL.appendingPathComponent(looseAssetsURL.lastPathComponent)
            do {
                try fileManager.moveItem(at: looseAssetsURL, to: movedAssetsURL)
            } catch {
                // Roll the spine back out so the loose project survives intact.
                try? fileManager.moveItem(at: movedFCPXMLURL, to: looseURL)
                try? fileManager.removeItem(at: packageURL)
                throw error
            }
        }

        return Migration(
            previousInnerURL: looseURL,
            newInnerURL: movedFCPXMLURL.standardizedFileURL,
            packageURL: packageURL.standardizedFileURL
        )
    }

    /// Migrates every legacy loose `.fcpxml` sitting directly in `directory` into a
    /// package. Packages and non-project files are skipped. Returns one `Migration`
    /// per project actually moved (empty when the directory is already fully
    /// packaged or missing). A single project's failure is surfaced but does not
    /// abort the sweep — the remaining projects still migrate.
    @discardableResult
    static func migrateLooseProjects(
        in directory: URL,
        fileManager: FileManager = .default
    ) -> [Migration] {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var migrations: [Migration] = []
        for entry in entries where entry.pathExtension.lowercased() == innerProjectExtension {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            guard !isDirectory else { continue }
            if let migration = try? migrateLooseProject(fcpxmlURL: entry, fileManager: fileManager) {
                migrations.append(migration)
            }
        }
        return migrations.sorted { $0.previousInnerURL.path < $1.previousInnerURL.path }
    }

    /// A `<stem>.taptionproj` URL free of collisions in `directory`, suffixing
    /// ` 2`, ` 3`, … only when the base name already exists (never expected in the
    /// managed directory, where project stems are unique — a guard against a prior
    /// partial migration rather than normal operation).
    private static func uniquePackageURL(
        stem: String,
        in directory: URL,
        fileManager: FileManager
    ) -> URL {
        let base = directory.appendingPathComponent("\(stem).\(fileExtension)", isDirectory: true)
        guard fileManager.fileExists(atPath: base.path) else { return base }
        var index = 2
        while true {
            let candidate = directory
                .appendingPathComponent("\(stem) \(index).\(fileExtension)", isDirectory: true)
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }
}
