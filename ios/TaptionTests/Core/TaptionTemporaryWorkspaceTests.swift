import Foundation
import Testing
@testable import Taption

private final class E5RTMarkerRemovalFailingFileManager: FileManager {
    let markerPath: String

    init(markerURL: URL) {
        self.markerPath = Self.canonicalPath(markerURL)
        super.init()
    }

    override func removeItem(at URL: URL) throws {
        if Self.canonicalPath(URL) == markerPath {
            throw NSError(domain: "E5RTTest", code: 1)
        }
        try super.removeItem(at: URL)
    }

    private static func canonicalPath(_ url: URL) -> String {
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
}

struct TaptionTemporaryWorkspaceTests {
    @Test func directoryUsageScannerSeparatesHiddenFilesAndReclaimableBytes() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fileManager.removeItem(at: root) }
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try fileManager.createDirectory(at: nested, withIntermediateDirectories: true)
        let visible = root.appendingPathComponent("visible.bin")
        let pinned = nested.appendingPathComponent("pinned.bin")
        try Data(repeating: 1, count: 1_000).write(to: visible)
        try Data(repeating: 2, count: 2_000).write(to: pinned)
        try Data(repeating: 3, count: 500).write(to: root.appendingPathComponent(".hidden.bin"))

        let all = TaptionDirectoryUsageScanner.usage(of: root, fileManager: fileManager)
        #expect(all.fileCount == 2)
        #expect(all.byteCount == 3_000)
        #expect(all.reclaimableByteCount == all.allocatedByteCount)

        let withHidden = TaptionDirectoryUsageScanner.usage(
            of: root,
            fileManager: fileManager,
            includesHiddenFiles: true
        )
        #expect(withHidden.fileCount == 3)
        #expect(withHidden.byteCount == 3_500)

        let unpinned = TaptionDirectoryUsageScanner.usage(
            of: root,
            fileManager: fileManager,
            isReclaimable: { $0.lastPathComponent != "pinned.bin" }
        )
        #expect(unpinned.fileCount == 2)
        #expect(unpinned.byteCount == 3_000)
        #expect(unpinned.reclaimableByteCount < unpinned.allocatedByteCount)

