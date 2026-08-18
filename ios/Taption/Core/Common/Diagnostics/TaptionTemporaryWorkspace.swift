import Foundation

struct TaptionTemporaryWorkspaceUsage: Equatable, Sendable {
    let byteCount: Int64
    let fileCount: Int

    nonisolated static let empty = TaptionTemporaryWorkspaceUsage(byteCount: 0, fileCount: 0)

    nonisolated static func == (
        lhs: TaptionTemporaryWorkspaceUsage,
        rhs: TaptionTemporaryWorkspaceUsage
    ) -> Bool {
        lhs.byteCount == rhs.byteCount && lhs.fileCount == rhs.fileCount
    }

    nonisolated func adding(_ other: TaptionTemporaryWorkspaceUsage) -> TaptionTemporaryWorkspaceUsage {
        TaptionTemporaryWorkspaceUsage(
            byteCount: byteCount + other.byteCount,
            fileCount: fileCount + other.fileCount
        )
    }
}

private nonisolated final class TaptionManagedCacheActivePathRegistry:
    @unchecked Sendable
{
    private let lock = NSLock()
    private var paths: Set<String> = []

    func begin(_ url: URL) {
        lock.lock()
        paths.insert(url.standardizedFileURL.path)
        lock.unlock()
    }

    func end(_ url: URL) {
        lock.lock()
        paths.remove(url.standardizedFileURL.path)
        lock.unlock()
    }

    func contains(_ url: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return paths.contains(url.standardizedFileURL.path)
    }
}

