import Foundation
import Testing
@testable import Taption

struct TaptionTemporaryWorkspaceTests {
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
            documentsDirectoryURL: documents
        ).byteCount == 148)
        let betaOnly = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: false,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        )
        #expect(betaOnly.byteCount == 131)
        #expect(!FileManager.default.fileExists(atPath: encoded.path))
        #expect(!FileManager.default.fileExists(atPath: proxy.path))
        #expect(FileManager.default.fileExists(atPath: e5rt.path))
        let remaining = try TaptionManagedCacheWorkspace.clear(
            includesE5RT: true,
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        )
        #expect(remaining.byteCount == 17)
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        ) == .empty)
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
            documentsDirectoryURL: documents
        )

        #expect(removed.byteCount == 42)
        #expect(FileManager.default.fileExists(atPath: activeOutput.path))
        #expect(!FileManager.default.fileExists(atPath: staleEntry.path))
        #expect(FileManager.default.fileExists(atPath: activeProxy.path))
        #expect(!FileManager.default.fileExists(atPath: staleProxyEntry.path))
        #expect(TaptionManagedCacheWorkspace.usage(
            cachesDirectoryURL: caches,
            documentsDirectoryURL: documents
        ).byteCount == 22)
    }
}
