import Foundation
import TaptionCoreEngine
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

    private func environment(
        playheadFrame: Int,
        timelineFillerState: TaptionTimelineFillerState = .empty
    ) -> SubtitleAutosaveBackupEnvironment {
        SubtitleAutosaveBackupEnvironment(
            playheadFrame: playheadFrame,
            zoomScale: 1,
            editHistory: nil,
            timelineFillerState: timelineFillerState
        )
    }

    private func trailingFillerState() -> TaptionTimelineFillerState {
        TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 120,
                endFrame: 135,
                fps: 30,
                canvasWidth: 1920,
                canvasHeight: 1080
            )
        ])
    }

    @Test func backupIdentityRoundTripsAndRestoresOnlyOverItsOwnHead() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "identity fixture",
            rawIdentity: "identity-fixture"
        )
        let projectID = UUID()
        let parentGenerationID = UUID()
        var written = metadata(savedAt: Date(timeIntervalSince1970: 1_900_000_000), trigger: "background")
        written.projectID = projectID
        written.parentGenerationID = parentGenerationID
        _ = try store.writeBackup(
            for: context,
            metadata: written,
            srtContent: "",
            env: environment(playheadFrame: 3)
        )

        let restored = try #require(try store.backup(for: context)).metadata

        #expect(restored.projectID == projectID)
        #expect(restored.parentGenerationID == parentGenerationID)
        #expect(restored.isRestorable(overProjectID: projectID, headGenerationID: parentGenerationID))
        // A later save moved the head: the copy is stale.
        #expect(!restored.isRestorable(overProjectID: projectID, headGenerationID: UUID()))
        // Another project now lives at the same path.
        #expect(!restored.isRestorable(overProjectID: UUID(), headGenerationID: parentGenerationID))
    }

    @Test func backupWrittenBeforeIdentityExistedDecodesAndIsNeverRestorable() throws {
        let legacyJSON = """
        {
          "changedSegmentCount" : 1,
          "savedAt" : "2030-03-17T17:46:40Z",
          "sourceDisplayName" : "Legacy fixture",
          "subtitleCount" : 1,
          "trigger" : "background"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let legacy = try decoder.decode(
            SubtitleAutosaveBackupMetadata.self,
            from: Data(legacyJSON.utf8)
        )

        #expect(legacy.projectID == nil)
        #expect(legacy.parentGenerationID == nil)
        #expect(!legacy.isRestorable(overProjectID: UUID(), headGenerationID: UUID()))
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

    @Test func timelineFillerRoundTripsAndLegacyEnvironmentDefaultsToEmpty() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "filler fixture",
            rawIdentity: "filler-fixture"
        )
        let filler = trailingFillerState()

        _ = try store.writeBackup(
            for: context,
            metadata: metadata(savedAt: Date(), trigger: "filler"),
            srtContent: "subtitle",
            env: environment(playheadFrame: 130, timelineFillerState: filler)
        )

        #expect(try store.backup(for: context)?.env?.timelineFillerState == filler)

        let encoded = try JSONEncoder().encode(
            environment(playheadFrame: 30, timelineFillerState: filler)
        )
        let jsonObject = try JSONSerialization.jsonObject(with: encoded)
        var legacyObject = try #require(jsonObject as? [String: Any])
        legacyObject.removeValue(forKey: "timelineFillerState")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacy = try JSONDecoder().decode(
            SubtitleAutosaveBackupEnvironment.self,
            from: legacyData
        )
        #expect(legacy.timelineFillerState == .empty)
    }

    /// TYPFX1212: the typing-effect state round-trips, and a copy written
    /// before the field existed decodes with no typing state at all.
    @Test func typingEffectRoundTripsAndLegacyEnvironmentHasNone() throws {
        let typed = SubtitleTypingEffectSettings(lineIDs: [UUID(), UUID()], speed: 2)
        let env = SubtitleAutosaveBackupEnvironment(
            playheadFrame: 12, zoomScale: 1, editHistory: nil, subtitleTypingEffect: typed
        )
        let encoded = try JSONEncoder().encode(env)
        #expect(try JSONDecoder().decode(SubtitleAutosaveBackupEnvironment.self, from: encoded)
            .subtitleTypingEffect == typed)

        var legacyObject = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacyObject.removeValue(forKey: "subtitleTypingEffect")
        let legacy = try JSONDecoder().decode(
            SubtitleAutosaveBackupEnvironment.self,
            from: try JSONSerialization.data(withJSONObject: legacyObject)
        )
        #expect(legacy.subtitleTypingEffect == nil)
    }

    @Test func transitionDetailsRoundTripAndLegacyEnvironmentDefaultsToEmpty() throws {
        let transition = NLEClipTransition(
            leftClipID: "left",
            rightClipID: "right",
            kind: .push,
            audioMode: .equalPower,
            durationFrames: 10
        )
        let direction = try #require(
            NLETransitionEffectParameter(key: "direction", value: "left")
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 8,
            parameters: [direction]
        )
        let environment = SubtitleAutosaveBackupEnvironment(
            playheadFrame: 20,
            zoomScale: 1,
            editHistory: nil,
            nleClipTransitions: [transition],
            nleClipTransitionDetails: [details]
        )
        let encoded = try JSONEncoder().encode(environment)
        let decoded = try JSONDecoder().decode(
            SubtitleAutosaveBackupEnvironment.self,
            from: encoded
        )
        #expect(decoded.nleClipTransitionDetails == [details])

        var legacyObject = try #require(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        legacyObject.removeValue(forKey: "nleClipTransitionDetails")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacy = try JSONDecoder().decode(
            SubtitleAutosaveBackupEnvironment.self,
            from: legacyData
        )
        #expect(legacy.nleClipTransitionDetails.isEmpty)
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

    @Test func legacyGenerationIsReadAndAtomicallyMigratedToCompressedRecovery() throws {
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

        let backup = try store.backup(for: context)
        let restored = try #require(backup)
        #expect(restored.metadata.trigger == "interrupted-new-generation")
        #expect(restored.srtContent == "new subtitle")
        #expect(restored.env?.playheadFrame == 10)
        #expect(restored.fileSet.srtURL.pathExtension == "gz")
        #expect(!FileManager.default.fileExists(atPath: fileSet.srtURL.path))
        #expect(!FileManager.default.fileExists(atPath: fileSet.metadataURL.path))
        #expect(!FileManager.default.fileExists(atPath: fileSet.envURL.path))
        #expect(try store.backupMetadata(for: context)?.trigger
            == "interrupted-new-generation")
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

    @Test func invalidUTF8LegacySubtitleIsNotMigratedOrDeleted() throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directoryURL)
        let context = SubtitleAutosaveBackupContext(
            displayStem: "invalid utf8 fixture",
            rawIdentity: "invalid-utf8-fixture"
        )
        let fileSet = store.fileSet(for: context)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try Data([0xff, 0xfe]).write(to: fileSet.srtURL)
        try encoder.encode(metadata(savedAt: Date(), trigger: "invalid-utf8"))
            .write(to: fileSet.metadataURL)
        try encoder.encode(environment(playheadFrame: 10))
            .write(to: fileSet.envURL)

        #expect(try store.backup(for: context) == nil)
        #expect(FileManager.default.fileExists(atPath: fileSet.srtURL.path))
        #expect(FileManager.default.fileExists(atPath: fileSet.metadataURL.path))
        #expect(FileManager.default.fileExists(atPath: fileSet.envURL.path))
    }
}