/// One short transaction boundary per managed media-cache root. Large files
/// are copied into sibling staging directories before entering this boundary;
/// lookup, final publication, trimming and explicit cleanup remain serialized.
/// A generation token makes an explicit clear win over every store that began
/// before that clear without waiting for its file copy to finish.
nonisolated enum TaptionManagedCacheTransactionCoordinator {
    struct GenerationToken: Equatable, Sendable {
        fileprivate let rootPath: String
        fileprivate let value: UInt64
    }

    private static let encodedMediaRootLock = NSLock()
    private static let previewProxyRootLock = NSLock()
    private static let encodedMediaStagingEntries =
        TaptionManagedCacheActivePathRegistry()
    private static let previewProxyStagingEntries =
        TaptionManagedCacheActivePathRegistry()
    private static var encodedMediaGenerationByRoot: [String: UInt64] = [:]
    private static var previewProxyGenerationByRoot: [String: UInt64] = [:]

    private static func pruneGenerationState<T>(
        _ generations: inout [String: T],
        keeping rootPath: String
    ) {
        guard generations.count > 64 else { return }
        generations = generations.filter { $0.key == rootPath }
    }

    static func beginEncodedMediaStore(
        root: URL
    ) -> GenerationToken {
        encodedMediaRootLock.lock()
        defer { encodedMediaRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &encodedMediaGenerationByRoot,
            keeping: rootPath
        )
        return GenerationToken(
            rootPath: rootPath,
            value: encodedMediaGenerationByRoot[rootPath, default: 0]
        )
    }

    static func beginPreviewProxyStore(
        root: URL
    ) -> GenerationToken {
        previewProxyRootLock.lock()
        defer { previewProxyRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &previewProxyGenerationByRoot,
            keeping: rootPath
        )
        return GenerationToken(
            rootPath: rootPath,
            value: previewProxyGenerationByRoot[rootPath, default: 0]
        )
    }

    static func beginEncodedMediaStaging(_ url: URL) {
        encodedMediaStagingEntries.begin(url)
    }

    static func endEncodedMediaStaging(_ url: URL) {
        encodedMediaStagingEntries.end(url)
    }

    static func isEncodedMediaStagingActive(_ url: URL) -> Bool {
        encodedMediaStagingEntries.contains(url)
    }

    static func beginPreviewProxyStaging(_ url: URL) {
        previewProxyStagingEntries.begin(url)
    }

    static func endPreviewProxyStaging(_ url: URL) {
        previewProxyStagingEntries.end(url)
    }

    static func isPreviewProxyStagingActive(_ url: URL) -> Bool {
        previewProxyStagingEntries.contains(url)
    }

    @discardableResult
    static func withEncodedMediaRoot<T>(
        root: URL,
        _ operation: () throws -> T
    ) rethrows -> T {
        encodedMediaRootLock.lock()
        defer { encodedMediaRootLock.unlock() }
        return try operation()
    }

    @discardableResult
    static func withPreviewProxyRoot<T>(
        root: URL,
        _ operation: () throws -> T
    ) rethrows -> T {
        previewProxyRootLock.lock()
        defer { previewProxyRootLock.unlock() }
        return try operation()
    }

    @discardableResult
    static func publishEncodedMedia<T>(
        root: URL,
        generation: GenerationToken,
        _ operation: () throws -> T
    ) rethrows -> T? {
        encodedMediaRootLock.lock()
        defer { encodedMediaRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &encodedMediaGenerationByRoot,
            keeping: rootPath
        )
        guard generation.rootPath == rootPath,
              generation.value
                == encodedMediaGenerationByRoot[rootPath, default: 0] else {
            return nil
        }
        return try operation()
    }

    @discardableResult
    static func publishPreviewProxy<T>(
        root: URL,
        generation: GenerationToken,
        _ operation: () throws -> T
    ) rethrows -> T? {
        previewProxyRootLock.lock()
        defer { previewProxyRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &previewProxyGenerationByRoot,
            keeping: rootPath
        )
        guard generation.rootPath == rootPath,
              generation.value
                == previewProxyGenerationByRoot[rootPath, default: 0] else {
            return nil
        }
        return try operation()
    }

    @discardableResult
    static func clearEncodedMediaRoot<T>(
        root: URL,
        _ operation: () throws -> T
    ) rethrows -> T {
        encodedMediaRootLock.lock()
        defer { encodedMediaRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &encodedMediaGenerationByRoot,
            keeping: rootPath
        )
        encodedMediaGenerationByRoot[rootPath, default: 0] &+= 1
        return try operation()
    }

    @discardableResult
    static func clearPreviewProxyRoot<T>(
        root: URL,
        _ operation: () throws -> T
    ) rethrows -> T {
        previewProxyRootLock.lock()
        defer { previewProxyRootLock.unlock() }
        let rootPath = canonicalPath(root)
        pruneGenerationState(
            &previewProxyGenerationByRoot,
            keeping: rootPath
        )
        previewProxyGenerationByRoot[rootPath, default: 0] &+= 1
        return try operation()
    }

    private static func canonicalPath(_ root: URL) -> String {
        root.standardizedFileURL.path
    }
}

/// Bounded defaults keep all app-owned, reproducible media caches below 6 GiB
/// instead of the former additive 9 GiB. The AV1 lane retains enough room for
/// one large compatibility encode, while the shared preview root reserves 1
/// GiB for direct proxies and 2 GiB for multi-source seek proxies.
nonisolated enum TaptionManagedCacheBudgetPolicy {
    static let encodedMediaMaximumByteCount: Int64 =
        3 * 1_024 * 1_024 * 1_024
    static let previewProxyMaximumByteCount: Int64 =
        1 * 1_024 * 1_024 * 1_024
    static let nleSeekPreviewMaximumByteCount: Int64 =
        2 * 1_024 * 1_024 * 1_024
    static let aggregateMaximumByteCount: Int64 =
        encodedMediaMaximumByteCount
        + previewProxyMaximumByteCount
        + nleSeekPreviewMaximumByteCount
}

