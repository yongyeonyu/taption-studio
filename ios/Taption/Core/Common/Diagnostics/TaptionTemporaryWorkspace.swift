import Foundation
#if canImport(Darwin)
import Darwin
#endif

struct TaptionTemporaryWorkspaceUsage: Equatable, Sendable {
    let byteCount: Int64
    let allocatedByteCount: Int64
    let reclaimableByteCount: Int64
    let fileCount: Int
    let e5rtPurgeDeferred: Bool

    nonisolated init(
        byteCount: Int64,
        fileCount: Int,
        allocatedByteCount: Int64? = nil,
        reclaimableByteCount: Int64? = nil,
        e5rtPurgeDeferred: Bool = false
    ) {
        self.byteCount = byteCount
        self.allocatedByteCount = allocatedByteCount ?? byteCount
        self.reclaimableByteCount = reclaimableByteCount
            ?? allocatedByteCount
            ?? byteCount
        self.fileCount = fileCount
        self.e5rtPurgeDeferred = e5rtPurgeDeferred
    }

    nonisolated static let empty = TaptionTemporaryWorkspaceUsage(
        byteCount: 0,
        fileCount: 0
    )

    nonisolated static func == (
        lhs: TaptionTemporaryWorkspaceUsage,
        rhs: TaptionTemporaryWorkspaceUsage
    ) -> Bool {
        lhs.byteCount == rhs.byteCount
            && lhs.allocatedByteCount == rhs.allocatedByteCount
            && lhs.reclaimableByteCount == rhs.reclaimableByteCount
            && lhs.fileCount == rhs.fileCount
            && lhs.e5rtPurgeDeferred == rhs.e5rtPurgeDeferred
    }

    nonisolated func adding(_ other: TaptionTemporaryWorkspaceUsage) -> TaptionTemporaryWorkspaceUsage {
        TaptionTemporaryWorkspaceUsage(
            byteCount: byteCount + other.byteCount,
            fileCount: fileCount + other.fileCount,
            allocatedByteCount: allocatedByteCount + other.allocatedByteCount,
            reclaimableByteCount: reclaimableByteCount + other.reclaimableByteCount,
            e5rtPurgeDeferred: e5rtPurgeDeferred || other.e5rtPurgeDeferred
        )
    }
}

nonisolated enum TaptionTemporaryStorageOwner: String, CaseIterable, Sendable {
    case workspace = "workspace"
    case autosave = "autosave"
    case waveform = "waveform"
    case encodedMedia = "encoded_media"
    case previewProxy = "preview_proxy"
    case nativeModelCache = "native_model_cache"
}

nonisolated struct TaptionTemporaryStorageInventory: Equatable, Sendable {
    let owner: TaptionTemporaryStorageOwner
    let path: String
    let logicalByteCount: Int64
    let allocatedByteCount: Int64
    let reclaimableByteCount: Int64
    let fileCount: Int
    let skippedActiveFileCount: Int
}

private nonisolated struct TaptionTemporaryStorageSchemaMarker: Codable {
    let generation: Int
    var completedOwners: Set<String>
}

