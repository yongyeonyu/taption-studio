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

nonisolated enum TaptionTemporaryStorageOwner: String, CaseIterable, Hashable, Sendable {
    case workspace = "workspace"
    case autosave = "autosave"
    case waveform = "waveform"
    case uiLanguage = "ui_language"
    case helpTranslation = "help_translation"
    case encodedMedia = "encoded_media"
    case encodedMediaStaging = "encoded_media_staging"
    case previewProxy = "preview_proxy"
    case previewProxyStaging = "preview_proxy_staging"
    case modelDownloadStaging = "model_download_staging"
    case nativeModelCache = "native_model_cache"
    case betaDeviceTest = "beta_device_test"
    case automationEvidence = "automation_evidence"
    case importExportStaging = "import_export_staging"
    case developerCoverage = "developer_coverage"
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

nonisolated enum TaptionTemporaryStorageMigrationState: String, Codable, Sendable {
    case pending
    case staging
    case verified
    case publishedPendingRetire
    case complete
    case deferredActive
    case deferredLowSpace
    case failed
}

nonisolated struct TaptionTemporaryStorageMigrationEntry: Codable, Equatable, Sendable {
    let owner: String
    let sourcePath: String
    let candidatePath: String
    var sourceByteCount: Int64?
    var sourceSHA256: String?
    var candidateByteCount: Int64?
    var candidateSHA256: String?
    var state: TaptionTemporaryStorageMigrationState
    var lastError: String?
    var attempt: Int

    var id: String { "\(owner)|\(sourcePath)" }
}

nonisolated struct TaptionTemporaryStorageMigrationCandidate: Equatable, Sendable {
    let owner: TaptionTemporaryStorageOwner
    let url: URL
    let maximumExpandedByteCount: Int
    let allowsRaw: Bool

    init(
        owner: TaptionTemporaryStorageOwner,
        url: URL,
        maximumExpandedByteCount: Int,
        allowsRaw: Bool = true
    ) {
        self.owner = owner
        self.url = url.standardizedFileURL
        self.maximumExpandedByteCount = maximumExpandedByteCount
        self.allowsRaw = allowsRaw
    }
}

nonisolated struct TaptionTemporaryStorageMigrationReport: Equatable, Sendable {
    let entries: [TaptionTemporaryStorageMigrationEntry]
    let beforeInventory: [TaptionTemporaryStorageInventory]
    let afterInventory: [TaptionTemporaryStorageInventory]

    var completedCount: Int {
        entries.filter { $0.state == .complete }.count
    }

    var deferredCount: Int {
        entries.filter {
            $0.state == .deferredActive || $0.state == .deferredLowSpace
        }.count
    }

    var failedCount: Int {
        entries.filter { $0.state == .failed }.count
    }
}

nonisolated struct TaptionTemporaryStorageSchemaMarker: Codable, Equatable, Sendable {
    var generation: Int
    var completedOwners: Set<String>
    var journalSchemaVersion: Int
    var entries: [TaptionTemporaryStorageMigrationEntry]

    init(
        generation: Int,
        completedOwners: Set<String>,
        journalSchemaVersion: Int = 1,
        entries: [TaptionTemporaryStorageMigrationEntry] = []
    ) {
        self.generation = generation
        self.completedOwners = completedOwners
        self.journalSchemaVersion = journalSchemaVersion
        self.entries = entries
    }

    private enum CodingKeys: String, CodingKey {
        case generation
        case completedOwners
        case journalSchemaVersion
        case entries
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        generation = try container.decode(Int.self, forKey: .generation)
        completedOwners = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .completedOwners
        ) ?? []
        journalSchemaVersion = try container.decodeIfPresent(
            Int.self,
            forKey: .journalSchemaVersion
        ) ?? 1
        entries = try container.decodeIfPresent(
            [TaptionTemporaryStorageMigrationEntry].self,
            forKey: .entries
        ) ?? []
    }
}