enum TaptionManagedCacheWorkspace {
    nonisolated static let betaDeviceTestFolderName = "TaptionBetaDeviceTest"
    nonisolated static let applicationCacheFolderName = "com.taption.studio"
    nonisolated static let e5rtCacheFolderName = "com.apple.e5rt.e5bundlecache"
    nonisolated static let encodedMediaCacheFolderName = "TaptionEncodedMedia"
    nonisolated static let previewProxyCacheFolderName = "TaptionPreviewProxies"
    nonisolated static let encodedMediaStagingFolderName = ".TaptionEncodedMediaStaging"
    nonisolated static let previewProxyStagingFolderName = ".TaptionPreviewProxyStaging"
    /// Rebuildable app caches that predate the managed media-cache namespace.
    /// They still live directly under Library/Caches and must participate in
    /// both the Settings usage total and an explicit Clear Cache transaction.
    nonisolated static let recreatableCacheFolderNames = [
        "TaptionWaveformPeakCache",
        "TaptionWaveformSpeechRegionCache",
        "TaptionWaveformSpeechRegionCombinedCache",
        "TaptionUILanguageCache",
        "TaptionHelpTranslationCache"
    ]
    /// Older export/import owners write crash-safe scratch directories directly
    /// under tmp instead of TaptionTemporaryWorkspace. Successful flows remove
    /// them; anything still present when the owner explicitly clears cache is
    /// disposable staging, never project or recovery truth.
    nonisolated static let temporaryArtifactFolderNames = [
        "TaptionProjectExports",
        "TaptionProjectImports",
        "TaptionLumaExports",
        "TaptionProjectCacheRestore"
    ]
    nonisolated static let temporaryArtifactFolderPrefixes = [
        "TaptionFinalCutExport-"
    ]
    nonisolated static let developerCoverageProfileExtension = "profraw"
    nonisolated static let developerCoverageProfileStaleAge: TimeInterval = 3_600