        #expect(TaptionDirectoryUsageScanner.usage(
            of: root.appendingPathComponent("missing"),
            fileManager: fileManager
        ) == .empty)
    }

    /// The eligibility walk ends early on the first non-profile file, which
    /// leaves that folder's directory enumerator unfinished. Without a pool
    /// per folder, a temp root holding thousands of UUID folders kept one
    /// directory descriptor per folder open until the caller's pool drained
    /// and exhausted the host (EMFILE). The scan must release each as it goes.
    @Test func staleCoverageScanDoesNotHoldADescriptorPerFolder() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fileManager.removeItem(at: root) }
        let folderCount = 800
        for _ in 0..<folderCount {
            let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            // A non-profile file ends the eligibility walk early, leaving the
            // directory enumerator unfinished: the path that must not pile up.
            try Data("profile".utf8).write(to: folder.appendingPathComponent("a-run.profraw"))
            try Data("other".utf8).write(to: folder.appendingPathComponent("b-other.txt"))
            try Data("other".utf8).write(to: folder.appendingPathComponent("c-other.txt"))
        }
        func openDescriptorCount() -> Int {
            (try? fileManager.contentsOfDirectory(atPath: "/dev/fd").count) ?? 0
        }

        var stale: [URL] = []
        var growth = 0
        autoreleasepool {
            let before = openDescriptorCount()
            stale = TaptionManagedCacheWorkspace.staleDeveloperCoverageProfileDirectories(
                temporaryDirectoryURL: root,
                now: Date().addingTimeInterval(7 * 24 * 60 * 60),
                maxAge: 1
            )
            growth = openDescriptorCount() - before
        }

        #expect(stale.isEmpty)
        #expect(growth < 200, "open descriptors grew by \(growth)")
    }

    @Test func unitTestHostLeftoversClearOnlyOldEntriesAndKeepTheRunnerConfiguration() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        let now = Date()
        let old = now.addingTimeInterval(-3_600)
        func make(_ name: String, modified: Date) throws -> URL {
            let url = root.appendingPathComponent(name, isDirectory: true)
            try fileManager.createDirectory(
                at: url.appendingPathComponent("inner", isDirectory: true),
                withIntermediateDirectories: true
            )
            try fileManager.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
            return url
        }
        let staleFolder = try make("BottomMenuSnapshotTests", modified: old)
        let staleUUID = try make(UUID().uuidString, modified: old)
        let freshFolder = try make("fresh-run-artifact", modified: now)
        let configuration = root.appendingPathComponent("run.xctestconfiguration")
        try Data("config".utf8).write(to: configuration)
        try fileManager.setAttributes([.modificationDate: old], ofItemAtPath: configuration.path)

        let notATestHost = TaptionTemporaryWorkspace.clearUnitTestHostTemporaryLeftovers(
            environment: [:],
            temporaryDirectoryURL: root,
            now: now
        )
        #expect(notATestHost == 0)
        #expect(fileManager.fileExists(atPath: staleFolder.path))

        let removed = TaptionTemporaryWorkspace.clearUnitTestHostTemporaryLeftovers(
            environment: ["XCTestConfigurationFilePath": configuration.path],
            temporaryDirectoryURL: root,
            now: now
        )
        #expect(removed == 2)
        #expect(!fileManager.fileExists(atPath: staleFolder.path))
        #expect(!fileManager.fileExists(atPath: staleUUID.path))
        #expect(fileManager.fileExists(atPath: freshFolder.path))
        #expect(fileManager.fileExists(atPath: configuration.path))
    }

    @Test func activeStorageRegistryTreatsSymbolicAliasesAsOnePath() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storage = root.appendingPathComponent("storage", isDirectory: true)
        let alias = root.appendingPathComponent("alias", isDirectory: true)
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: storage)
        let directURL = storage.appendingPathComponent("artifact.m4a")
        let aliasURL = alias.appendingPathComponent("artifact.m4a")

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(directURL)
        #expect(TaptionManagedCacheTransactionCoordinator.isActiveStorage(aliasURL))
        #expect(TaptionManagedCacheTransactionCoordinator.endActiveStorage(aliasURL))
        #expect(!TaptionManagedCacheTransactionCoordinator.isActiveStorage(directURL))
    }

    @Test func managedCacheBudgetKeepsAggregateAtThreeGiB() {
        let gibibyte: Int64 = 1_024 * 1_024 * 1_024
        #expect(AV1EncodedMediaCache.defaultMaximumByteCount == gibibyte)
        #expect(VideoPreviewProxyCache.defaultMaximumByteCount == gibibyte / 2)
        #expect(NLESeekOptimizedPreviewCache.maximumByteCount == gibibyte)
        #expect(
            TaptionManagedCacheBudgetPolicy.aggregateMaximumByteCount
                == 3 * gibibyte
        )
    }

    /// A lane ceiling larger than the aggregate would make the enforcer evict
    /// what a lane just published, so the ceilings must still fit inside it.
    @Test func managedCacheLaneCeilingsFitInsideTheAggregateBudget() {
        let laneCeilings =
            TaptionManagedCacheBudgetPolicy.encodedMediaMaximumByteCount
            + TaptionManagedCacheBudgetPolicy.previewProxyMaximumByteCount
            + TaptionManagedCacheBudgetPolicy.nleSeekPreviewMaximumByteCount
        #expect(
            laneCeilings
                <= TaptionManagedCacheBudgetPolicy.aggregateMaximumByteCount
        )
    }

    @Test func usageCountsFilesInsideWorkspaceNamespace() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let logDirectory = TaptionTemporaryWorkspace.automationLogDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(logDirectory)
        try Data("abc".utf8).write(to: logDirectory.appendingPathComponent("latest.jsonl"))
        try Data("defg".utf8).write(to: logDirectory.appendingPathComponent("input.jsonl"))
        let exportDirectory = TaptionTemporaryWorkspace.exportDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(exportDirectory)
        try Data(repeating: 0x01, count: 7).write(to: exportDirectory.appendingPathComponent("sample.mov"))

        let usage = TaptionTemporaryWorkspace.usage(baseDirectoryURL: baseDirectory)

        #expect(usage.fileCount == 3)
        #expect(usage.byteCount == 14)
    }

    @Test func clearRemovesWorkspaceAndReturnsRemovedUsage() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let voiceDirectory = TaptionTemporaryWorkspace.voiceDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(voiceDirectory)
        try Data(repeating: 0x05, count: 12).write(to: voiceDirectory.appendingPathComponent("capture.caf"))

        let removedUsage = try TaptionTemporaryWorkspace.clear(baseDirectoryURL: baseDirectory)
        let remainingUsage = TaptionTemporaryWorkspace.usage(baseDirectoryURL: baseDirectory)

        #expect(removedUsage.fileCount == 1)
        #expect(removedUsage.byteCount == 12)
        #expect(remainingUsage == .empty)
        #expect(
            !FileManager.default.fileExists(
                atPath: TaptionTemporaryWorkspace.rootDirectory(baseDirectoryURL: baseDirectory).path
            )
        )
    }

    @Test func automaticCleanupPreservesLiveLogsAndRemovesOnlyDisposableArtifacts() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let automationDirectory = TaptionTemporaryWorkspace.automationLogDirectory(
            baseDirectoryURL: baseDirectory
        )
        let exportDirectory = TaptionTemporaryWorkspace.exportDirectory(
            baseDirectoryURL: baseDirectory
        )
        let logPackageDirectory = TaptionTemporaryWorkspace.diagnosticsDirectory(
            baseDirectoryURL: baseDirectory
        ).appendingPathComponent("LogPackages", isDirectory: true)
        try TaptionTemporaryWorkspace.ensureDirectory(automationDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(exportDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(logPackageDirectory)
        let liveLog = automationDirectory.appendingPathComponent("latest.jsonl")
        try Data(repeating: 1, count: 5).write(to: liveLog)
        try Data(repeating: 2, count: 7).write(
            to: exportDirectory.appendingPathComponent("preview.mov")
        )
        try Data(repeating: 3, count: 11).write(
            to: logPackageDirectory.appendingPathComponent("TaptionLogs.txt.gz")
        )

        let removed = try TaptionTemporaryWorkspace.clearRecreatableArtifacts(
            baseDirectoryURL: baseDirectory
        )

        #expect(removed.fileCount == 2)
        #expect(removed.byteCount == 18)
        #expect(FileManager.default.fileExists(atPath: liveLog.path))
        #expect(!FileManager.default.fileExists(atPath: exportDirectory.path))
        #expect(!FileManager.default.fileExists(atPath: logPackageDirectory.path))
    }

    @Test func automaticAndExplicitCleanupPreserveLeasedVoiceRecording() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }
        let voiceDirectory = TaptionTemporaryWorkspace.voiceDirectory(
            baseDirectoryURL: baseDirectory
        )
        try TaptionTemporaryWorkspace.ensureDirectory(voiceDirectory)
        let active = voiceDirectory.appendingPathComponent("active.m4a")
        let idle = voiceDirectory.appendingPathComponent("idle.m4a")
        try Data(repeating: 1, count: 13).write(to: active)
        try Data(repeating: 2, count: 17).write(to: idle)

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        defer {
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        }
        #expect(TaptionManagedCacheTransactionCoordinator.hasActiveStorage)

        let automatic = try TaptionTemporaryWorkspace.clearRecreatableArtifacts(
            baseDirectoryURL: baseDirectory
        )
        #expect(automatic.fileCount == 1)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(!FileManager.default.fileExists(atPath: idle.path))

        TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        #expect(TaptionManagedCacheTransactionCoordinator.isActiveStorage(active))
        let explicit = try TaptionTemporaryWorkspace.clear(
            baseDirectoryURL: baseDirectory
        )
        #expect(explicit.fileCount == 0)
        #expect(FileManager.default.fileExists(atPath: active.path))

        TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        #expect(!TaptionManagedCacheTransactionCoordinator.isActiveStorage(active))
        let released = try TaptionTemporaryWorkspace.clear(
            baseDirectoryURL: baseDirectory
        )
        #expect(released.fileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: active.path))
    }

    @Test func staleEntriesPolicySelectsOnlyEntriesOlderThanMaxAge() {
        let now = Date(timeIntervalSince1970: 100_000)
        let entries = [
            TaptionTemporaryWorkspace.SweepEntry(
                url: URL(fileURLWithPath: "/tmp/fresh.mp4"),
                modifiedAt: now.addingTimeInterval(-600), // 10 min old
                size: 10
            ),
            TaptionTemporaryWorkspace.SweepEntry(
                url: URL(fileURLWithPath: "/tmp/stale.mp4"),
                modifiedAt: now.addingTimeInterval(-7200), // 2 h old
                size: 20
            )
        ]
        let stale = TaptionTemporaryWorkspace.staleEntries(entries, now: now, maxAge: 3600)
        #expect(stale.map(\.url.lastPathComponent) == ["stale.mp4"])
    }

    @Test func sweepRemovesOnlyStaleVideoCompatibilityFiles() throws {
        let baseDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: baseDirectory) }

        let dir = TaptionTemporaryWorkspace.videoCompatibilityDirectory(baseDirectoryURL: baseDirectory)
        try TaptionTemporaryWorkspace.ensureDirectory(dir)
        let staleURL = dir.appendingPathComponent("transcoded_old.mp4")
        let freshURL = dir.appendingPathComponent("transcoded_new.mp4")
        try Data(repeating: 0x02, count: 30).write(to: staleURL)
        try Data(repeating: 0x03, count: 5).write(to: freshURL)
        // Age the stale file two hours into the past.
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-7200)],
            ofItemAtPath: staleURL.path
        )

        let result = TaptionTemporaryWorkspace.sweepStaleVideoCompatibilityArtifacts(
            maxAge: 3600,
            baseDirectoryURL: baseDirectory
        )

        #expect(result.removedFileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: staleURL.path))
        #expect(FileManager.default.fileExists(atPath: freshURL.path))
    }

    @Test func managedCacheUsageAndClearIncludeBetaRunsAndE5RTOnlyWhenAllowed() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let documents = caches.appendingPathComponent("Documents", isDirectory: true)
        let temporary = caches.appendingPathComponent("tmp", isDirectory: true)
        let beta = TaptionManagedCacheWorkspace.betaDeviceTestDirectory(cachesDirectoryURL: caches)
            .appendingPathComponent("run-1", isDirectory: true)
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(cachesDirectoryURL: caches)
        let encoded = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(cachesDirectoryURL: caches)
        let proxy = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(cachesDirectoryURL: caches)
        try FileManager.default.createDirectory(at: beta, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: encoded, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: proxy, withIntermediateDirectories: true)
        let testRuns = documents.appendingPathComponent("TaptionTests/Runs", isDirectory: true)
        let stagedTest = documents.appendingPathComponent("test", isDirectory: true)
        try FileManager.default.createDirectory(at: testRuns, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: stagedTest, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 11).write(to: beta.appendingPathComponent("fixture.mp4"))
        try Data(repeating: 2, count: 17).write(to: e5rt.appendingPathComponent("weights.bin"))
        try Data(repeating: 3, count: 23).write(to: testRuns.appendingPathComponent("result.json"))
        try Data(repeating: 4, count: 29).write(to: stagedTest.appendingPathComponent("fixture.mp4"))
        try Data(repeating: 5, count: 31).write(to: encoded.appendingPathComponent("source_enc.mp4"))
        try Data(repeating: 6, count: 37).write(to: proxy.appendingPathComponent("source_proxy.mp4"))

        let usageBeforeClear = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(usageBeforeClear.byteCount == 148)
        #expect(usageBeforeClear.reclaimableByteCount == usageBeforeClear.allocatedByteCount)
        let betaOnly = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(betaOnly.byteCount == 131)
        #expect(!FileManager.default.fileExists(atPath: encoded.path))
        #expect(!FileManager.default.fileExists(atPath: proxy.path))
        #expect(FileManager.default.fileExists(atPath: e5rt.path))
        let usageAfterFirstClear = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(betaOnly.byteCount + usageAfterFirstClear.byteCount == usageBeforeClear.byteCount)
        #expect(betaOnly.fileCount + usageAfterFirstClear.fileCount == usageBeforeClear.fileCount)
        #expect(
            betaOnly.allocatedByteCount + usageAfterFirstClear.allocatedByteCount
                == usageBeforeClear.allocatedByteCount
        )
        #expect(
            betaOnly.reclaimableByteCount + usageAfterFirstClear.reclaimableByteCount
                == usageBeforeClear.reclaimableByteCount
        )
        let remaining = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: true,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(remaining.byteCount == 17)
        #expect(remaining.fileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: e5rt.path))
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ) == .empty)
    }

    @Test func deferredE5RTPurgeRunsBeforeTheNextRuntimeLoad() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(
            cachesDirectoryURL: caches
        )
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 29).write(
            to: e5rt.appendingPathComponent("compiled.bin")
        )

        let activeRuntimeUsage = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: caches.appendingPathComponent("Documents"),
            temporaryDirectoryURL: caches.appendingPathComponent("tmp"),
            includesE5RTInReclaimableByteCount: false
        )
        #expect(activeRuntimeUsage.byteCount == 29)
        #expect(activeRuntimeUsage.allocatedByteCount > 0)
        #expect(activeRuntimeUsage.reclaimableByteCount == 0)

        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(
            cachesDirectoryURL: caches
        )
        let deferredUsage = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: caches.appendingPathComponent("Documents"),
            temporaryDirectoryURL: caches.appendingPathComponent("tmp")
        )
        #expect(deferredUsage.byteCount == 29)
        #expect(deferredUsage.e5rtPurgeDeferred)

        let removed = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded(
            cachesDirectoryURL: caches
        )

        #expect(removed.byteCount == 29)
        #expect(removed.fileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: e5rt.path))
        #expect(!TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(
            cachesDirectoryURL: caches
        ))
    }

    @Test func e5rtClearPreservesActiveFilesAndRetriesDeferredPurge() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(
            cachesDirectoryURL: caches
        )
        let active = e5rt.appendingPathComponent("active.bin")
        let idle = e5rt.appendingPathComponent("idle.bin")
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 13).write(to: active)
        try Data(repeating: 2, count: 17).write(to: idle)

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        var activeLease = true
        defer {
            if activeLease {
                TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
            }
        }

        let removed = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: true,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: caches.appendingPathComponent("Documents"),
            temporaryDirectoryURL: caches.appendingPathComponent("tmp")
        )
        #expect(removed.byteCount == 17)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(!FileManager.default.fileExists(atPath: idle.path))

        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(
            cachesDirectoryURL: caches
        )
        let deferred = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded(
            cachesDirectoryURL: caches
        )
        #expect(deferred.byteCount == 0)
        #expect(deferred.e5rtPurgeDeferred)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(
            cachesDirectoryURL: caches
        ))

        TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        activeLease = false
        let retried = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded(
            cachesDirectoryURL: caches
        )
        #expect(retried.byteCount == 13)
        #expect(!FileManager.default.fileExists(atPath: e5rt.path))
        #expect(!TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(
            cachesDirectoryURL: caches
        ))
    }

    @Test func deferredE5RTPurgePreservesPartialRemovalAndReportsDeferred() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(
            cachesDirectoryURL: caches
        )
        let active = e5rt.appendingPathComponent("active.bin")
        let idle = e5rt.appendingPathComponent("idle.bin")
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 13).write(to: active)
        try Data(repeating: 2, count: 17).write(to: idle)
        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(
            cachesDirectoryURL: caches
        )

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        defer { TaptionManagedCacheTransactionCoordinator.endActiveStorage(active) }
        let result = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded(
            cachesDirectoryURL: caches
        )

        #expect(result.byteCount == 17)
        #expect(result.fileCount == 1)
        #expect(result.e5rtPurgeDeferred)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(!FileManager.default.fileExists(atPath: idle.path))
        #expect(TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(
            cachesDirectoryURL: caches
        ))
    }

    private func detachedE5RTFolders(in caches: URL) -> [String] {
        let parent = TaptionManagedCacheWorkspace.e5rtCacheDirectory(cachesDirectoryURL: caches)
            .deletingLastPathComponent()
        return ((try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? [])
            .filter { $0.hasPrefix(TaptionManagedCacheWorkspace.detachedE5RTFolderPrefix) }
    }

    @Test func coldLaunchE5RTDetachMovesCacheAsideAndBackgroundPurgeDeletesIt() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(cachesDirectoryURL: caches)
        let nested = e5rt.appendingPathComponent("bundle/model", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 13).write(to: nested.appendingPathComponent("a.bin"))
        try Data(repeating: 2, count: 17).write(to: e5rt.appendingPathComponent("b.bin"))
        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(cachesDirectoryURL: caches)

        let result = TaptionManagedCacheWorkspace.detachDeferredE5RTIfNeeded(cachesDirectoryURL: caches)

        #expect(result == .detached)
        #expect(!FileManager.default.fileExists(atPath: e5rt.path))
        #expect(!TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(cachesDirectoryURL: caches))
        #expect(detachedE5RTFolders(in: caches).count == 1)

        let removed = TaptionManagedCacheWorkspace.purgeDetachedE5RTFolders(cachesDirectoryURL: caches)

        #expect(removed.byteCount == 30)
        #expect(removed.fileCount == 2)
        #expect(detachedE5RTFolders(in: caches).isEmpty)
    }

    @Test func coldLaunchE5RTDetachWithActiveFileFallsBackAndKeepsMarker() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(cachesDirectoryURL: caches)
        let active = e5rt.appendingPathComponent("active.bin")
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 13).write(to: active)
        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(cachesDirectoryURL: caches)
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        defer { TaptionManagedCacheTransactionCoordinator.endActiveStorage(active) }

        let result = TaptionManagedCacheWorkspace.detachDeferredE5RTIfNeeded(cachesDirectoryURL: caches)

        #expect(result == .fallbackRequired)
        #expect(FileManager.default.fileExists(atPath: active.path))
        #expect(TaptionManagedCacheWorkspace.isE5RTPurgeDeferred(cachesDirectoryURL: caches))
        #expect(detachedE5RTFolders(in: caches).isEmpty)
    }

    @Test func coldLaunchE5RTPurgeReclaimsAFolderAKilledLaunchLeftBehind() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(cachesDirectoryURL: caches)
        let leftover = e5rt.deletingLastPathComponent()
            .appendingPathComponent(TaptionManagedCacheWorkspace.detachedE5RTFolderPrefix + "killed", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 3, count: 11).write(to: leftover.appendingPathComponent("c.bin"))
        try Data(repeating: 4, count: 5).write(to: e5rt.appendingPathComponent("live.bin"))

        #expect(TaptionManagedCacheWorkspace.detachDeferredE5RTIfNeeded(cachesDirectoryURL: caches) == .notRequested)
        let removed = TaptionManagedCacheWorkspace.purgeDetachedE5RTFolders(cachesDirectoryURL: caches)

        #expect(removed.fileCount == 1)
        #expect(removed.byteCount == 11)
        #expect(!FileManager.default.fileExists(atPath: leftover.path))
        #expect(FileManager.default.fileExists(atPath: e5rt.appendingPathComponent("live.bin").path))
    }

    @Test func coldLaunchE5RTPurgePreservesPartialRemovalAndReportsFailure() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let marker = TaptionManagedCacheWorkspace.e5rtPurgeMarkerURL(
            cachesDirectoryURL: caches
        )
        let fileManager = E5RTMarkerRemovalFailingFileManager(markerURL: marker)
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(
            fileManager: fileManager,
            cachesDirectoryURL: caches
        )
        try fileManager.createDirectory(at: e5rt, withIntermediateDirectories: true)
        try Data(repeating: 4, count: 29).write(
            to: e5rt.appendingPathComponent("compiled.bin")
        )
        try TaptionManagedCacheWorkspace.requestDeferredE5RTPurge(
            fileManager: fileManager,
            cachesDirectoryURL: caches
        )

        do {
            _ = try TaptionManagedCacheWorkspace.purgeDeferredE5RTIfNeeded(
                fileManager: fileManager,
                cachesDirectoryURL: caches
            )
            Issue.record("expected marker removal failure")
        } catch let error as TaptionE5RTPurgeFailure {
            #expect(error.removedUsage.byteCount == 29)
            #expect(error.removedUsage.fileCount == 1)
            #expect(error.reason.hasPrefix("purge_marker_remove_failed"))
        }
        #expect(!FileManager.default.fileExists(atPath: e5rt.path))
        #expect(fileManager.fileExists(atPath: marker.path))
    }

    @Test func managedCacheClearRemovesOnlyStaleCoverageProfileDirectories() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporaryRoot = root.appendingPathComponent("tmp", isDirectory: true)
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let staleDirectory = temporaryRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let freshDirectory = temporaryRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let mixedDirectory = temporaryRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let nonUUIDDirectory = temporaryRoot.appendingPathComponent("coverage", isDirectory: true)
        for directory in [staleDirectory, freshDirectory, mixedDirectory, nonUUIDDirectory] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let staleProfile = staleDirectory.appendingPathComponent("device-1.profraw")
        let freshProfile = freshDirectory.appendingPathComponent("device-2.profraw")
        let mixedProfile = mixedDirectory.appendingPathComponent("device-3.profraw")
        let nonUUIDProfile = nonUUIDDirectory.appendingPathComponent("device-4.profraw")
        try Data(repeating: 1, count: 13).write(to: staleProfile)
        try Data(repeating: 2, count: 17).write(to: freshProfile)
        try Data(repeating: 3, count: 19).write(to: mixedProfile)
        try Data(repeating: 4, count: 23).write(to: nonUUIDProfile)
        try Data(repeating: 5, count: 29).write(to: mixedDirectory.appendingPathComponent("keep.txt"))
        let now = Date(timeIntervalSince1970: 2_000_000)
        let staleDate = now.addingTimeInterval(-7_200)
        let freshDate = now.addingTimeInterval(-300)
        for profile in [staleProfile, mixedProfile, nonUUIDProfile] {
            try FileManager.default.setAttributes(
                [.modificationDate: staleDate],
                ofItemAtPath: profile.path
            )
        }
        try FileManager.default.setAttributes(
            [.modificationDate: freshDate],
            ofItemAtPath: freshProfile.path
        )

        #expect(TaptionManagedCacheWorkspace.staleDeveloperCoverageProfileDirectories(
            temporaryDirectoryURL: temporaryRoot,
            now: now
        ) == [staleDirectory])
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporaryRoot,
            now: now
        ).byteCount == 13)

        let removed = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporaryRoot,
            now: now
        )

        #expect(removed.byteCount == 13)
        #expect(removed.fileCount == 1)
        #expect(!FileManager.default.fileExists(atPath: staleDirectory.path))
        #expect(FileManager.default.fileExists(atPath: freshDirectory.path))
        #expect(FileManager.default.fileExists(atPath: mixedDirectory.path))
        #expect(FileManager.default.fileExists(atPath: nonUUIDDirectory.path))
    }

    @Test func explicitManagedClearCountsAndRemovesAllRebuildableLegacyCachesAndTempExports() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)

        var expectedByteCount: Int64 = 0
        for (index, directory) in TaptionManagedCacheWorkspace
            .recreatableCacheDirectories(cachesDirectoryURL: caches)
            .enumerated() {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let byteCount = index + 3
            try Data(repeating: UInt8(index), count: byteCount)
                .write(to: directory.appendingPathComponent("cache.bin"))
            expectedByteCount += Int64(byteCount)
        }
        let exportRoots = [
            temporary.appendingPathComponent("TaptionProjectExports", isDirectory: true),
            temporary.appendingPathComponent("TaptionProjectImports", isDirectory: true),
            temporary.appendingPathComponent("TaptionLumaExports", isDirectory: true),
            temporary.appendingPathComponent("TaptionFinalCutExport-\(UUID().uuidString)", isDirectory: true)
        ]
        for (index, directory) in exportRoots.enumerated() {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let byteCount = index + 11
            try Data(repeating: UInt8(index), count: byteCount)
                .write(to: directory.appendingPathComponent("staged.bin"))
            expectedByteCount += Int64(byteCount)
        }
        let unrelated = temporary.appendingPathComponent("KeepMe", isDirectory: true)
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        try Data(repeating: 9, count: 101).write(to: unrelated.appendingPathComponent("truth.bin"))

        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ).byteCount == expectedByteCount)

        let removed = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )

        #expect(removed.byteCount == expectedByteCount)
        #expect(removed.fileCount == 9)
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ) == .empty)
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    @Test func staleBetaRunSweepPreservesFreshRun() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let root = TaptionManagedCacheWorkspace.betaDeviceTestDirectory(cachesDirectoryURL: caches)
        let stale = root.appendingPathComponent("stale", isDirectory: true)
        let fresh = root.appendingPathComponent("fresh", isDirectory: true)
        try FileManager.default.createDirectory(at: stale, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try Data(repeating: 3, count: 13).write(to: stale.appendingPathComponent("old.mp4"))
        try Data(repeating: 4, count: 19).write(to: fresh.appendingPathComponent("new.mp4"))
        let now = Date()
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-10_000)],
            ofItemAtPath: stale.path
        )

        let removed = TaptionManagedCacheWorkspace.sweepStaleBetaDeviceTestRuns(
            now: now,
            maxAge: 7_200,
            cachesDirectoryURL: caches
        )
        #expect(removed.byteCount == 13)
        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(FileManager.default.fileExists(atPath: fresh.path))
    }

    @Test func managedCacheClearPreservesActiveDerivedMediaEntries() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let documents = caches.appendingPathComponent("Documents", isDirectory: true)
        let temporary = caches.appendingPathComponent("tmp", isDirectory: true)
        let encodedRoot = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let activeEntry = encodedRoot.appendingPathComponent("active", isDirectory: true)
        let staleEntry = encodedRoot.appendingPathComponent("stale", isDirectory: true)
        let proxyRoot = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        )
        let activeProxyEntry = proxyRoot.appendingPathComponent("active", isDirectory: true)
        let staleProxyEntry = proxyRoot.appendingPathComponent("stale", isDirectory: true)
        try FileManager.default.createDirectory(at: activeEntry, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staleEntry, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: activeProxyEntry, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: staleProxyEntry, withIntermediateDirectories: true)
        let activeOutput = activeEntry.appendingPathComponent("active_enc.mp4")
        try Data(repeating: 1, count: 10).write(to: activeOutput)
        try Data(repeating: 2, count: 20).write(to: staleEntry.appendingPathComponent("stale_enc.mp4"))
        let activeProxy = activeProxyEntry.appendingPathComponent("active_proxy.mp4")
        try Data(repeating: 3, count: 12).write(to: activeProxy)
        try Data(repeating: 4, count: 22).write(to: staleProxyEntry.appendingPathComponent("stale_proxy.mp4"))

        let removed = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            preservingEncodedMediaURL: activeOutput,
            preservingPreviewProxyURL: activeProxy,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )

        #expect(removed.byteCount == 42)
        #expect(FileManager.default.fileExists(atPath: activeOutput.path))
        #expect(!FileManager.default.fileExists(atPath: staleEntry.path))
        #expect(FileManager.default.fileExists(atPath: activeProxy.path))
        #expect(!FileManager.default.fileExists(atPath: staleProxyEntry.path))
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ).byteCount == 22)
    }

    @Test func automaticManagedCleanupPreservesRuntimeAndTestEvidence() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let encoded = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let proxy = TaptionManagedCacheWorkspace.previewProxyCacheDirectory(
            cachesDirectoryURL: caches
        )
        let e5rt = TaptionManagedCacheWorkspace.e5rtCacheDirectory(
            cachesDirectoryURL: caches
        )
        let beta = TaptionManagedCacheWorkspace.betaDeviceTestDirectory(
            cachesDirectoryURL: caches
        )
        for directory in [encoded, proxy, e5rt, beta] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(repeating: 1, count: 4).write(to: directory.appendingPathComponent("data.bin"))
        }

        let removed = try TaptionManagedCacheWorkspace.clearRecreatableMediaCaches(
            cachesDirectoryURL: caches
        )

        #expect(removed.fileCount == 2)
        #expect(!FileManager.default.fileExists(atPath: encoded.path))
        #expect(!FileManager.default.fileExists(atPath: proxy.path))
        #expect(FileManager.default.fileExists(atPath: e5rt.path))
        #expect(FileManager.default.fileExists(atPath: beta.path))
    }

    @Test func automaticCleanupSkipsExplicitDeviceAndConsoleRuns() {
        #expect(ContentViewModel.automaticCacheCleanupAllowed(environment: [:]))
        #expect(!ContentViewModel.automaticCacheCleanupAllowed(
            environment: ["TAPTION_BETA_DEVICE_TEST": "1"]
        ))
        #expect(!ContentViewModel.automaticCacheCleanupAllowed(
            environment: ["TAPTION_TEST_CONSOLE_AUTORUN": "all"]
        ))
    }

    @Test func inventoryReportsLogicalAndAllocatedBytesAndSkipsActiveFile() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let active = root.appendingPathComponent("active.bin")
        let idle = root.appendingPathComponent("idle.bin")
        try Data(repeating: 1, count: 17).write(to: active)
        try Data(repeating: 2, count: 23).write(to: idle)
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        defer { TaptionManagedCacheTransactionCoordinator.endActiveStorage(active) }

        let entry = try #require(TaptionManagedCacheWorkspace.inventory(
            cachesDirectoryURL: caches
        ).first { $0.owner == .encodedMedia })
        #expect(entry.logicalByteCount == 23)
        #expect(entry.allocatedByteCount >= entry.logicalByteCount)
        #expect(entry.fileCount == 1)
        #expect(entry.skippedActiveFileCount == 1)
    }

    @Test func inventoryPartitionsEveryManagedStorageRootAndActiveStaging() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        let encodedStagingEntry = TaptionManagedCacheWorkspace
            .encodedMediaStagingDirectory(cachesDirectoryURL: caches)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let encodedStagingFile = encodedStagingEntry.appendingPathComponent("active.bin")
        let previewStagingFile = TaptionManagedCacheWorkspace
            .previewProxyStagingDirectory(cachesDirectoryURL: caches)
            .appendingPathComponent("idle.bin")
        let betaFile = TaptionManagedCacheWorkspace
            .betaDeviceTestDirectory(cachesDirectoryURL: caches)
            .appendingPathComponent("device.json")
        let waveformFile = caches
            .appendingPathComponent("TaptionWaveformPeakCache", isDirectory: true)
            .appendingPathComponent("peaks.bin")
        let languageFile = caches
            .appendingPathComponent("TaptionUILanguageCache", isDirectory: true)
            .appendingPathComponent("language.json")
        let helpFile = caches
            .appendingPathComponent("TaptionHelpTranslationCache", isDirectory: true)
            .appendingPathComponent("help.json")
        let modelDownloadFile = documents
            .appendingPathComponent("WhisperModels/Menu/repository/.cache", isDirectory: true)
            .appendingPathComponent(
                "huggingface/download/model/partial.bin",
                isDirectory: false
            )
        let automationFile = documents
            .appendingPathComponent("TaptionTests", isDirectory: true)
            .appendingPathComponent("run.jsonl")
        let exportFile = temporary
            .appendingPathComponent("TaptionProjectExports", isDirectory: true)
            .appendingPathComponent("export.tmp")
        let now = Date(timeIntervalSince1970: 2_000_000)
        let coverageFile = temporary
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("device.profraw")
        let files = [
            encodedStagingFile,
            previewStagingFile,
            betaFile,
            waveformFile,
            languageFile,
            helpFile,
            modelDownloadFile,
            automationFile,
            exportFile,
            coverageFile
        ]
        for (index, file) in files.enumerated() {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(repeating: UInt8(index + 1), count: index + 1).write(to: file)
        }
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-7_200)],
            ofItemAtPath: coverageFile.path
        )
        TaptionManagedCacheTransactionCoordinator.beginEncodedMediaStaging(
            encodedStagingEntry
        )
        defer {
            TaptionManagedCacheTransactionCoordinator.endEncodedMediaStaging(
                encodedStagingEntry
            )
        }

        let activeInventory = TaptionManagedCacheWorkspace.inventory(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary,
            now: now
        )
        let expectedOwners: Set<TaptionTemporaryStorageOwner> = [
            .encodedMediaStaging,
            .previewProxyStaging,
            .betaDeviceTest,
            .waveform,
            .uiLanguage,
            .helpTranslation,
            .modelDownloadStaging,
            .automationEvidence,
            .importExportStaging,
            .developerCoverage
        ]
        #expect(expectedOwners.isSubset(of: Set(activeInventory.map(\.owner))))
        let activeStaging = try #require(activeInventory.first {
            $0.owner == .encodedMediaStaging
        })
        #expect(activeStaging.logicalByteCount == 0)
        #expect(activeStaging.reclaimableByteCount == 0)
        #expect(activeStaging.skippedActiveFileCount == 1)
        #expect(activeInventory.first { $0.owner == .waveform }?.logicalByteCount == 4)
        #expect(activeInventory.first { $0.owner == .uiLanguage }?.logicalByteCount == 5)
        #expect(activeInventory.first { $0.owner == .helpTranslation }?.logicalByteCount == 6)
        #expect(activeInventory.first { $0.owner == .modelDownloadStaging }?.logicalByteCount == 7)
        #expect(activeInventory.first { $0.owner == .automationEvidence }?.logicalByteCount == 8)
        #expect(activeInventory.first { $0.owner == .importExportStaging }?.logicalByteCount == 9)
        #expect(activeInventory.first { $0.owner == .developerCoverage }?.logicalByteCount == 10)

        TaptionManagedCacheTransactionCoordinator.endEncodedMediaStaging(
            encodedStagingEntry
        )
        let idleStaging = try #require(
            TaptionManagedCacheWorkspace.inventory(
                cachesDirectoryURL: caches,
                documentsDirectoryURL: documents,
                temporaryDirectoryURL: temporary,
                now: now
            ).first { $0.owner == .encodedMediaStaging }
        )
        #expect(idleStaging.logicalByteCount == 1)
        #expect(idleStaging.fileCount == 1)
        #expect(idleStaging.skippedActiveFileCount == 0)
    }

    @Test func modelDownloadStagingUsageAndClearPreserveInstalledModels() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let applicationSupport = root.appendingPathComponent(
            "Application Support",
            isDirectory: true
        )
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        let installed = documents
            .appendingPathComponent("WhisperModels/Menu/repository/model", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
        let currentStaging = installed
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface/download/current.bin", isDirectory: false)
        let legacyStaging = applicationSupport
            .appendingPathComponent(
                "WhisperModels/Menu/legacy/.cache/huggingface/download/legacy.bin",
                isDirectory: false
            )
        for (url, byteCount) in [(installed, 11), (currentStaging, 13), (legacyStaging, 17)] {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(repeating: 1, count: byteCount).write(to: url)
        }

        let usage = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            applicationSupportDirectoryURL: applicationSupport,
            temporaryDirectoryURL: temporary
        )
        #expect(usage.byteCount == 30)
        #expect(usage.fileCount == 2)
        let activeUsage = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            applicationSupportDirectoryURL: applicationSupport,
            temporaryDirectoryURL: temporary,
            includesModelDownloadStagingInReclaimableByteCount: false
        )
        #expect(activeUsage.byteCount == 30)
        #expect(activeUsage.reclaimableByteCount == 0)
        let inventory = TaptionManagedCacheWorkspace.inventory(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            applicationSupportDirectoryURL: applicationSupport,
            temporaryDirectoryURL: temporary
        ).filter { $0.owner == .modelDownloadStaging }
        #expect(inventory.reduce(Int64(0)) { $0 + $1.logicalByteCount } == 30)
        #expect(inventory.reduce(0) { $0 + $1.fileCount } == 2)

        let removed = TaptionManagedCacheWorkspace.clearModelDownloadStaging(
            documentsDirectoryURL: documents,
            applicationSupportDirectoryURL: applicationSupport
        )
        #expect(removed.byteCount == 30)
        #expect(removed.fileCount == 2)
        #expect(FileManager.default.fileExists(atPath: installed.path))
        #expect(!FileManager.default.fileExists(atPath: currentStaging.path))
        #expect(!FileManager.default.fileExists(atPath: legacyStaging.path))
    }

    @Test func legacyResetIsOneTimeAndPreservesCanonicalFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        let encoded = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let canonical = caches.appendingPathComponent("canonical.taptionproj")
        let autosave = TaptionManagedCacheWorkspace.autosaveBackupDirectory(
            cachesDirectoryURL: caches
        ).appendingPathComponent("recoverable.autosave")
        try FileManager.default.createDirectory(at: encoded, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: autosave.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 1, count: 9).write(to: encoded.appendingPathComponent("old.bin"))
        try Data(repeating: 2, count: 11).write(to: canonical)
        try Data(repeating: 3, count: 13).write(to: autosave)
        let scratch = TaptionTemporaryWorkspace.rootDirectory(
            baseDirectoryURL: temporary
        ).appendingPathComponent("legacy.tmp")
        try FileManager.default.createDirectory(
            at: scratch.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 4, count: 17).write(to: scratch)

        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches,
            temporaryDirectoryURL: temporary
        ))
        #expect(FileManager.default.fileExists(atPath: encoded.path))
        #expect(FileManager.default.fileExists(atPath: canonical.path))
        #expect(FileManager.default.fileExists(atPath: autosave.path))
        #expect(!FileManager.default.fileExists(atPath: scratch.path))
        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches,
            temporaryDirectoryURL: temporary
        ))
    }

    @Test func explicitClearReportsButPreservesRecoverableAutosave() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        let autosave = TaptionManagedCacheWorkspace.autosaveBackupDirectory(
            cachesDirectoryURL: caches
        ).appendingPathComponent("recoverable.autosave")
        try FileManager.default.createDirectory(
            at: autosave.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 1, count: 19).write(to: autosave)

        let autosaveInventory = try #require(
            TaptionManagedCacheWorkspace.inventory(
                cachesDirectoryURL: caches,
                documentsDirectoryURL: documents,
                temporaryDirectoryURL: temporary
            ).first { $0.owner == .autosave }
        )
        #expect(autosaveInventory.logicalByteCount == 19)
        #expect(autosaveInventory.reclaimableByteCount == 0)

        let removed = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: true,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )

        #expect(removed == .empty)
        #expect(FileManager.default.fileExists(atPath: autosave.path))
        let remaining = TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(remaining.byteCount == 19)
        #expect(remaining.reclaimableByteCount == 0)
    }

    @Test func activeLegacyResetDefersMarkerUntilTheNextIdlePass() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let temporary = root.appendingPathComponent("tmp", isDirectory: true)
        let workspace = TaptionTemporaryWorkspace.rootDirectory(
            baseDirectoryURL: temporary
        )
        let active = workspace.appendingPathComponent("active.bin")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 3).write(to: active)
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        #expect(!(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches,
            temporaryDirectoryURL: temporary
        )))
        #expect(FileManager.default.fileExists(atPath: active.path))
        TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches,
            temporaryDirectoryURL: temporary
        ))
        #expect(!FileManager.default.fileExists(atPath: active.path))
    }

    @Test func aggregateLruEvictsOldestManagedEntryWithoutTouchingOtherRoots() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let oldest = root.appendingPathComponent("oldest", isDirectory: true)
        let newest = root.appendingPathComponent("newest", isDirectory: true)
        try FileManager.default.createDirectory(at: oldest, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: newest, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 13).write(to: oldest.appendingPathComponent("a.bin"))
        try Data(repeating: 2, count: 13).write(to: newest.appendingPathComponent("b.bin"))
        let retainedAllocatedByteCount = Int64(
            try #require(
                newest.appendingPathComponent("b.bin").resourceValues(
                    forKeys: [.totalFileAllocatedSizeKey]
                ).totalFileAllocatedSize
            )
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1)],
            ofItemAtPath: oldest.path
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 2)],
            ofItemAtPath: newest.path
        )

        let removed = TaptionManagedCacheWorkspace.enforceAggregateBudget(
            cachesDirectoryURL: caches,
            maximumByteCount: retainedAllocatedByteCount
        )
        #expect(removed.byteCount == 13)
        #expect(!FileManager.default.fileExists(atPath: oldest.path))
        #expect(FileManager.default.fileExists(atPath: newest.path))
    }

    @Test func generationStateRetainsClearVerdictAcrossManyRoots() {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let clearedRoot = base.appendingPathComponent("cleared", isDirectory: true)
        let staleToken = TaptionManagedCacheTransactionCoordinator
            .beginEncodedMediaStore(root: clearedRoot)
        TaptionManagedCacheTransactionCoordinator.clearEncodedMediaRoot(
            root: clearedRoot
        ) {}

        for index in 0..<80 {
            _ = TaptionManagedCacheTransactionCoordinator.beginEncodedMediaStore(
                root: base.appendingPathComponent("root-\(index)", isDirectory: true)
            )
        }

        let stalePublication = TaptionManagedCacheTransactionCoordinator
            .publishEncodedMedia(root: clearedRoot, generation: staleToken) { true }
        #expect(stalePublication == nil)
    }

    @Test func aggregateBudgetWaitsForManagedPublishTransaction() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let root = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let token = TaptionManagedCacheTransactionCoordinator
            .beginEncodedMediaStore(root: root)
        let publishEntered = DispatchSemaphore(value: 0)
        let releasePublish = DispatchSemaphore(value: 0)
        let publishFinished = DispatchSemaphore(value: 0)
        let budgetStarted = DispatchSemaphore(value: 0)
        let budgetFinished = DispatchSemaphore(value: 0)
        // Both halves of this test park a thread until the other half releases
        // it. A GCD queue -- even a private one -- runs on the shared,
        // non-overcommit worker pool, so parking there starves every other work
        // item in the process and the whole test times out instead of failing
        // for a real reason. See TestParkedThread.swift.
        runOnParkedThread {
            _ = TaptionManagedCacheTransactionCoordinator.publishEncodedMedia(
                root: root,
                generation: token
            ) {
                publishEntered.signal()
                _ = releasePublish.wait(timeout: .now() + 10)
            }
            publishFinished.signal()
        }
        #expect(publishEntered.wait(timeout: .now() + 1) == .success)

        runOnParkedThread {
            budgetStarted.signal()
            _ = TaptionManagedCacheWorkspace.enforceAggregateBudget(
                cachesDirectoryURL: caches,
                maximumByteCount: 0
            )
            budgetFinished.signal()
        }
        #expect(budgetStarted.wait(timeout: .now() + 1) == .success)
        #expect(budgetFinished.wait(timeout: .now() + 0.05) == .timedOut)
        releasePublish.signal()
        #expect(publishFinished.wait(timeout: .now() + 1) == .success)
        #expect(budgetFinished.wait(timeout: .now() + 1) == .success)
    }

    @Test func versionedTemporaryStorageRoundTripsLegacyAndRejectsCorruption() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("payload.cache")
        let payload = Data(repeating: 0x4a, count: 128 * 1_024)
        let legacy = try #require(TaptionGzip.compressed(payload))

        #expect(TaptionGzip.compatibleStorageFormat(of: payload) == .raw)
        #expect(TaptionGzip.compatibleStorageFormat(of: legacy) == .legacyGzip)
        #expect(TaptionGzip.decodeCompatible(
            payload,
            maximumOutputByteCount: payload.count
        ) == payload)
        #expect(TaptionGzip.decodeCompatible(
            legacy,
            maximumOutputByteCount: payload.count
        ) == payload)

        _ = try TaptionGzip.writeVersionedCompressedAtomically(
            payload,
            to: destination,
            maximumInputByteCount: Int64(payload.count)
        )
        let stored = try Data(contentsOf: destination)
        #expect(TaptionGzip.compatibleStorageFormat(of: stored) == .versioned)
        #expect(TaptionGzip.decodeCompatible(
            stored,
            maximumOutputByteCount: payload.count,
            allowsRaw: false
        ) == payload)

        var corrupted = stored
        corrupted[corrupted.index(before: corrupted.endIndex)] ^= 0xff
        #expect(TaptionGzip.decodeCompatible(
            corrupted,
            maximumOutputByteCount: payload.count,
            allowsRaw: false
        ) == nil)
    }

    @Test func migrationJournalPublishesVerifiedVersionAndReportsSavings() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = caches.appendingPathComponent("legacy-waveform.json")
        let payload = Data(repeating: 0x31, count: 256 * 1_024)
        try FileManager.default.createDirectory(
            at: caches,
            withIntermediateDirectories: true
        )
        try payload.write(to: source)
        let candidate = TaptionTemporaryStorageMigrationCandidate(
            owner: .waveform,
            url: source,
            maximumExpandedByteCount: payload.count
        )

        let report = await Task.detached {
            await TaptionManagedCacheWorkspace.migrateTemporaryStorageIfIdle(
                isIdle: { true },
                cachesDirectoryURL: caches,
                candidates: [candidate],
                availableCapacity: { _ in Int64.max }
            )
        }.value

        let stored = try Data(contentsOf: source)
        #expect(report.completedCount == 1)
        #expect(report.deferredCount == 0)
        #expect(report.failedCount == 0)
        #expect(TaptionGzip.compatibleStorageFormat(of: stored) == .versioned)
        #expect(TaptionGzip.decodeCompatible(
            stored,
            maximumOutputByteCount: payload.count,
            allowsRaw: false
        ) == payload)
        #expect(stored.count < payload.count)
        #expect(FileManager.default.fileExists(
            atPath: TaptionManagedCacheWorkspace.storageSchemaMarkerURL(
                cachesDirectoryURL: caches
            ).path
        ))
    }

    @Test func migrationDefersActiveAndLowSpaceFilesWithoutChangingOriginal() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = caches.appendingPathComponent("legacy.json")
        let payload = Data(repeating: 0x58, count: 64 * 1_024)
        try FileManager.default.createDirectory(
            at: caches,
            withIntermediateDirectories: true
        )
        try payload.write(to: source)
        let candidate = TaptionTemporaryStorageMigrationCandidate(
            owner: .uiLanguage,
            url: source,
            maximumExpandedByteCount: payload.count
        )

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(source)
        let activeReport = await Task.detached {
            await TaptionManagedCacheWorkspace.migrateTemporaryStorageIfIdle(
                isIdle: { true },
                cachesDirectoryURL: caches,
                candidates: [candidate],
                availableCapacity: { _ in Int64.max }
            )
        }.value
        TaptionManagedCacheTransactionCoordinator.endActiveStorage(source)
        #expect(activeReport.entries.first?.state == .deferredActive)
        #expect(try Data(contentsOf: source) == payload)

        let lowSpaceReport = await Task.detached {
            await TaptionManagedCacheWorkspace.migrateTemporaryStorageIfIdle(
                isIdle: { true },
                cachesDirectoryURL: caches,
                candidates: [candidate],
                availableCapacity: { _ in 0 }
            )
        }.value
        #expect(lowSpaceReport.entries.first?.state == .deferredLowSpace)
        #expect(try Data(contentsOf: source) == payload)
    }

    @Test func cancelledVerifiedMigrationPreservesOriginalAndResumes() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let caches = root.appendingPathComponent("Caches", isDirectory: true)
        let source = caches.appendingPathComponent("legacy-help.json")
        let payload = Data(repeating: 0x61, count: 96 * 1_024)
        try FileManager.default.createDirectory(
            at: caches,
            withIntermediateDirectories: true
        )
        try payload.write(to: source)
        let candidate = TaptionTemporaryStorageMigrationCandidate(
            owner: .helpTranslation,
            url: source,
            maximumExpandedByteCount: payload.count
        )

        let cancelled = await Task.detached {
            await TaptionManagedCacheWorkspace.migrateTemporaryStorageIfIdle(
                isIdle: { true },
                cachesDirectoryURL: caches,
                candidates: [candidate],
                availableCapacity: { _ in Int64.max },
                shouldCancel: { $0.state == .verified }
            )
        }.value
        #expect(cancelled.entries.first?.state == .failed)
        #expect(cancelled.entries.first?.lastError == "cancelled")
        #expect(try Data(contentsOf: source) == payload)
        let stagedPath = try #require(cancelled.entries.first?.candidatePath)
        #expect(FileManager.default.fileExists(atPath: stagedPath))

        let resumed = await Task.detached {
            await TaptionManagedCacheWorkspace.migrateTemporaryStorageIfIdle(
                isIdle: { true },
                cachesDirectoryURL: caches,
                candidates: [candidate],
                availableCapacity: { _ in Int64.max }
            )
        }.value
        let stored = try Data(contentsOf: source)
        #expect(resumed.completedCount == 1)
        #expect(TaptionGzip.compatibleStorageFormat(of: stored) == .versioned)
        #expect(TaptionGzip.decodeCompatible(
            stored,
            maximumOutputByteCount: payload.count,
            allowsRaw: false
        ) == payload)
    }
}
