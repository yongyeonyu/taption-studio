import Foundation
import Testing
@testable import Taption

struct SubtitleAutosaveBackupStoreTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("SubtitleAutosaveBackupStoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func metadata(savedAt: Date, trigger: String) -> SubtitleAutosaveBackupMetadata {
        SubtitleAutosaveBackupMetadata(
            savedAt: savedAt,
            trigger: trigger,
            sourceDisplayName: "Autosave fixture",
            subtitleCount: 1,
            changedSegmentCount: 1,
            projectPath: nil,
            subtitlePath: nil,
            videoPath: nil,
            photoLibraryVideoIdentifier: nil,
            subtitleMetadata: nil
        )
    }

    private func environment(playheadFrame: Int) -> SubtitleAutosaveBackupEnvironment {
        SubtitleAutosaveBackupEnvironment(
            playheadFrame: playheadFrame,
            zoomScale: 1,
            editHistory: nil
        )
    }

    @Test func currentPointerPublishesOnlyOneCompleteGeneration() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "generation fixture",
            rawIdentity: "generation-fixture"
        )

        let first = try store.writeBackup(
            for: context,
            metadata: metadata(
                savedAt: Date(timeIntervalSince1970: 1_700_000_000),
                trigger: "first"
            ),
            srtContent: "first subtitle",
            env: environment(playheadFrame: 30)
        )
        let second = try store.writeBackup(
            for: context,
            metadata: metadata(
                savedAt: Date(timeIntervalSince1970: 1_700_000_001),
                trigger: "second"
            ),
            srtContent: "second subtitle",
            env: environment(playheadFrame: 60)
        )

        let restored = try store.backup(for: context)
        let snapshot = try #require(restored)
        #expect(store.fileSet(for: context) == second)
        #expect(snapshot.fileSet == second)
        #expect(snapshot.metadata.trigger == "second")
        #expect(snapshot.srtContent == "second subtitle")
        #expect(snapshot.env?.playheadFrame == 60)
        #expect(!FileManager.default.fileExists(atPath: first.srtURL.path))
    }

    @Test func publishedGenerationRequiresItsEnvironmentFile() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "incomplete fixture",
            rawIdentity: "incomplete-fixture"
        )
        let fileSet = try store.writeBackup(
            for: context,
            metadata: metadata(
                savedAt: Date(timeIntervalSince1970: 1_700_000_000),
                trigger: "complete"
            ),
            srtContent: "subtitle",
            env: environment(playheadFrame: 30)
        )
        try FileManager.default.removeItem(at: fileSet.envURL)

        #expect(try store.backupMetadata(for: context) == nil)
        #expect(try store.backup(for: context) == nil)
    }

    @Test func legacyGenerationIsIgnoredUntilACompressedRecoveryIsRecreated() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "legacy fixture",
            rawIdentity: "legacy-fixture"
        )
        let fileSet = store.fileSet(for: context)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try "new subtitle".write(to: fileSet.srtURL, atomically: true, encoding: .utf8)
        try encoder.encode(
            metadata(
                savedAt: Date(timeIntervalSince1970: 1_700_000_002),
                trigger: "interrupted-new-generation"
            )
        ).write(to: fileSet.metadataURL, options: .atomic)
        try encoder.encode(environment(playheadFrame: 10))
            .write(to: fileSet.envURL, options: .atomic)

        let indistinguishableDate = Date(timeIntervalSince1970: 1_700_000_002)
        for url in [fileSet.srtURL, fileSet.metadataURL, fileSet.envURL] {
            try FileManager.default.setAttributes(
                [.modificationDate: indistinguishableDate],
                ofItemAtPath: url.path
            )
        }

        #expect(try store.backup(for: context) == nil)
        let recreated = try store.writeBackup(
            for: context,
            metadata: metadata(
                savedAt: indistinguishableDate.addingTimeInterval(1),
                trigger: "recreated"
            ),
            srtContent: "recreated subtitle",
            env: environment(playheadFrame: 20)
        )
        #expect(recreated.srtURL.pathExtension == "gz")
        let backup = try store.backup(for: context)
        let restored = try #require(backup)
        #expect(restored.srtContent == "recreated subtitle")
        #expect(restored.env?.playheadFrame == 20)
    }

    @Test func concurrentWritersPublishOneInternallyConsistentGeneration() async throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "concurrent fixture",
            rawIdentity: "concurrent-fixture"
        )

        try await withThrowingTaskGroup(of: Void.self) { group in
            for token in 1...16 {
                group.addTask {
                    _ = try store.writeBackup(
                        for: context,
                        metadata: metadata(
                            savedAt: Date(timeIntervalSince1970: TimeInterval(token)),
                            trigger: "generation-\(token)"
                        ),
                        srtContent: "generation-\(token)",
                        env: environment(playheadFrame: token)
                    )
                }
            }
            try await group.waitForAll()
        }

        let restored = try store.backup(for: context)
        let snapshot = try #require(restored)
        let token = try #require(Int(snapshot.metadata.trigger.split(separator: "-").last ?? ""))
        #expect(snapshot.srtContent == "generation-\(token)")
        #expect(snapshot.env?.playheadFrame == token)
    }
}
