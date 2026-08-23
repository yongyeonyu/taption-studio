import Foundation
import Testing
@testable import Taption

struct TaptionTemporaryWorkspaceTests {
    @Test func managedCacheBudgetKeepsAggregateAtTwoGiB() {
        let gibibyte: Int64 = 1_024 * 1_024 * 1_024
        #expect(AV1EncodedMediaCache.defaultMaximumByteCount == gibibyte)
        #expect(VideoPreviewProxyCache.defaultMaximumByteCount == gibibyte / 2)
        #expect(NLESeekOptimizedPreviewCache.maximumByteCount == gibibyte / 2)
        #expect(
            TaptionManagedCacheBudgetPolicy.aggregateMaximumByteCount
                == 2 * gibibyte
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

        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ).byteCount == 148)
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
        let remaining = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: true,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        )
        #expect(remaining == .empty)
        #expect(FileManager.default.fileExists(atPath: e5rt.path))
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents,
            temporaryDirectoryURL: temporary
        ).byteCount == 17)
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

        #expect(removed == TaptionTemporaryWorkspaceUsage(byteCount: 13, fileCount: 1))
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

    @Test func compressionPolicyDoesNotNestNativeContainersOrGzipLogs() {
        #expect(TaptionTemporaryArtifactCompressionPolicy.forURL(
            URL(fileURLWithPath: "/tmp/payload.json")
        ) == .gzip)
        #expect(TaptionTemporaryArtifactCompressionPolicy.forURL(
            URL(fileURLWithPath: "/tmp/video.mp4")
        ) == .alreadyCompressed)
        #expect(TaptionTemporaryArtifactCompressionPolicy.forURL(
            URL(fileURLWithPath: "/tmp/diagnostics.jsonl.gz")
        ) == .alreadyCompressed)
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

    @Test func legacyResetIsOneTimeAndPreservesCanonicalFiles() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let encoded = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let canonical = caches.appendingPathComponent("canonical.taptionproj")
        try FileManager.default.createDirectory(at: encoded, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 9).write(to: encoded.appendingPathComponent("old.bin"))
        try Data(repeating: 2, count: 11).write(to: canonical)

        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches
        ))
        #expect(!FileManager.default.fileExists(atPath: encoded.path))
        #expect(FileManager.default.fileExists(atPath: canonical.path))
        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches
        ))
    }

    @Test func activeLegacyResetDefersMarkerUntilTheNextIdlePass() throws {
        let caches = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: caches) }
        let encoded = TaptionManagedCacheWorkspace.encodedMediaCacheDirectory(
            cachesDirectoryURL: caches
        )
        let active = encoded.appendingPathComponent("active.bin")
        try FileManager.default.createDirectory(at: encoded, withIntermediateDirectories: true)
        try Data(repeating: 1, count: 3).write(to: active)
        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(active)
        #expect(!(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches
        )))
        #expect(FileManager.default.fileExists(atPath: active.path))
        TaptionManagedCacheTransactionCoordinator.endActiveStorage(active)
        #expect(try TaptionManagedCacheWorkspace.resetLegacyStorageIfNeeded(
            cachesDirectoryURL: caches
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
            maximumByteCount: 13
        )
        #expect(removed.byteCount == 13)
        #expect(!FileManager.default.fileExists(atPath: oldest.path))
        #expect(FileManager.default.fileExists(atPath: newest.path))
    }
}