    nonisolated static func betaDeviceTestDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(betaDeviceTestFolderName, isDirectory: true)
    }

    nonisolated static func e5rtCacheDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(applicationCacheFolderName, isDirectory: true)
            .appendingPathComponent(e5rtCacheFolderName, isDirectory: true)
    }

    nonisolated static func encodedMediaCacheDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(encodedMediaCacheFolderName, isDirectory: true)
    }

    nonisolated static func previewProxyCacheDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(previewProxyCacheFolderName, isDirectory: true)
    }

    nonisolated static func encodedMediaStagingDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(encodedMediaStagingFolderName, isDirectory: true)
    }

    nonisolated static func previewProxyStagingDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(previewProxyStagingFolderName, isDirectory: true)
    }

    nonisolated static func automationDocumentDirectories(
        fileManager: FileManager = .default,
        documentsDirectoryURL: URL? = nil
    ) -> [URL] {
        let documents = documentsDirectoryURL
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory.appendingPathComponent("Documents", isDirectory: true)
        return [
            documents.appendingPathComponent("TaptionTests", isDirectory: true),
            documents.appendingPathComponent("test", isDirectory: true)
        ]
    }

    nonisolated static func recreatableCacheDirectories(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> [URL] {
        let root = resolvedCachesDirectory(
            fileManager: fileManager,
            override: cachesDirectoryURL
        )
        return recreatableCacheFolderNames.map {
            root.appendingPathComponent($0, isDirectory: true)
        }
    }

    nonisolated static func temporaryArtifactDirectories(
        fileManager: FileManager = .default,
        temporaryDirectoryURL: URL? = nil
    ) -> [URL] {
        let root = temporaryDirectoryURL ?? fileManager.temporaryDirectory
        guard let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries.filter { entry in
            let name = entry.lastPathComponent
            let matches = temporaryArtifactFolderNames.contains(name)
                || temporaryArtifactFolderPrefixes.contains(where: name.hasPrefix)
            guard matches,
                  let values = try? entry.resourceValues(
                    forKeys: [.isDirectoryKey, .isSymbolicLinkKey]
                  ) else {
                return false
            }
            return values.isDirectory == true && values.isSymbolicLink != true
        }
    }

    nonisolated static func usage(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        documentsDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date()
    ) -> TaptionTemporaryWorkspaceUsage {
        var total = directoryUsage(
            betaDeviceTestDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        ).adding(
            directoryUsage(
                e5rtCacheDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                fileManager: fileManager
            )
        ).adding(
            directoryUsage(
                encodedMediaCacheDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                fileManager: fileManager
            )
        ).adding(
            directoryUsage(
                previewProxyCacheDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                fileManager: fileManager
            )
        ).adding(
            directoryUsage(
                encodedMediaStagingDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                fileManager: fileManager
            )
        ).adding(
            directoryUsage(
                previewProxyStagingDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                fileManager: fileManager
            )
        )
        for directory in automationDocumentDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL
        ) {
            total = total.adding(directoryUsage(directory, fileManager: fileManager))
        }
        for directory in recreatableCacheDirectories(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ) {
            total = total.adding(directoryUsage(directory, fileManager: fileManager))
        }
        for directory in temporaryArtifactDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL
        ) {
            total = total.adding(directoryUsage(directory, fileManager: fileManager))
        }
        for directory in staleDeveloperCoverageProfileDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL,
            now: now
        ) {
            total = total.adding(directoryUsage(directory, fileManager: fileManager))
        }
        return total
    }

    @discardableResult
    nonisolated static func clear(
        includesE5RT: Bool,
        preservingEncodedMediaURL: URL? = nil,
        preservingPreviewProxyURL: URL? = nil,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        documentsDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date()
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let directories = [
            betaDeviceTestDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        ] + automationDocumentDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL
        ) + recreatableCacheDirectories(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ) + temporaryArtifactDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL
        ) + staleDeveloperCoverageProfileDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL,
            now: now
        )
        // Core ML owns the E5RT compiled-model cache. Even after the app's
        // runtime releases its model handles, removing that system-managed
        // directory directly can race framework work and corrupt cache truth.
        // Keep the parameter for call-site compatibility and usage reporting;
        // cleanup is performed only through the recognition runtime API.
        _ = includesE5RT
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for directory in directories where fileManager.fileExists(atPath: directory.path) {
            removed = removed.adding(directoryUsage(directory, fileManager: fileManager))
            try fileManager.removeItem(at: directory)
        }
        removed = removed.adding(
            try clearEncodedMediaCache(
                preserving: preservingEncodedMediaURL,
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        )
        removed = removed.adding(
            try clearDerivedMediaCache(
                root: previewProxyCacheDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                preserving: preservingPreviewProxyURL,
                fileManager: fileManager
            )
        )
        return removed
    }

    /// Xcode device test and coverage launches place raw LLVM profiles in
    /// UUID-named folders directly under the app container's system temp root.
    /// They are not part of `TaptionTemporaryWorkspace`, so without this narrow
    /// sweep they survive every explicit cache clear. Only old directories that
    /// contain regular `.profraw` files and nothing else are eligible.
    nonisolated static func staleDeveloperCoverageProfileDirectories(
        fileManager: FileManager = .default,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date(),
        maxAge: TimeInterval = developerCoverageProfileStaleAge
    ) -> [URL] {
        let root = temporaryDirectoryURL ?? fileManager.temporaryDirectory
        guard let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries.filter { entry in
            guard UUID(uuidString: entry.lastPathComponent) != nil,
                  let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true,
                  values.isSymbolicLink != true else {
                return false
            }
            return isStaleDeveloperCoverageProfileDirectory(
                entry,
                fileManager: fileManager,
                now: now,
                maxAge: maxAge
            )
        }
    }

    private nonisolated static func isStaleDeveloperCoverageProfileDirectory(
        _ directory: URL,
        fileManager: FileManager,
        now: Date,
        maxAge: TimeInterval
    ) -> Bool {
        var enumerationFailed = false
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [
                .isDirectoryKey,
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .contentModificationDateKey
            ],
            options: [.skipsHiddenFiles],
            errorHandler: { _, _ in
                enumerationFailed = true
                return false
            }
        ) else {
            return false
        }
        var newestProfileModificationDate: Date?
        for case let entry as URL in enumerator {
            guard let values = try? entry.resourceValues(forKeys: [
                .isDirectoryKey,
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .contentModificationDateKey
            ]), values.isSymbolicLink != true else {
                return false
            }
            if values.isDirectory == true { continue }
            guard values.isRegularFile == true,
                  entry.pathExtension.lowercased() == developerCoverageProfileExtension,
                  let modifiedAt = values.contentModificationDate else {
                return false
            }
            newestProfileModificationDate = max(newestProfileModificationDate ?? modifiedAt, modifiedAt)
        }
        guard !enumerationFailed,
              let newestProfileModificationDate else {
            return false
        }
        return now.timeIntervalSince(newestProfileModificationDate) >= max(0, maxAge)
    }

    /// Automatic Home/launch cleanup. Unlike the explicit Settings cleanup,
    /// this removes only regenerated media caches. It never touches beta-test
    /// evidence, automation documents, the E5RT runtime cache, or downloaded
    /// recognition models.
    @discardableResult
    nonisolated static func clearRecreatableMediaCaches(
        preservingEncodedMediaURL: URL? = nil,
        preservingPreviewProxyURL: URL? = nil,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) throws -> TaptionTemporaryWorkspaceUsage {
        try clearEncodedMediaCache(
            preserving: preservingEncodedMediaURL,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).adding(
            try clearDerivedMediaCache(
                root: previewProxyCacheDirectory(
                    fileManager: fileManager,
                    cachesDirectoryURL: cachesDirectoryURL
                ),
                preserving: preservingPreviewProxyURL,
                fileManager: fileManager
            )
        )
    }

    private nonisolated static func clearEncodedMediaCache(
        preserving preservedURL: URL?,
        fileManager: FileManager,
        cachesDirectoryURL: URL?
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let root = encodedMediaCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let stagingRoot = encodedMediaStagingDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        return try TaptionManagedCacheTransactionCoordinator.clearEncodedMediaRoot(
            root: root
        ) {
            var removed = TaptionTemporaryWorkspaceUsage.empty
            if fileManager.fileExists(atPath: stagingRoot.path) {
                removed = removed.adding(
                    try removeAbandonedStagingEntries(
                        in: stagingRoot,
                        fileManager: fileManager,
                        isActive: TaptionManagedCacheTransactionCoordinator
                            .isEncodedMediaStagingActive
                    )
                )
            }
            guard fileManager.fileExists(atPath: root.path) else { return removed }
            let preservedPath = preservedURL?.standardizedFileURL.path
            let rootPath = root.standardizedFileURL.path
            guard let preservedPath,
                  preservedPath.hasPrefix(rootPath + "/") else {
                let usage = directoryUsage(root, fileManager: fileManager)
                try fileManager.removeItem(at: root)
                return removed.adding(usage)
            }
            let entries = try fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            for entry in entries {
                let entryPath = entry.standardizedFileURL.path
                if preservedPath == entryPath || preservedPath.hasPrefix(entryPath + "/") {
                    continue
                }
                removed = removed.adding(directoryUsage(entry, fileManager: fileManager))
                try fileManager.removeItem(at: entry)
            }
            return removed
        }
    }

    private nonisolated static func clearDerivedMediaCache(
        root: URL,
        preserving preservedURL: URL?,
        fileManager: FileManager
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let stagingRoot = previewProxyStagingDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: root.deletingLastPathComponent()
        )
        return try TaptionManagedCacheTransactionCoordinator.clearPreviewProxyRoot(
            root: root
        ) {
            var removed = TaptionTemporaryWorkspaceUsage.empty
            if fileManager.fileExists(atPath: stagingRoot.path) {
                removed = removed.adding(
                    try removeAbandonedStagingEntries(
                        in: stagingRoot,
                        fileManager: fileManager,
                        isActive: TaptionManagedCacheTransactionCoordinator
                            .isPreviewProxyStagingActive
                    )
                )
            }
            guard fileManager.fileExists(atPath: root.path) else { return removed }
            let rootPath = root.standardizedFileURL.path
            guard let preservedPath = preservedURL?.standardizedFileURL.path,
                  preservedPath.hasPrefix(rootPath + "/") else {
                let usage = directoryUsage(root, fileManager: fileManager)
                try fileManager.removeItem(at: root)
                return removed.adding(usage)
            }
            let entries = try fileManager.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            for entry in entries {
                let entryPath = entry.standardizedFileURL.path
                if preservedPath == entryPath || preservedPath.hasPrefix(entryPath + "/") {
                    continue
                }
                removed = removed.adding(directoryUsage(entry, fileManager: fileManager))
                try fileManager.removeItem(at: entry)
            }
            return removed
        }
    }

    private nonisolated static func removeAbandonedStagingEntries(
        in root: URL,
        fileManager: FileManager,
        isActive: (URL) -> Bool
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let entries = try fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for entry in entries where !isActive(entry) {
            removed = removed.adding(
                directoryUsage(entry, fileManager: fileManager)
            )
            try fileManager.removeItem(at: entry)
        }
        return removed
    }

    /// Internal device-test inputs are copied into a unique cache directory per
    /// run. Host-side reports are pulled immediately after completion, so runs
    /// older than two hours are orphaned derived data and safe to evict.
    @discardableResult
    nonisolated static func sweepStaleBetaDeviceTestRuns(
        now: Date = Date(),
        maxAge: TimeInterval = 2 * 60 * 60,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> TaptionTemporaryWorkspaceUsage {
        let root = betaDeviceTestDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        guard let contents = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return .empty
        }
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for url in contents {
            guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  values.isDirectory == true,
                  now.timeIntervalSince(values.contentModificationDate ?? .distantPast) > maxAge else {
                continue
            }
            let candidateUsage = directoryUsage(url, fileManager: fileManager)
            guard (try? fileManager.removeItem(at: url)) != nil else { continue }
            removed = removed.adding(candidateUsage)
        }
        return removed
    }

    private nonisolated static func resolvedCachesDirectory(
        fileManager: FileManager,
        override: URL?
    ) -> URL {
        override
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private nonisolated static func directoryUsage(
        _ directory: URL,
        fileManager: FileManager
    ) -> TaptionTemporaryWorkspaceUsage {
        guard fileManager.fileExists(atPath: directory.path) else { return .empty }
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        var bytes: Int64 = 0
        var files = 0
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else { continue }
            files += 1
            bytes += Int64(values.fileSize ?? 0)
        }
        return TaptionTemporaryWorkspaceUsage(byteCount: bytes, fileCount: files)
    }
}

