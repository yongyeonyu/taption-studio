import Foundation
import FinalierPackageIO
import FinalierProjectFormatKit

/// The ONLY place that derives paths for a `.finalier` project.
///
/// Truth lives in the package generations. Everything else an app session
/// needs is derived from the package URL here:
///
/// - `workingDirectory(for:)`: an app-private working set that mirrors the
///   blob-class sidecar assets (VAD, source subtitles, speaker recognition,
///   audio enhancement, avatar packs) in the file layout their stores already
///   read and write. Open rebuilds it from the head generation; save publishes
///   its files as blobs of the next generation. It lives in Application Support
///   (not Caches) because an OS purge while a project is open would otherwise
///   silently drop blobs from the next generation.
/// - `derivedDirectory(for:)`: regenerable caches (waveform peaks, NLE clip-edit
///   cache, home poster) in `Caches/Finalier/<projectID>`. Never inside the
///   package, never hashed, safe to delete at any time.
nonisolated enum FinalierProjectPaths {
    static let packageExtension = TaptionFinalierPackageLayout.packageExtension

    // Fixed names of canonical documents that live in generation slots instead
    // of the working set.
    static let translationFilename = SubtitleTranslationTrackStore.filename
    static let browserMetadataFilename = "project-browser-metadata.json"

    static let speechTimelineAnalysisRole = "speech-timeline-analysis.json"
    static let recognitionBaselineRole = "recognition-original-subtitles.json"
    /// JAM1125A01: app-owned typing-effect selection. Absent = no effect.
    static let subtitleTypingEffectRole = "subtitle-typing-effect.json"
    /// EMPHDS1213: app-owned inline emphasis of caption words. Absent = none.
    static let subtitleEmphasisRole = "subtitle-emphasis.json"
    /// TXTDCR1205: text stickers and decoration. Schema and codec belong to
    /// `FinalierDecorKit`; absent = no decoration.
    static let decorRole = "decor.json"

    private static let lock = NSLock()
    nonisolated(unsafe) private static var pendingProjectIDs: [String: UUID] = [:]
    nonisolated(unsafe) private static var applicationSupportOverride: URL?
    nonisolated(unsafe) private static var cachesOverride: URL?

    // MARK: Roots

    /// Test seam. Pass nil to restore the real roots.
    static func overrideRoots(applicationSupport: URL?, caches: URL?) {
        lock.lock()
        defer { lock.unlock() }
        applicationSupportOverride = applicationSupport
        cachesOverride = caches
    }

    private static var workingRoot: URL {
        lock.lock()
        let override = applicationSupportOverride
        lock.unlock()
        let base = override
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("Finalier", isDirectory: true)
            .appendingPathComponent("Working", isDirectory: true)
    }

    private static var cachesRoot: URL {
        lock.lock()
        let override = cachesOverride
        lock.unlock()
        let base = override
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Finalier", isDirectory: true)
    }

    // MARK: Identity

    /// The one URL spelling of a package: standardized and WITHOUT a trailing
    /// directory slash. `URL ==` distinguishes `x.finalier` from `x.finalier/`,
    /// and a package is a directory, so URLs from directory enumeration carry
    /// the slash while URLs built by `appendingPathComponent` do not.
    static func canonicalPackageURL(_ url: URL) -> URL {
        URL(fileURLWithPath: url.standardizedFileURL.path, isDirectory: false)
    }

    static func isPackageURL(_ url: URL?) -> Bool {
        url?.pathExtension.lowercased() == packageExtension
    }

    /// `projectID` of an existing package; for a package that does not exist yet,
    /// a stable pending id that the first publish adopts (`FinalierPackage.create`).
    static func projectID(for packageURL: URL) -> UUID {
        if let manifest = try? FinalierPackage(url: packageURL).readManifest() {
            return manifest.projectID
        }
        lock.lock()
        defer { lock.unlock() }
        let key = packageURL.standardizedFileURL.path
        if let existing = pendingProjectIDs[key] { return existing }
        let minted = UUID()
        pendingProjectIDs[key] = minted
        return minted
    }

    static func discardPendingProjectID(for packageURL: URL) {
        lock.lock()
        defer { lock.unlock() }
        pendingProjectIDs[packageURL.standardizedFileURL.path] = nil
    }

    // MARK: Directories

    /// Keyed by `projectID` AND the package location: two packages with one
    /// identity (a Files copy, a queue checkpoint copy) must never share, and so
    /// clobber, one working set. A rename relocates the working set
    /// (`relocateWorkingSet`); any other move rebuilds it at the next open.
    static func workingDirectory(for packageURL: URL) -> URL {
        workingDirectory(forProjectID: projectID(for: packageURL), packageURL: packageURL)
    }

    static func workingDirectory(forProjectID projectID: UUID, packageURL: URL) -> URL {
        workingRoot.appendingPathComponent(
            "\(projectID.uuidString.lowercased())-\(locationKey(packageURL))",
            isDirectory: true
        )
    }

    /// First 8 hex characters of SHA-256 over the canonical package path.
    static func locationKey(_ packageURL: URL) -> String {
        var existingAncestor = packageURL.standardizedFileURL
        var missingComponents: [String] = []
        while existingAncestor.pathComponents.count > 1,
              !FileManager.default.fileExists(atPath: existingAncestor.path) {
            missingComponents.append(existingAncestor.lastPathComponent)
            existingAncestor.deleteLastPathComponent()
        }
        var resolved = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
        for component in missingComponents.reversed() { resolved.appendPathComponent(component) }
        return String(
            TaptionFinalierPackageLayout.sha256Hex(Data(resolved.standardizedFileURL.path.utf8)).prefix(8)
        )
    }

    /// Moves the working set along with a renamed package.
    static func relocateWorkingSet(
        projectID: UUID,
        from oldURL: URL,
        to newURL: URL,
        fileManager: FileManager = .default
    ) {
        let old = workingDirectory(forProjectID: projectID, packageURL: oldURL)
        let new = workingDirectory(forProjectID: projectID, packageURL: newURL)
        guard old != new, fileManager.fileExists(atPath: old.path) else { return }
        try? fileManager.removeItem(at: new)
        try? fileManager.moveItem(at: old, to: new)
    }

    static func derivedDirectory(for packageURL: URL) -> URL {
        derivedDirectory(forProjectID: projectID(for: packageURL))
    }

    static func derivedDirectory(forProjectID projectID: UUID) -> URL {
        cachesRoot.appendingPathComponent(projectID.uuidString.lowercased(), isDirectory: true)
    }

    /// Removes the working set, derived caches and any pending identity of a
    /// package location (project deletion, test cleanup).
    static func removeState(for packageURL: URL, fileManager: FileManager = .default) {
        removeWorkingSet(
            forProjectID: projectID(for: packageURL),
            packageURL: packageURL,
            fileManager: fileManager
        )
        discardPendingProjectID(for: packageURL)
    }

    static func removeWorkingSet(
        forProjectID projectID: UUID,
        packageURL: URL,
        fileManager: FileManager = .default
    ) {
        let working = workingDirectory(forProjectID: projectID, packageURL: packageURL)
        try? fileManager.removeItem(at: working)
        removeWorkingSetDebris(beside: working, fileManager: fileManager)
        try? fileManager.removeItem(at: derivedDirectory(forProjectID: projectID))
    }

    /// Removes the staging (`.new-`, `.adopt-`) and parked (`.old-`) copies that
    /// a killed working-set rebuild, Save As adoption or swap left beside
    /// `workingDirectory`. Nothing reads them, they live in Application Support
    /// (never purged) and each can hold the whole working set (enhanced audio,
    /// avatar packs).
    static func removeWorkingSetDebris(
        beside workingDirectory: URL,
        fileManager: FileManager = .default
    ) {
        let parent = workingDirectory.deletingLastPathComponent()
        let stem = ".\(workingDirectory.lastPathComponent)."
        guard let names = try? fileManager.contentsOfDirectory(atPath: parent.path) else { return }
        for name in names where name.hasPrefix(stem) {
            let marker = name.dropFirst(stem.count)
            guard marker.hasPrefix("new-") || marker.hasPrefix("old-") || marker.hasPrefix("adopt-") else {
                continue
            }
            try? fileManager.removeItem(at: parent.appendingPathComponent(name, isDirectory: true))
        }
    }

    /// Creates the working directory (excluded from backup) when missing.
    @discardableResult
    static func ensureWorkingDirectory(
        for packageURL: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        let directory = workingDirectory(for: packageURL)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var excluded = directory
        try? excluded.setResourceValues(values)
        return directory
    }

    // MARK: Package-internal conveniences

    /// `<package>/Media/<mediaID>/<file>` for a managed record.
    static func managedMediaURL(packageURL: URL, record: TaptionFinalierMediaRecord) -> URL? {
        guard record.mode == .managed,
              let relative = record.relativePath,
              TaptionFinalierPackageLayout.isSafeRelativePath(relative) else { return nil }
        return packageURL.appendingPathComponent(relative)
    }

    // MARK: Working set <-> blob roles

    /// `/` becomes `|` (one byte per separator), `%` and `|` are escaped.
    static func blobRole(forWorkingRelativePath path: String) -> String {
        path
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "|", with: "%7C")
            .replacingOccurrences(of: "/", with: "|")
    }

    /// Inverse of `blobRole`. Nil when the decoded path is not a safe relative path.
    static func workingRelativePath(forBlobRole role: String) -> String? {
        let decoded = role
            .replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: "%7C", with: "|")
            .replacingOccurrences(of: "%25", with: "%")
        return TaptionFinalierPackageLayout.isSafeRelativePath(decoded) ? decoded : nil
    }

    struct WorkingFile: Equatable, Sendable {
        let relativePath: String
        let url: URL
    }

    /// Regular files of the working set that belong in blobs. Hidden staging
    /// names, atomic-write temporaries and the two documents that live in
    /// generation slots are excluded.
    static func blobWorkingFiles(
        in directory: URL,
        excludingTopLevelDirectory excluded: String? = nil,
        fileManager: FileManager = .default
    ) -> [WorkingFile] {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: []
        ) else { return [] }
        let rootPath = directory.standardizedFileURL.path
        var files: [WorkingFile] = []
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey])
            let standardized = url.standardizedFileURL.path
            guard standardized.hasPrefix(rootPath + "/") else { continue }
            let relative = String(standardized.dropFirst(rootPath.count + 1))
            let components = relative.split(separator: "/").map(String.init)
            if components.contains(where: { $0.hasPrefix(".") }) {
                if values?.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            if let excluded, components.first == excluded {
                if values?.isDirectory == true { enumerator.skipDescendants() }
                continue
            }
            guard values?.isRegularFile == true else { continue }
            let name = components.last ?? relative
            if name.contains(".tmp-") || name.contains(".backup-") || name.hasSuffix(".partial") {
                continue
            }
            if components.count == 1,
               name == translationFilename || name == browserMetadataFilename {
                continue
            }
            files.append(WorkingFile(relativePath: relative, url: url))
        }
        return files.sorted { $0.relativePath < $1.relativePath }
    }
}