private nonisolated final class TaptionManagedCacheActivePathRegistry:
    @unchecked Sendable
{
    private let condition = NSCondition()
    private var referenceCounts: [String: Int] = [:]
    private var exclusivePaths: Set<String> = []

    func begin(_ url: URL) {
        let path = Self.canonicalPath(url)
        condition.lock()
        while exclusivePaths.contains(where: { Self.overlaps($0, path) }) {
            condition.wait()
        }
        referenceCounts[path, default: 0] += 1
        condition.unlock()
    }

    @discardableResult
    func end(_ url: URL) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        let path = Self.canonicalPath(url)
        guard let count = referenceCounts[path] else { return false }
        if count > 1 {
            referenceCounts[path] = count - 1
        } else {
            referenceCounts.removeValue(forKey: path)
        }
        condition.broadcast()
        return true
    }

    func beginExclusiveIfIdle(_ url: URL) -> Bool {
        let path = Self.canonicalPath(url)
        condition.lock()
        defer { condition.unlock() }
        guard !referenceCounts.keys.contains(where: { Self.overlaps($0, path) }),
              !exclusivePaths.contains(where: { Self.overlaps($0, path) }) else {
            return false
        }
        exclusivePaths.insert(path)
        return true
    }

    @discardableResult
    func endExclusive(_ url: URL) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        let removed = exclusivePaths.remove(Self.canonicalPath(url)) != nil
        if removed {
            condition.broadcast()
        }
        return removed
    }

    func contains(_ url: URL) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        let path = Self.canonicalPath(url)
        return referenceCounts.keys.contains { Self.overlaps($0, path) }
            || exclusivePaths.contains { Self.overlaps($0, path) }
    }

    func blocksMutation(_ url: URL) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        let path = Self.canonicalPath(url)
        return referenceCounts.keys.contains {
            $0 == path || path.hasPrefix($0 + "/")
        } || exclusivePaths.contains {
            $0 == path || path.hasPrefix($0 + "/")
        }
    }

    var isEmpty: Bool {
        condition.lock()
        defer { condition.unlock() }
        return referenceCounts.isEmpty && exclusivePaths.isEmpty
    }

    private static func overlaps(_ lhs: String, _ rhs: String) -> Bool {
        lhs == rhs
            || lhs.hasPrefix(rhs + "/")
            || rhs.hasPrefix(lhs + "/")
    }

    private static func canonicalPath(_ url: URL) -> String {
        canonicalManagedStoragePath(url)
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

    static func blocksStorageMutation(_ url: URL) -> Bool {
        activeStorageEntries.blocksMutation(url)
            || encodedMediaStagingEntries.blocksMutation(url)
            || previewProxyStagingEntries.blocksMutation(url)
    }

    static var hasActiveStorage: Bool {
        !activeStorageEntries.isEmpty
            || !encodedMediaStagingEntries.isEmpty
            || !previewProxyStagingEntries.isEmpty
    }

    static func withActiveStorage<T>(
        _ url: URL,
        _ operation: () throws -> T
    ) rethrows -> T {
        beginActiveStorage(url)
        defer { endActiveStorage(url) }
        return try operation()
    }

    static func withActiveStorage<T>(
        _ url: URL,
        _ operation: () async throws -> T
    ) async rethrows -> T {
        beginActiveStorage(url)
        defer { endActiveStorage(url) }
        return try await operation()
    }

    static func beginExclusiveStorageIfIdle(_ url: URL) -> Bool {
        activeStorageEntries.beginExclusiveIfIdle(url)
    }

    @discardableResult
    static func endExclusiveStorage(_ url: URL) -> Bool {
        activeStorageEntries.endExclusive(url)
    }

    static func withExclusiveStorageIfIdle<T>(
        _ url: URL,
        _ operation: () throws -> T
    ) rethrows -> T? {
        guard beginExclusiveStorageIfIdle(url) else { return nil }
        defer { endExclusiveStorage(url) }
        return try operation()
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
        canonicalManagedStoragePath(root)
    }
}

private func canonicalManagedStoragePath(_ url: URL) -> String {
    var existingAncestor = url.standardizedFileURL
    var missingComponents: [String] = []
    while existingAncestor.pathComponents.count > 1,
          !FileManager.default.fileExists(atPath: existingAncestor.path) {
        missingComponents.append(existingAncestor.lastPathComponent)
        existingAncestor.deleteLastPathComponent()
    }
    var resolved = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
    for component in missingComponents.reversed() {
        resolved.appendPathComponent(component)
    }
    return resolved.standardizedFileURL.path
}