enum TaptionTemporaryWorkspace {
    private nonisolated static let rootFolderName = "TaptionTemporaryWorkspace"

    nonisolated static func rootDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        (baseDirectoryURL ?? fileManager.temporaryDirectory)
            .appendingPathComponent(rootFolderName, isDirectory: true)
    }

    nonisolated static func diagnosticsDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Diagnostics", isDirectory: true)
    }

    nonisolated static func automationLogDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        diagnosticsDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Automation", isDirectory: true)
    }

    nonisolated static func exportDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Exports", isDirectory: true)
    }

    nonisolated static func videoCompatibilityDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("VideoCompatibility", isDirectory: true)
    }

    nonisolated static func voiceDirectory(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> URL {
        rootDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
            .appendingPathComponent("Voice", isDirectory: true)
    }

    nonisolated static func ensureDirectory(
        _ directoryURL: URL,
        fileManager: FileManager = .default
    ) throws {
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
    }

    nonisolated static func makeScopedDirectory(
        in parentDirectory: URL,
        prefix: String,
        fileManager: FileManager = .default
    ) throws -> URL {
        try ensureDirectory(parentDirectory, fileManager: fileManager)
        let directoryURL = parentDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try ensureDirectory(directoryURL, fileManager: fileManager)
        return directoryURL
    }

    nonisolated static func usage(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> TaptionTemporaryWorkspaceUsage {
        let rootDirectoryURL = rootDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        guard fileManager.fileExists(atPath: rootDirectoryURL.path) else {
            return .empty
        }

        let enumerator = fileManager.enumerator(
            at: rootDirectoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )

        var byteCount: Int64 = 0
        var fileCount = 0
        while let fileURL = enumerator?.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            fileCount += 1
            byteCount += Int64(values.fileSize ?? 0)
        }

        return TaptionTemporaryWorkspaceUsage(
            byteCount: byteCount,
            fileCount: fileCount
        )
    }

    /// One filesystem entry considered for the stale-artifact sweep.
    nonisolated struct SweepEntry: Equatable {
        let url: URL
        let modifiedAt: Date
        let size: Int
    }

    /// Pure policy: entries whose last-modified age exceeds `maxAge` at `now`.
    /// Kept side-effect-free so the age cutoff is unit-testable without touching
    /// the filesystem.
    nonisolated static func staleEntries(
        _ entries: [SweepEntry],
        now: Date,
        maxAge: TimeInterval
    ) -> [SweepEntry] {
        entries.filter { now.timeIntervalSince($0.modifiedAt) > maxAge }
    }

    /// Sweeps orphaned video-transcode artifacts (owner storage bloat, KPD-070 #1).
    /// Only the `VideoCompatibility` subtree is touched — those files are purely
    /// derived transcodes, never user content — and only entries older than
    /// `maxAge` are removed, so an in-flight transcode (which finishes in minutes)
    /// is never deleted. Returns how much was reclaimed for logging.
    @discardableResult
    nonisolated static func sweepStaleVideoCompatibilityArtifacts(
        now: Date = Date(),
        maxAge: TimeInterval = 3600,
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) -> (removedFileCount: Int, removedByteCount: Int) {
        let directory = videoCompatibilityDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        guard fileManager.fileExists(atPath: directory.path),
              let contents = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey, .totalFileAllocatedSizeKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
              ) else {
            return (0, 0)
        }
        let entries: [SweepEntry] = contents.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [
                .contentModificationDateKey, .totalFileAllocatedSizeKey, .fileSizeKey
            ]) else {
                return nil
            }
            return SweepEntry(
                url: url,
                modifiedAt: values.contentModificationDate ?? .distantPast,
                size: values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
        }
        var removedFileCount = 0
        var removedByteCount = 0
        for entry in staleEntries(entries, now: now, maxAge: maxAge) {
            do {
                try fileManager.removeItem(at: entry.url)
                removedFileCount += 1
                removedByteCount += entry.size
            } catch {
                continue
            }
        }
        return (removedFileCount, removedByteCount)
    }

    @discardableResult
    nonisolated static func clear(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let currentUsage = usage(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL)
        let rootDirectoryURL = rootDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        if fileManager.fileExists(atPath: rootDirectoryURL.path) {
            try fileManager.removeItem(at: rootDirectoryURL)
        }
        return currentUsage
    }

    /// Clears only disposable outputs while preserving the live automation and
    /// interaction logs needed for diagnosis. Every removed subtree is rebuilt
    /// on demand; user projects, recovery data, and downloaded models live
    /// outside this namespace and are never addressed here.
    @discardableResult
    nonisolated static func clearRecreatableArtifacts(
        fileManager: FileManager = .default,
        baseDirectoryURL: URL? = nil
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let diagnosticsPackages = diagnosticsDirectory(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        ).appendingPathComponent("LogPackages", isDirectory: true)
        let directories = [
            exportDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL),
            videoCompatibilityDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL),
            voiceDirectory(fileManager: fileManager, baseDirectoryURL: baseDirectoryURL),
            diagnosticsPackages
        ]
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for directory in directories where fileManager.fileExists(atPath: directory.path) {
            removed = removed.adding(directoryUsage(directory, fileManager: fileManager))
            try fileManager.removeItem(at: directory)
        }
        return removed
    }

    private nonisolated static func directoryUsage(
        _ directory: URL,
        fileManager: FileManager
    ) -> TaptionTemporaryWorkspaceUsage {
        guard fileManager.fileExists(atPath: directory.path) else { return .empty }
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )
        var bytes: Int64 = 0
        var files = 0
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true else {
                continue
            }
            files += 1
            bytes += Int64(values.fileSize ?? 0)
        }
        return TaptionTemporaryWorkspaceUsage(byteCount: bytes, fileCount: files)
    }
}