private nonisolated final class TaptionManagedCacheActivePathRegistry:
    @unchecked Sendable
{
    private let lock = NSLock()
    private var referenceCounts: [String: Int] = [:]

    func begin(_ url: URL) {
        lock.lock()
        let path = url.standardizedFileURL.path
        referenceCounts[path, default: 0] += 1
        lock.unlock()
    }

    @discardableResult
    func end(_ url: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let path = url.standardizedFileURL.path
        guard let count = referenceCounts[path] else { return false }
        if count > 1 {
            referenceCounts[path] = count - 1
        } else {
            referenceCounts.removeValue(forKey: path)
        }
        return true
    }

    func contains(_ url: URL) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return referenceCounts[url.standardizedFileURL.path] != nil
    }

    var isEmpty: Bool {
        lock.lock()
        defer { lock.unlock() }
        return referenceCounts.isEmpty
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
    private static let activeStorageEntries =
        TaptionManagedCacheActivePathRegistry()
    private static var encodedMediaGenerationByRoot: [String: UInt64] = [:]
    private static var previewProxyGenerationByRoot: [String: UInt64] = [:]

    static func beginEncodedMediaStore(
        root: URL
    ) -> GenerationToken {
        encodedMediaRootLock.lock()
        defer { encodedMediaRootLock.unlock() }
        let rootPath = canonicalPath(root)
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

    static func beginActiveStorage(_ url: URL) {
        activeStorageEntries.begin(url)
    }

    @discardableResult
    static func endActiveStorage(_ url: URL) -> Bool {
        activeStorageEntries.end(url)
    }

    static func isActiveStorage(_ url: URL) -> Bool {
        activeStorageEntries.contains(url)
            || encodedMediaStagingEntries.contains(url)
            || previewProxyStagingEntries.contains(url)
    }

    static var hasActiveStorage: Bool {
        !activeStorageEntries.isEmpty
            || !encodedMediaStagingEntries.isEmpty
            || !previewProxyStagingEntries.isEmpty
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
        previewProxyGenerationByRoot[rootPath, default: 0] &+= 1
        return try operation()
    }

    private static func canonicalPath(_ root: URL) -> String {
        root.standardizedFileURL.path
    }
}

/// Bounded defaults keep all app-owned, reproducible media caches below 2 GiB
/// while quiescent. Active staging is allowed to exceed this target and is
/// removed after publication or cancellation.
nonisolated enum TaptionManagedCacheBudgetPolicy {
    static let encodedMediaMaximumByteCount: Int64 =
        1 * 1_024 * 1_024 * 1_024
    static let previewProxyMaximumByteCount: Int64 =
        512 * 1_024 * 1_024
    static let nleSeekPreviewMaximumByteCount: Int64 =
        512 * 1_024 * 1_024
    static let aggregateMaximumByteCount: Int64 =
        2 * 1_024 * 1_024 * 1_024
}

struct TaptionE5RTPurgeFailure: LocalizedError, Sendable {
    let removedUsage: TaptionTemporaryWorkspaceUsage
    let reason: String

    var errorDescription: String? {
        "E5RT purge failed: \(reason)"
    }
}

enum TaptionManagedCacheWorkspace {
    nonisolated static let betaDeviceTestFolderName = "TaptionBetaDeviceTest"
    nonisolated static let applicationCacheFolderName = "com.taption.studio"
    nonisolated static let e5rtCacheFolderName = "com.apple.e5rt.e5bundlecache"
    nonisolated static let e5rtPurgeMarkerFilename = ".e5rt-purge-requested"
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

    nonisolated static func e5rtPurgeMarkerURL(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(fileManager: fileManager, override: cachesDirectoryURL)
            .appendingPathComponent(applicationCacheFolderName, isDirectory: true)
            .appendingPathComponent(e5rtPurgeMarkerFilename, isDirectory: false)
    }

    nonisolated static func isE5RTPurgeDeferred(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> Bool {
        fileManager.fileExists(atPath: e5rtPurgeMarkerURL(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).path)
    }

    nonisolated static func requestDeferredE5RTPurge(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) throws {
        let marker = e5rtPurgeMarkerURL(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        try fileManager.createDirectory(
            at: marker.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("1".utf8).write(to: marker, options: .atomic)
    }

    @discardableResult
    nonisolated static func purgeDeferredE5RTIfNeeded(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) throws -> TaptionTemporaryWorkspaceUsage {
        let marker = e5rtPurgeMarkerURL(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        guard fileManager.fileExists(atPath: marker.path) else { return .empty }
        let cache = e5rtCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        let before = directoryUsage(cache, fileManager: fileManager)
        let blocked = removeContentsPreservingActive(
            of: cache,
            fileManager: fileManager
        )
        let after = directoryUsage(cache, fileManager: fileManager)
        let removed = TaptionTemporaryWorkspaceUsage(
            byteCount: max(0, before.byteCount - after.byteCount),
            fileCount: max(0, before.fileCount - after.fileCount),
            allocatedByteCount: max(
                0,
                before.allocatedByteCount - after.allocatedByteCount
            ),
            reclaimableByteCount: max(
                0,
                before.reclaimableByteCount - after.reclaimableByteCount
            )
        )
        guard !blocked else {
            if containsActiveStorage(in: cache, fileManager: fileManager) {
                return TaptionTemporaryWorkspaceUsage(
                    byteCount: removed.byteCount,
                    fileCount: removed.fileCount,
                    allocatedByteCount: removed.allocatedByteCount,
                    reclaimableByteCount: removed.reclaimableByteCount,
                    e5rtPurgeDeferred: true
                )
            }
            throw TaptionE5RTPurgeFailure(
                removedUsage: removed,
                reason: "cache_contents_remove_failed"
            )
        }
        do {
            try fileManager.removeItem(at: marker)
        } catch {
            throw TaptionE5RTPurgeFailure(
                removedUsage: removed,
                reason: "purge_marker_remove_failed: \(error.localizedDescription)"
            )
        }
        return removed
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

    nonisolated static func autosaveBackupDirectory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(
            fileManager: fileManager,
            override: cachesDirectoryURL
        ).appendingPathComponent("TaptionAutosaveBackups", isDirectory: true)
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
        now: Date = Date(),
        includesE5RTInReclaimableByteCount: Bool = true
    ) -> TaptionTemporaryWorkspaceUsage {
        let autosaveUsage = directoryUsage(
            autosaveBackupDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        )
        let e5rtUsage = directoryUsage(
            e5rtCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        )
        let presentedE5RTUsage = TaptionTemporaryWorkspaceUsage(
            byteCount: e5rtUsage.byteCount,
            fileCount: e5rtUsage.fileCount,
            allocatedByteCount: e5rtUsage.allocatedByteCount,
            reclaimableByteCount: includesE5RTInReclaimableByteCount
                ? e5rtUsage.reclaimableByteCount
                : 0
        )
        var total = directoryUsage(
            betaDeviceTestDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        ).adding(presentedE5RTUsage).adding(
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
        total = total.adding(TaptionTemporaryWorkspaceUsage(
            byteCount: autosaveUsage.byteCount,
            fileCount: autosaveUsage.fileCount,
            allocatedByteCount: autosaveUsage.allocatedByteCount,
            reclaimableByteCount: 0
        ))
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
        return TaptionTemporaryWorkspaceUsage(
            byteCount: total.byteCount,
            fileCount: total.fileCount,
            allocatedByteCount: total.allocatedByteCount,
            reclaimableByteCount: total.reclaimableByteCount,
            e5rtPurgeDeferred: isE5RTPurgeDeferred(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        )
    }

    /// Enumerates only app-owned temporary/cache roots. Canonical projects,
    /// source media and user exports are intentionally not roots in this list.
    nonisolated static func inventory(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        documentsDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil
    ) -> [TaptionTemporaryStorageInventory] {
        var roots: [(TaptionTemporaryStorageOwner, URL)] = [
            (.encodedMedia, encodedMediaCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.previewProxy, previewProxyCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.nativeModelCache, e5rtCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.autosave, autosaveBackupDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.workspace, TaptionTemporaryWorkspace.rootDirectory(
                fileManager: fileManager,
                baseDirectoryURL: temporaryDirectoryURL
            ))
        ]
        roots.append(contentsOf: recreatableCacheDirectories(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ).map { (.waveform, $0) })
        if let documentsDirectoryURL {
            roots.append(contentsOf: automationDocumentDirectories(
                fileManager: fileManager,
                documentsDirectoryURL: documentsDirectoryURL
            ).map { (.workspace, $0) })
        }
        return roots.map { owner, root in
            inventoryEntry(owner: owner, root: root, fileManager: fileManager)
        }
    }

    /// Evicts oldest managed cache entries until the shared quiescent target is
    /// met. Active files and staging generations are left untouched.
    @discardableResult
    nonisolated static func enforceAggregateBudget(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        maximumByteCount: Int64 = TaptionManagedCacheBudgetPolicy.aggregateMaximumByteCount
    ) -> TaptionTemporaryWorkspaceUsage {
        struct Candidate {
            let url: URL
            let modifiedAt: Date
            let usage: TaptionTemporaryWorkspaceUsage
        }
        let roots = [
            encodedMediaCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            previewProxyCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        ]
        return TaptionManagedCacheTransactionCoordinator.withEncodedMediaRoot(
            root: roots[0]
        ) {
            TaptionManagedCacheTransactionCoordinator.withPreviewProxyRoot(
                root: roots[1]
            ) {
                var candidates: [Candidate] = []
                for root in roots {
                    guard let entries = try? fileManager.contentsOfDirectory(
                        at: root,
                        includingPropertiesForKeys: [.contentModificationDateKey],
                        options: []
                    ) else { continue }
                    for entry in entries {
                        guard !entry.lastPathComponent.hasPrefix(".staging-"),
                              !entry.lastPathComponent.hasPrefix(".gzip-") else { continue }
                        let entryUsage = inventoryEntry(
                            owner: .previewProxy,
                            root: entry,
                            fileManager: fileManager
                        )
                        guard entryUsage.skippedActiveFileCount == 0,
                              entryUsage.fileCount > 0 else { continue }
                        candidates.append(Candidate(
                            url: entry,
                            modifiedAt: (try? entry.resourceValues(
                                forKeys: [.contentModificationDateKey]
                            ).contentModificationDate) ?? .distantPast,
                            usage: TaptionTemporaryWorkspaceUsage(
                                byteCount: entryUsage.logicalByteCount,
                                fileCount: entryUsage.fileCount
                            )
                        ))
                    }
                }
                var total = candidates.reduce(Int64(0)) { $0 + $1.usage.byteCount }
                var removed = TaptionTemporaryWorkspaceUsage.empty
                for candidate in candidates.sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
                    guard total > maximumByteCount else {
                        break
                    }
                    guard (try? fileManager.removeItem(at: candidate.url)) != nil else { continue }
                    total -= candidate.usage.byteCount
                    removed = removed.adding(candidate.usage)
                }
                return removed
            }
        }
    }

    /// Removes only orphaned scratch work from the pre-managed layout. Durable
    /// caches migrate lazily in their owning codec after semantic validation;
    /// deleting them here would discard valid data before migration can run.
    /// The marker is written only after every scratch path is inactive.
    @discardableResult
    nonisolated static func resetLegacyStorageIfNeeded(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        generation: Int = 2
    ) throws -> Bool {
        let caches = resolvedCachesDirectory(
            fileManager: fileManager,
            override: cachesDirectoryURL
        )
        let markerURL = caches.appendingPathComponent(
            ".taption-storage-schema.json"
        )
        var marker = (try? Data(contentsOf: markerURL))
            .flatMap { try? JSONDecoder().decode(
                TaptionTemporaryStorageSchemaMarker.self,
                from: $0
            ) }
            ?? TaptionTemporaryStorageSchemaMarker(
                generation: generation,
                completedOwners: []
            )
        if marker.generation != generation {
            marker = TaptionTemporaryStorageSchemaMarker(
                generation: generation,
                completedOwners: []
            )
        }
        let owner = TaptionTemporaryStorageOwner.workspace.rawValue
        var blocked = false
        if !marker.completedOwners.contains(owner) {
            let targets = temporaryArtifactDirectories(
                fileManager: fileManager,
                temporaryDirectoryURL: temporaryDirectoryURL
            ) + [TaptionTemporaryWorkspace.rootDirectory(
                fileManager: fileManager,
                baseDirectoryURL: temporaryDirectoryURL
            )]
            var ownerBlocked = false
            for target in targets where fileManager.fileExists(atPath: target.path) {
                ownerBlocked = removeContentsPreservingActive(
                    of: target,
                    fileManager: fileManager
                ) || ownerBlocked
            }
            blocked = ownerBlocked
            if !ownerBlocked {
                marker.completedOwners.insert(owner)
            }
        }
        guard !blocked else { return false }
        try fileManager.createDirectory(at: caches, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(marker).write(to: markerURL, options: .atomic)
        return true
    }

    /// The reconciliation lane must be called from a background/idle task;
    /// it intentionally refuses main-actor and active-work invocations.
    nonisolated static func reconcileIfIdle(
        isIdle: @Sendable () -> Bool,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil
    ) async -> Bool {
        guard !isExecutingOnMainThread(), isIdle() else { return false }
        return (try? resetLegacyStorageIfNeeded(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL,
            temporaryDirectoryURL: temporaryDirectoryURL
        )) == true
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
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for directory in directories where fileManager.fileExists(atPath: directory.path) {
            let before = directoryUsage(directory, fileManager: fileManager)
            _ = removeContentsPreservingActive(of: directory, fileManager: fileManager)
            let after = directoryUsage(directory, fileManager: fileManager)
            removed = removed.adding(TaptionTemporaryWorkspaceUsage(
                byteCount: max(0, before.byteCount - after.byteCount),
                fileCount: max(0, before.fileCount - after.fileCount),
                allocatedByteCount: max(0, before.allocatedByteCount - after.allocatedByteCount),
                reclaimableByteCount: max(0, before.reclaimableByteCount - after.reclaimableByteCount)
            ))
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
        var e5rtClearBlocked = false
        if includesE5RT {
            let e5rt = e5rtCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            if fileManager.fileExists(atPath: e5rt.path) {
                let before = directoryUsage(e5rt, fileManager: fileManager)
                e5rtClearBlocked = removeContentsPreservingActive(
                    of: e5rt,
                    fileManager: fileManager
                )
                let after = directoryUsage(e5rt, fileManager: fileManager)
                removed = removed.adding(TaptionTemporaryWorkspaceUsage(
                    byteCount: max(0, before.byteCount - after.byteCount),
                    fileCount: max(0, before.fileCount - after.fileCount),
                    allocatedByteCount: max(
                        0,
                        before.allocatedByteCount - after.allocatedByteCount
                    ),
                    reclaimableByteCount: max(
                        0,
                        before.reclaimableByteCount - after.reclaimableByteCount
                    )
                ))
            }
            let marker = e5rtPurgeMarkerURL(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
            if !e5rtClearBlocked,
               fileManager.fileExists(atPath: marker.path) {
                try fileManager.removeItem(at: marker)
            }
        }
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

    private nonisolated static func inventoryEntry(
        owner: TaptionTemporaryStorageOwner,
        root: URL,
        fileManager: FileManager
    ) -> TaptionTemporaryStorageInventory {
        guard fileManager.fileExists(atPath: root.path) else {
            return TaptionTemporaryStorageInventory(
                owner: owner,
                path: root.standardizedFileURL.path,
                logicalByteCount: 0,
                allocatedByteCount: 0,
                reclaimableByteCount: 0,
                fileCount: 0,
                skippedActiveFileCount: 0
            )
        }
        let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ],
            options: [.skipsHiddenFiles]
        )
        var logicalByteCount: Int64 = 0
        var allocatedByteCount: Int64 = 0
        var reclaimableByteCount: Int64 = 0
        var fileCount = 0
        var skippedActiveFileCount = 0
        while let fileURL = enumerator?.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: [
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ]), values.isRegularFile == true, values.isSymbolicLink != true else {
                continue
            }
            if TaptionManagedCacheTransactionCoordinator.isActiveStorage(fileURL) {
                skippedActiveFileCount += 1
                continue
            }
            fileCount += 1
            logicalByteCount += Int64(values.fileSize ?? 0)
            allocatedByteCount += Int64(
                values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
            reclaimableByteCount += Int64(
                values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
        }
        return TaptionTemporaryStorageInventory(
            owner: owner,
            path: root.standardizedFileURL.path,
            logicalByteCount: logicalByteCount,
            allocatedByteCount: allocatedByteCount,
            reclaimableByteCount: owner == .autosave
                ? 0
                : reclaimableByteCount,
            fileCount: fileCount,
            skippedActiveFileCount: skippedActiveFileCount
        )
    }

    private nonisolated static func isExecutingOnMainThread() -> Bool {
        #if canImport(Darwin)
        pthread_main_np() != 0
        #else
        Thread.isMainThread
        #endif
    }

    nonisolated static func removeContentsPreservingActive(
        of url: URL,
        fileManager: FileManager
    ) -> Bool {
        if TaptionManagedCacheTransactionCoordinator.isActiveStorage(url) {
            return true
        }
        guard fileManager.fileExists(atPath: url.path) else { return false }
        guard let values = try? url.resourceValues(forKeys: [
            .isDirectoryKey,
            .isSymbolicLinkKey
        ]) else {
            return true
        }
        if values.isSymbolicLink == true {
            try? fileManager.removeItem(at: url)
            return fileManager.fileExists(atPath: url.path)
        }
        guard values.isDirectory == true else {
            try? fileManager.removeItem(at: url)
            return fileManager.fileExists(atPath: url.path)
        }
        guard let entries = try? fileManager.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else {
            return true
        }
        var blocked = false
        for entry in entries {
            blocked = removeContentsPreservingActive(
                of: entry,
                fileManager: fileManager
            ) || blocked
        }
        if blocked {
            return true
        }
        try? fileManager.removeItem(at: url)
        if fileManager.fileExists(atPath: url.path) {
            return true
        }
        return false
    }

    private nonisolated static func containsActiveStorage(
        in url: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: url.path) else { return false }
        if TaptionManagedCacheTransactionCoordinator.isActiveStorage(url) {
            return true
        }
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey]),
              values.isDirectory == true,
              let entries = try? fileManager.contentsOfDirectory(
                  at: url,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: []
              ) else {
            return false
        }
        return entries.contains {
            containsActiveStorage(in: $0, fileManager: fileManager)
        }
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
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ],
            options: [.skipsHiddenFiles]
        )
        var bytes: Int64 = 0
        var allocatedBytes: Int64 = 0
        var reclaimableBytes: Int64 = 0
        var files = 0
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ]),
                  values.isRegularFile == true else { continue }
            files += 1
            let logical = Int64(values.fileSize ?? 0)
            let allocated = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            bytes += logical
            allocatedBytes += allocated
            if !TaptionManagedCacheTransactionCoordinator.isActiveStorage(url) {
                reclaimableBytes += allocated
            }
        }
        return TaptionTemporaryWorkspaceUsage(
            byteCount: bytes,
            fileCount: files,
            allocatedByteCount: allocatedBytes,
            reclaimableByteCount: reclaimableBytes
        )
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
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ],
            options: [.skipsHiddenFiles]
        )

        var byteCount: Int64 = 0
        var allocatedByteCount: Int64 = 0
        var fileCount = 0
        while let fileURL = enumerator?.nextObject() as? URL {
            guard let values = try? fileURL.resourceValues(forKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ]),
                  values.isRegularFile == true else {
                continue
            }
            fileCount += 1
            byteCount += Int64(values.fileSize ?? 0)
            allocatedByteCount += Int64(
                values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
        }

        return TaptionTemporaryWorkspaceUsage(
            byteCount: byteCount,
            fileCount: fileCount,
            allocatedByteCount: allocatedByteCount,
            reclaimableByteCount: allocatedByteCount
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
            _ = TaptionManagedCacheWorkspace.removeContentsPreservingActive(
                of: rootDirectoryURL,
                fileManager: fileManager
            )
        }
        let remainingUsage = usage(
            fileManager: fileManager,
            baseDirectoryURL: baseDirectoryURL
        )
        return TaptionTemporaryWorkspaceUsage(
            byteCount: max(0, currentUsage.byteCount - remainingUsage.byteCount),
            fileCount: max(0, currentUsage.fileCount - remainingUsage.fileCount),
            allocatedByteCount: max(
                0,
                currentUsage.allocatedByteCount - remainingUsage.allocatedByteCount
            ),
            reclaimableByteCount: max(
                0,
                currentUsage.reclaimableByteCount - remainingUsage.reclaimableByteCount
            )
        )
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
            let before = directoryUsage(directory, fileManager: fileManager)
            _ = TaptionManagedCacheWorkspace.removeContentsPreservingActive(
                of: directory,
                fileManager: fileManager
            )
            let after = directoryUsage(directory, fileManager: fileManager)
            removed = removed.adding(TaptionTemporaryWorkspaceUsage(
                byteCount: max(0, before.byteCount - after.byteCount),
                fileCount: max(0, before.fileCount - after.fileCount),
                allocatedByteCount: max(0, before.allocatedByteCount - after.allocatedByteCount),
                reclaimableByteCount: max(0, before.reclaimableByteCount - after.reclaimableByteCount)
            ))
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
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ],
            options: [.skipsHiddenFiles]
        )
        var bytes: Int64 = 0
        var allocatedBytes: Int64 = 0
        var files = 0
        while let url = enumerator?.nextObject() as? URL {
            guard let values = try? url.resourceValues(forKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ]),
                  values.isRegularFile == true else {
                continue
            }
            files += 1
            bytes += Int64(values.fileSize ?? 0)
            allocatedBytes += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return TaptionTemporaryWorkspaceUsage(
            byteCount: bytes,
            fileCount: files,
            allocatedByteCount: allocatedBytes,
            reclaimableByteCount: allocatedBytes
        )
    }
}