/// Bounded defaults keep all app-owned, reproducible media caches below 3 GiB
/// while quiescent. Active staging is allowed to exceed this target and is
/// removed after publication or cancellation.
///
/// The seek-preview lane carries a single entry per source rather than many
/// small entries, and one entry is a full-length proxy. At 960x540/60fps its
/// budget seats about nineteen minutes of source at 512 MiB, so every longer
/// source finished a full encode and was then rejected on store. Doubling the
/// lane to 1 GiB seats about thirty-seven minutes; the aggregate moves with it
/// so the lane ceilings still fit inside it.
nonisolated enum TaptionManagedCacheBudgetPolicy {
    static let encodedMediaMaximumByteCount: Int64 =
        1 * 1_024 * 1_024 * 1_024
    static let previewProxyMaximumByteCount: Int64 =
        512 * 1_024 * 1_024
    static let nleSeekPreviewMaximumByteCount: Int64 =
        1 * 1_024 * 1_024 * 1_024
    static let aggregateMaximumByteCount: Int64 =
        3 * 1_024 * 1_024 * 1_024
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

    /// Must not prefix `e5rtPurgeMarkerFilename`, or the sweep deletes the marker.
    nonisolated static let detachedE5RTFolderPrefix = ".e5rt-detached-"

    enum DeferredE5RTDetachResult: Equatable, Sendable {
        /// No purge was requested.
        case notRequested
        /// The cache moved aside (or was already gone) and the marker is gone;
        /// `purgeDetachedE5RTFolders` deletes the moved folder off the main thread.
        case detached
        /// The cache could not move aside; the caller purges in place instead.
        case fallbackRequired
    }

    /// Cold-launch half of a deferred E5RT purge that must stay on the main
    /// thread: one rename before any Core ML model loads, so Core ML builds a
    /// fresh cache and the slow delete never touches files a model uses.
    nonisolated static func detachDeferredE5RTIfNeeded(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> DeferredE5RTDetachResult {
        let marker = e5rtPurgeMarkerURL(fileManager: fileManager, cachesDirectoryURL: cachesDirectoryURL)
        guard fileManager.fileExists(atPath: marker.path) else { return .notRequested }
        let cache = e5rtCacheDirectory(fileManager: fileManager, cachesDirectoryURL: cachesDirectoryURL)
        // The tree walk runs only when something holds active storage; at a
        // cold launch nothing does, so the main thread pays one rename.
        if TaptionManagedCacheTransactionCoordinator.hasActiveStorage,
           TaptionManagedCacheTransactionCoordinator.blocksStorageMutation(cache)
            || containsActiveStorage(in: cache, fileManager: fileManager) {
            return .fallbackRequired
        }
        if fileManager.fileExists(atPath: cache.path) {
            let detached = cache.deletingLastPathComponent()
                .appendingPathComponent(detachedE5RTFolderPrefix + UUID().uuidString, isDirectory: true)
            do { try fileManager.moveItem(at: cache, to: detached) } catch { return .fallbackRequired }
        }
        do { try fileManager.removeItem(at: marker) } catch { return .fallbackRequired }
        return .detached
    }

    /// Deletes every moved-aside E5RT folder, including one a killed launch
    /// left behind. Safe off the main thread: no Core ML model reads them.
    @discardableResult
    nonisolated static func purgeDetachedE5RTFolders(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> TaptionTemporaryWorkspaceUsage {
        let parent = e5rtCacheDirectory(fileManager: fileManager, cachesDirectoryURL: cachesDirectoryURL)
            .deletingLastPathComponent()
        guard let names = try? fileManager.contentsOfDirectory(atPath: parent.path) else { return .empty }
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for name in names where name.hasPrefix(detachedE5RTFolderPrefix) {
            let folder = parent.appendingPathComponent(name, isDirectory: true)
            let usage = directoryUsage(folder, fileManager: fileManager)
            guard (try? fileManager.removeItem(at: folder)) != nil else { continue }
            removed = TaptionTemporaryWorkspaceUsage(
                byteCount: removed.byteCount + usage.byteCount,
                fileCount: removed.fileCount + usage.fileCount,
                allocatedByteCount: removed.allocatedByteCount + usage.allocatedByteCount,
                reclaimableByteCount: removed.reclaimableByteCount + usage.reclaimableByteCount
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

    /// Hugging Face leaves resumable download bytes under hidden `.cache`
    /// directories beside installed Whisper models. Installed model artifacts
    /// live outside these roots, so only the discovered `.cache` directories
    /// participate in temporary-storage accounting and cleanup.
    nonisolated static func modelDownloadStagingDirectories(
        fileManager: FileManager = .default,
        documentsDirectoryURL: URL? = nil,
        applicationSupportDirectoryURL: URL? = nil
    ) -> [URL] {
        let documents = documentsDirectoryURL
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
        let applicationSupport = applicationSupportDirectoryURL
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        var seenPaths: Set<String> = []
        var directories: [URL] = []
        for container in [documents, applicationSupport].compactMap({ $0 }) {
            let menuRoot = container
                .appendingPathComponent("WhisperModels", isDirectory: true)
                .appendingPathComponent("Menu", isDirectory: true)
            guard fileManager.fileExists(atPath: menuRoot.path),
                  let enumerator = fileManager.enumerator(
                      at: menuRoot,
                      includingPropertiesForKeys: [
                          .isDirectoryKey,
                          .isSymbolicLinkKey
                      ],
                      options: []
                  ) else {
                continue
            }
            for case let url as URL in enumerator {
                guard url.lastPathComponent == ".cache",
                      let values = try? url.resourceValues(forKeys: [
                          .isDirectoryKey,
                          .isSymbolicLinkKey
                      ]),
                      values.isDirectory == true,
                      values.isSymbolicLink != true else {
                    continue
                }
                enumerator.skipDescendants()
                let path = url.standardizedFileURL.path
                guard seenPaths.insert(path).inserted else { continue }
                directories.append(url)
            }
        }
        return directories
    }

    nonisolated static func modelDownloadStagingUsage(
        fileManager: FileManager = .default,
        documentsDirectoryURL: URL? = nil,
        applicationSupportDirectoryURL: URL? = nil,
        isReclaimable: Bool = true
    ) -> TaptionTemporaryWorkspaceUsage {
        let total = modelDownloadStagingDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL
        ).reduce(TaptionTemporaryWorkspaceUsage.empty) { partial, directory in
            partial.adding(directoryUsage(
                directory,
                fileManager: fileManager,
                includesHiddenFiles: true
            ))
        }
        return TaptionTemporaryWorkspaceUsage(
            byteCount: total.byteCount,
            fileCount: total.fileCount,
            allocatedByteCount: total.allocatedByteCount,
            reclaimableByteCount: isReclaimable ? total.reclaimableByteCount : 0
        )
    }

    @discardableResult
    nonisolated static func clearModelDownloadStaging(
        fileManager: FileManager = .default,
        documentsDirectoryURL: URL? = nil,
        applicationSupportDirectoryURL: URL? = nil
    ) -> TaptionTemporaryWorkspaceUsage {
        var removed = TaptionTemporaryWorkspaceUsage.empty
        for directory in modelDownloadStagingDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL
        ) {
            let before = directoryUsage(
                directory,
                fileManager: fileManager,
                includesHiddenFiles: true
            )
            _ = removeContentsPreservingActive(
                of: directory,
                fileManager: fileManager
            )
            let after = directoryUsage(
                directory,
                fileManager: fileManager,
                includesHiddenFiles: true
            )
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
        return removed
    }

    nonisolated static func usage(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        documentsDirectoryURL: URL? = nil,
        applicationSupportDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date(),
        includesE5RTInReclaimableByteCount: Bool = true,
        includesModelDownloadStagingInReclaimableByteCount: Bool = true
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
        total = total.adding(modelDownloadStagingUsage(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL,
            isReclaimable: includesModelDownloadStagingInReclaimableByteCount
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
        applicationSupportDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date()
    ) -> [TaptionTemporaryStorageInventory] {
        var roots: [(TaptionTemporaryStorageOwner, URL)] = [
            (.encodedMedia, encodedMediaCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.encodedMediaStaging, encodedMediaStagingDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.previewProxy, previewProxyCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.previewProxyStaging, previewProxyStagingDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.nativeModelCache, e5rtCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )),
            (.betaDeviceTest, betaDeviceTestDirectory(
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
        ).map { (recreatableCacheOwner(for: $0), $0) })
        roots.append(contentsOf: automationDocumentDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL
        ).map { (.automationEvidence, $0) })
        roots.append(contentsOf: modelDownloadStagingDirectories(
            fileManager: fileManager,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL
        ).map { (.modelDownloadStaging, $0) })
        roots.append(contentsOf: temporaryArtifactDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL
        ).map { (.importExportStaging, $0) })
        roots.append(contentsOf: staleDeveloperCoverageProfileDirectories(
            fileManager: fileManager,
            temporaryDirectoryURL: temporaryDirectoryURL,
            now: now
        ).map { (.developerCoverage, $0) })
        return roots.map { owner, root in
            inventoryEntry(owner: owner, root: root, fileManager: fileManager)
        }
    }

    private nonisolated static func recreatableCacheOwner(
        for directory: URL
    ) -> TaptionTemporaryStorageOwner {
        switch directory.lastPathComponent {
        case "TaptionUILanguageCache":
            return .uiLanguage
        case "TaptionHelpTranslationCache":
            return .helpTranslation
        default:
            return .waveform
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
                                fileCount: entryUsage.fileCount,
                                allocatedByteCount: entryUsage.allocatedByteCount,
                                reclaimableByteCount: entryUsage.reclaimableByteCount
                            )
                        ))
                    }
                }
                var total = candidates.reduce(Int64(0)) {
                    $0 + $1.usage.allocatedByteCount
                }
                var removed = TaptionTemporaryWorkspaceUsage.empty
                for candidate in candidates.sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
                    guard total > maximumByteCount else {
                        break
                    }
                    guard (try? fileManager.removeItem(at: candidate.url)) != nil else { continue }
                    total -= candidate.usage.allocatedByteCount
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

    nonisolated static func storageSchemaMarkerURL(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> URL {
        resolvedCachesDirectory(
            fileManager: fileManager,
            override: cachesDirectoryURL
        ).appendingPathComponent(".taption-storage-schema.json")
    }

    /// Migrates only app-owned structured/cache payloads whose readers use the
    /// compatible codec. Native media, model payloads, diagnostics gzip and
    /// canonical project assets are intentionally absent from this inventory.
    nonisolated static func temporaryStorageMigrationCandidates(
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil
    ) -> [TaptionTemporaryStorageMigrationCandidate] {
        let autosave = regularFiles(
            under: autosaveBackupDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        ).filter {
            let name = $0.lastPathComponent.lowercased()
            return name.hasSuffix(".json")
                || name.hasSuffix(".json.gz")
                || name.hasSuffix(".srt")
                || name.hasSuffix(".srt.gz")
        }.map {
            TaptionTemporaryStorageMigrationCandidate(
                owner: .autosave,
                url: $0,
                maximumExpandedByteCount: 32 * 1_024 * 1_024
            )
        }

        let metadataNames: Set<String> = ["metadata.json", "metadata.json.gz"]
        let encoded = regularFiles(
            under: encodedMediaCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        ).filter {
            metadataNames.contains($0.lastPathComponent.lowercased())
        }.map {
            TaptionTemporaryStorageMigrationCandidate(
                owner: .encodedMedia,
                url: $0,
                maximumExpandedByteCount: 1 * 1_024 * 1_024
            )
        }
        let previews = regularFiles(
            under: previewProxyCacheDirectory(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            ),
            fileManager: fileManager
        ).filter {
            metadataNames.contains($0.lastPathComponent.lowercased())
        }.map {
            TaptionTemporaryStorageMigrationCandidate(
                owner: .previewProxy,
                url: $0,
                maximumExpandedByteCount: 1 * 1_024 * 1_024
            )
        }

        var recreatable: [TaptionTemporaryStorageMigrationCandidate] = []
        for directory in recreatableCacheDirectories(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        ) {
            let owner = recreatableCacheOwner(for: directory)
            let maximumExpandedByteCount: Int = switch owner {
            case .uiLanguage:
                8 * 1_024 * 1_024
            case .helpTranslation:
                16 * 1_024 * 1_024
            default:
                64 * 1_024 * 1_024
            }
            recreatable.append(contentsOf: regularFiles(
                under: directory,
                fileManager: fileManager
            ).map {
                TaptionTemporaryStorageMigrationCandidate(
                    owner: owner,
                    url: $0,
                    maximumExpandedByteCount: maximumExpandedByteCount
                )
            })
        }
        return (autosave + encoded + previews + recreatable).sorted {
            if $0.owner.rawValue == $1.owner.rawValue {
                return $0.url.path < $1.url.path
            }
            return $0.owner.rawValue < $1.owner.rawValue
        }
    }

    nonisolated static func migrateTemporaryStorageIfIdle(
        isIdle: @Sendable () -> Bool,
        fileManager: FileManager = .default,
        cachesDirectoryURL: URL? = nil,
        documentsDirectoryURL: URL? = nil,
        applicationSupportDirectoryURL: URL? = nil,
        temporaryDirectoryURL: URL? = nil,
        generation: Int = 2,
        candidates explicitCandidates: [TaptionTemporaryStorageMigrationCandidate]? = nil,
        availableCapacity: @Sendable (URL) -> Int64? = defaultAvailableCapacity,
        shouldCancel: @Sendable (TaptionTemporaryStorageMigrationEntry) -> Bool = {
            _ in Task.isCancelled
        }
    ) async -> TaptionTemporaryStorageMigrationReport {
        let before = inventory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL,
            temporaryDirectoryURL: temporaryDirectoryURL
        )
        guard !isExecutingOnMainThread(), isIdle() else {
            return TaptionTemporaryStorageMigrationReport(
                entries: [],
                beforeInventory: before,
                afterInventory: before
            )
        }
        let markerURL = storageSchemaMarkerURL(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL
        )
        var marker = readStorageSchemaMarker(
            at: markerURL,
            generation: generation
        )
        let candidates = explicitCandidates
            ?? temporaryStorageMigrationCandidates(
                fileManager: fileManager,
                cachesDirectoryURL: cachesDirectoryURL
            )
        let candidateIDs = Set(candidates.map {
            "\($0.owner.rawValue)|\($0.url.standardizedFileURL.path)"
        })
        marker.entries.removeAll {
            !candidateIDs.contains($0.id) && $0.state == .complete
        }

        for candidate in candidates {
            guard isIdle() else { break }
            let sourceURL = candidate.url.standardizedFileURL
            guard fileManager.fileExists(atPath: sourceURL.path) else {
                continue
            }
            let candidateURL = migrationCandidateURL(for: sourceURL)
            let backupURL = migrationBackupURL(for: sourceURL)
            let entryID = "\(candidate.owner.rawValue)|\(sourceURL.path)"
            let index: Int
            if let existing = marker.entries.firstIndex(where: { $0.id == entryID }) {
                index = existing
            } else {
                marker.entries.append(TaptionTemporaryStorageMigrationEntry(
                    owner: candidate.owner.rawValue,
                    sourcePath: sourceURL.path,
                    candidatePath: candidateURL.path,
                    sourceByteCount: nil,
                    sourceSHA256: nil,
                    candidateByteCount: nil,
                    candidateSHA256: nil,
                    state: .pending,
                    lastError: nil,
                    attempt: 0
                ))
                index = marker.entries.count - 1
            }

            guard TaptionManagedCacheTransactionCoordinator
                .beginExclusiveStorageIfIdle(sourceURL) else {
                marker.entries[index].state = .deferredActive
                marker.entries[index].lastError = nil
                try? writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
                continue
            }
            defer {
                TaptionManagedCacheTransactionCoordinator
                    .endExclusiveStorage(sourceURL)
            }

            do {
                let values = try sourceURL.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .fileSizeKey
                ])
                let maximumStoredByteCount = Int64(
                    candidate.maximumExpandedByteCount
                ) * 2 + 65_536
                guard values.isRegularFile == true,
                      let fileSize = values.fileSize,
                      fileSize >= 0,
                      Int64(fileSize) <= maximumStoredByteCount else {
                    throw TaptionGzip.StreamError.sizeLimitExceeded
                }
                let stored = try Data(
                    contentsOf: sourceURL,
                    options: .mappedIfSafe
                )
                guard let decoded = TaptionGzip.decodeCompatible(
                    stored,
                    maximumOutputByteCount: candidate.maximumExpandedByteCount,
                    allowsRaw: candidate.allowsRaw
                ) else {
                    throw TaptionGzip.StreamError.invalidArchive
                }

                if TaptionGzip.compatibleStorageFormat(of: stored) == .versioned {
                    try? fileManager.removeItem(at: candidateURL)
                    try? fileManager.removeItem(at: backupURL)
                    marker.entries[index].sourceByteCount = Int64(stored.count)
                    marker.entries[index].sourceSHA256 = TaptionGzip.sha256Hex(stored)
                    marker.entries[index].candidateByteCount = Int64(stored.count)
                    marker.entries[index].candidateSHA256 = TaptionGzip.sha256Hex(stored)
                    marker.entries[index].state = .complete
                    marker.entries[index].lastError = nil
                    try writeStorageSchemaMarker(
                        marker,
                        to: markerURL,
                        fileManager: fileManager
                    )
                    continue
                }

                let requiredCapacity = min(
                    Int64.max,
                    max(1 * 1_024 * 1_024, Int64(stored.count) * 2 + 65_536)
                )
                if let capacity = availableCapacity(sourceURL),
                   capacity < requiredCapacity {
                    marker.entries[index].state = .deferredLowSpace
                    marker.entries[index].lastError = nil
                    try writeStorageSchemaMarker(
                        marker,
                        to: markerURL,
                        fileManager: fileManager
                    )
                    continue
                }

                marker.entries[index].attempt += 1
                marker.entries[index].sourceByteCount = Int64(stored.count)
                marker.entries[index].sourceSHA256 = TaptionGzip.sha256Hex(stored)
                marker.entries[index].state = .staging
                marker.entries[index].lastError = nil
                try writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
                if shouldCancel(marker.entries[index]) {
                    throw CancellationError()
                }

                var canReuseCandidate = false
                if fileManager.fileExists(atPath: candidateURL.path),
                   (try? TaptionGzip.verifyVersionedFile(
                        at: candidateURL,
                        maximumStoredByteCount: Int64(
                            candidate.maximumExpandedByteCount * 2 + 65_536
                        ),
                        maximumOutputByteCount: Int64(
                            candidate.maximumExpandedByteCount
                        )
                   )) == Int64(decoded.count) {
                    canReuseCandidate = true
                }
                if !canReuseCandidate {
                    try? fileManager.removeItem(at: candidateURL)
                    _ = try TaptionGzip.writeVersionedCompressedAtomically(
                        decoded,
                        to: candidateURL,
                        maximumInputByteCount: Int64(
                            candidate.maximumExpandedByteCount
                        ),
                        fileManager: fileManager
                    )
                }
                let candidateStored = try Data(
                    contentsOf: candidateURL,
                    options: .mappedIfSafe
                )
                guard TaptionGzip.decodeCompatible(
                    candidateStored,
                    maximumOutputByteCount: candidate.maximumExpandedByteCount,
                    allowsRaw: false
                ) == decoded else {
                    throw TaptionGzip.StreamError.invalidArchive
                }
                marker.entries[index].candidateByteCount = Int64(
                    candidateStored.count
                )
                marker.entries[index].candidateSHA256 = TaptionGzip.sha256Hex(
                    candidateStored
                )
                marker.entries[index].state = .verified
                try writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
                if shouldCancel(marker.entries[index]) {
                    throw CancellationError()
                }

                try? fileManager.removeItem(at: backupURL)
                _ = try fileManager.replaceItemAt(
                    sourceURL,
                    withItemAt: candidateURL,
                    backupItemName: backupURL.lastPathComponent,
                    options: .usingNewMetadataOnly
                )
                marker.entries[index].state = .publishedPendingRetire
                try writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
                try? fileManager.removeItem(at: backupURL)
                marker.entries[index].state = .complete
                marker.entries[index].lastError = nil
                try writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
            } catch is CancellationError {
                marker.entries[index].state = .failed
                marker.entries[index].lastError = "cancelled"
                try? writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
            } catch {
                marker.entries[index].state = .failed
                marker.entries[index].lastError = String(describing: error)
                try? writeStorageSchemaMarker(
                    marker,
                    to: markerURL,
                    fileManager: fileManager
                )
            }
        }

        let after = inventory(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL,
            documentsDirectoryURL: documentsDirectoryURL,
            applicationSupportDirectoryURL: applicationSupportDirectoryURL,
            temporaryDirectoryURL: temporaryDirectoryURL
        )
        return TaptionTemporaryStorageMigrationReport(
            entries: marker.entries.filter { candidateIDs.contains($0.id) },
            beforeInventory: before,
            afterInventory: after
        )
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
        guard (try? resetLegacyStorageIfNeeded(
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL,
            temporaryDirectoryURL: temporaryDirectoryURL
        )) == true else { return false }
        let migration = await migrateTemporaryStorageIfIdle(
            isIdle: isIdle,
            fileManager: fileManager,
            cachesDirectoryURL: cachesDirectoryURL,
            temporaryDirectoryURL: temporaryDirectoryURL
        )
        return migration.failedCount == 0 && migration.deferredCount == 0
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
            // Each check opens a directory enumerator; drain it per entry so a
            // temp root holding thousands of UUID folders never keeps one
            // directory descriptor per folder open until the caller's pool ends.
            return autoreleasepool {
                isStaleDeveloperCoverageProfileDirectory(
                    entry,
                    fileManager: fileManager,
                    now: now,
                    maxAge: maxAge
                )
            }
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
            options: owner == .modelDownloadStaging ? [] : [.skipsHiddenFiles]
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

    private nonisolated static func regularFiles(
        under root: URL,
        fileManager: FileManager
    ) -> [URL] {
        guard fileManager.fileExists(atPath: root.path),
              let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [
                    .isRegularFileKey,
                    .isSymbolicLinkKey
                ],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }
        var result: [URL] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [
                .isRegularFileKey,
                .isSymbolicLinkKey
            ]),
            values.isRegularFile == true,
            values.isSymbolicLink != true else {
                continue
            }
            result.append(url.standardizedFileURL)
        }
        return result.sorted { $0.path < $1.path }
    }

    private nonisolated static func migrationCandidateURL(
        for sourceURL: URL
    ) -> URL {
        sourceURL.deletingLastPathComponent().appendingPathComponent(
            ".\(sourceURL.lastPathComponent).taption-v1.candidate"
        )
    }

    private nonisolated static func migrationBackupURL(
        for sourceURL: URL
    ) -> URL {
        sourceURL.deletingLastPathComponent().appendingPathComponent(
            ".\(sourceURL.lastPathComponent).taption-v1.legacy"
        )
    }

    private nonisolated static func readStorageSchemaMarker(
        at markerURL: URL,
        generation: Int
    ) -> TaptionTemporaryStorageSchemaMarker {
        guard let data = try? Data(contentsOf: markerURL),
              var marker = try? JSONDecoder().decode(
                TaptionTemporaryStorageSchemaMarker.self,
                from: data
              ) else {
            return TaptionTemporaryStorageSchemaMarker(
                generation: generation,
                completedOwners: []
            )
        }
        if marker.generation != generation {
            marker = TaptionTemporaryStorageSchemaMarker(
                generation: generation,
                completedOwners: []
            )
        }
        return marker
    }

    private nonisolated static func writeStorageSchemaMarker(
        _ marker: TaptionTemporaryStorageSchemaMarker,
        to markerURL: URL,
        fileManager: FileManager
    ) throws {
        try fileManager.createDirectory(
            at: markerURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(marker).write(to: markerURL, options: .atomic)
        let handle = try FileHandle(forWritingTo: markerURL)
        defer { try? handle.close() }
        try handle.synchronize()
        try handle.close()
    }

    private nonisolated static func defaultAvailableCapacity(
        _ url: URL
    ) -> Int64? {
        try? url.deletingLastPathComponent().resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        ).volumeAvailableCapacityForImportantUsage
    }

    nonisolated static func removeContentsPreservingActive(
        of url: URL,
        fileManager: FileManager
    ) -> Bool {
        if TaptionManagedCacheTransactionCoordinator.blocksStorageMutation(url) {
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
        fileManager: FileManager,
        includesHiddenFiles: Bool = false
    ) -> TaptionTemporaryWorkspaceUsage {
        TaptionDirectoryUsageScanner.usage(
            of: directory,
            fileManager: fileManager,
            includesHiddenFiles: includesHiddenFiles,
            isReclaimable: { !TaptionManagedCacheTransactionCoordinator.isActiveStorage($0) }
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

    /// A unit-test host writes straight into its temporary directory, and an
    /// interrupted run never removes its folders. Nothing from an earlier run is
    /// read again, yet every leftover folder stays in the container; once a few
    /// thousand pile up, directory scans hold enough descriptors to exhaust the
    /// host (EMFILE) and unrelated tests fail to open their files. The test host
    /// calls this before its first test starts, so every entry present belongs
    /// to an earlier run. It never runs outside a unit-test host.
    @discardableResult
    nonisolated static func clearUnitTestHostTemporaryLeftovers(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default,
        temporaryDirectoryURL: URL? = nil,
        now: Date = Date(),
        minimumAge: TimeInterval = 120
    ) -> Int {
        guard let configurationPath = environment["XCTestConfigurationFilePath"] else {
            return 0
        }
        let root = temporaryDirectoryURL ?? fileManager.temporaryDirectory
        let configurationEntry = URL(fileURLWithPath: configurationPath)
            .standardizedFileURL.pathComponents
        guard let entries = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: []
        ) else {
            return 0
        }
        var removedCount = 0
        for entry in entries {
            // The runner's own configuration lives here and a fresh run's
            // injected files are younger than any leftover.
            let entryComponents = entry.standardizedFileURL.pathComponents
            if entry.pathExtension == "xctestconfiguration"
                || configurationEntry.starts(with: entryComponents) {
                continue
            }
            let modified = (try? entry.resourceValues(
                forKeys: [.contentModificationDateKey]
            ))?.contentModificationDate ?? .distantPast
            guard now.timeIntervalSince(modified) >= minimumAge else { continue }
            if (try? fileManager.removeItem(at: entry)) != nil {
                removedCount += 1
            }
        }
        return removedCount
    }

    private nonisolated static func directoryUsage(
        _ directory: URL,
        fileManager: FileManager
    ) -> TaptionTemporaryWorkspaceUsage {
        TaptionDirectoryUsageScanner.usage(of: directory, fileManager: fileManager)
    }
}

/// The one directory walk behind both workspace usage reports. The managed
/// cache excludes storage a live transaction still owns from the reclaimable
/// total; the temporary workspace has no such registry, so everything counts.
nonisolated enum TaptionDirectoryUsageScanner {
    static func usage(
        of directory: URL,
        fileManager: FileManager,
        includesHiddenFiles: Bool = false,
        isReclaimable: (URL) -> Bool = { _ in true }
    ) -> TaptionTemporaryWorkspaceUsage {
        guard fileManager.fileExists(atPath: directory.path) else { return .empty }
        let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey
            ],
            options: includesHiddenFiles ? [] : [.skipsHiddenFiles]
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
            if isReclaimable(url) {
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
