import CoreGraphics
import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

/// FEAT-022 item 3 (`AVTPCK1104`): the `AvatarCharacters` working-set commit is
/// one journaled transaction. A simulated crash after every step leaves a state
/// that `recoverInterruptedCommits` converges, and the project's avatars are
/// never lost because the package generation stays the only truth.
@Suite(.serialized)
struct SpeakerAvatarProjectAssetTransactionTests {
    private typealias Sheets = SpeakerAvatarTestSheets
    typealias Store = SpeakerAvatarProjectAssetStore
    private static let rate = 30.0

    private struct Fixture {
        let root: URL
        let packStore: SpeakerAvatarPackStore
        let projectURL: URL
        let first: SpeakerAvatarPackManifest
        let second: SpeakerAvatarPackManifest

        var workingDirectory: URL { FinalierProjectPaths.workingDirectory(for: projectURL) }
        var liveDirectory: URL { Store.directoryURL(projectURL: projectURL) }

        func configuration(_ manifest: SpeakerAvatarPackManifest) -> SpeakerAvatarProjectConfiguration {
            var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
            configuration.updateBehavior(for: 0) {
                $0.character = manifest.character
                $0.mode = .automatic
            }
            return configuration
        }

        func liveCharacters() -> Set<String> {
            let fileManager = FileManager.default
            guard let characters = try? fileManager.contentsOfDirectory(atPath: liveDirectory.path) else { return [] }
            return Set(characters.filter { !$0.hasPrefix(".") })
        }

        /// Hidden staging, parked and journal entries left in the working directory.
        func transactionLeftovers() -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: workingDirectory.path)) ?? [])
                .filter { $0.hasPrefix(".AvatarCharacters") }
                .sorted()
        }

        func cleanup() {
            Store.commitInterruption = nil
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
    }

    private func makeFixture() throws -> Fixture {
        let root = Sheets.temporaryDirectory(prefix: "avatar-transaction")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let packStore = SpeakerAvatarPackStore(baseDirectoryURL: root.appendingPathComponent("packs"))
        let first = try packStore.importPack(
            talkingURL: Sheets.builtInSheetURL(.talking),
            expressionURL: Sheets.builtInSheetURL(.expression),
            displayName: "First", category: .character
        )
        let second = try packStore.importPack(
            talkingURL: Sheets.builtInSheetURL(.talking, descriptor: SpeakerAvatarBuiltInPacks.ownerCat),
            expressionURL: Sheets.builtInSheetURL(.expression, descriptor: SpeakerAvatarBuiltInPacks.ownerCat),
            displayName: "Second", category: .animal
        )
        return Fixture(
            root: root,
            packStore: packStore,
            projectURL: root.appendingPathComponent("Transaction.finalier", isDirectory: true),
            first: first,
            second: second
        )
    }

    @Test(arguments: Store.CommitStep.allCases)
    func aCrashAfterEveryCommitStepIsRecoveredToTheNewAvatarsWithoutLeftovers(step: Store.CommitStep) throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        // A previous save left the first pack as the live working copy.
        try Store.save(configuration: fixture.configuration(fixture.first), projectURL: fixture.projectURL, packStore: fixture.packStore)
        #expect(fixture.liveCharacters() == [fixture.first.character.characterID])

        let staged = try Store.stage(configuration: fixture.configuration(fixture.second), projectURL: fixture.projectURL, packStore: fixture.packStore)
        Store.commitInterruption = { $0 == step }
        #expect(throws: Store.TransactionError.interruptedForTest(step)) {
            try Store.commit(staged)
        }
        Store.commitInterruption = nil

        // The interrupted state is one of the four journaled states: the journal
        // exists, and the live directory holds either the old or the new pack
        // (never a partial mix, never nothing when the parked copy is gone).
        let leftovers = fixture.transactionLeftovers()
        #expect(leftovers.contains { $0.hasPrefix(".AvatarCharacters.commit-") }, "journal survives the crash: \(leftovers)")
        let liveBefore = fixture.liveCharacters()
        let parkedExists = leftovers.contains { $0.hasPrefix(".AvatarCharacters.old-") }
        #expect(
            liveBefore == [fixture.first.character.characterID]
                || liveBefore == [fixture.second.character.characterID]
                || (liveBefore.isEmpty && parkedExists),
            "step \(step): live \(liveBefore), leftovers \(leftovers)"
        )

        // Recovery (what the next stage or restore runs first) finishes the commit.
        let report = Store.recoverInterruptedCommits(projectURL: fixture.projectURL)
        #expect(report.completedCommits == 1, "step \(step): \(report)")
        #expect(fixture.liveCharacters() == [fixture.second.character.characterID], "step \(step)")
        #expect(fixture.transactionLeftovers().isEmpty, "step \(step): \(fixture.transactionLeftovers())")
        let manifestURL = fixture.liveDirectory
            .appendingPathComponent(fixture.second.character.characterID)
            .appendingPathComponent(fixture.second.character.versionID)
            .appendingPathComponent("manifest.json")
        #expect(FileManager.default.fileExists(atPath: manifestURL.path))

        // Recovery is idempotent, and a fresh library restores the pack from the project copy.
        #expect(Store.recoverInterruptedCommits(projectURL: fixture.projectURL) == Store.RecoveryReport())
        let emptyLibrary = SpeakerAvatarPackStore(baseDirectoryURL: fixture.root.appendingPathComponent("empty-\(step.rawValue)"))
        let restored = Store.restore(configuration: fixture.configuration(fixture.second), projectURL: fixture.projectURL, packStore: emptyLibrary)
        #expect(restored.missingCharacters.isEmpty, "step \(step)")
        #expect(emptyLibrary.hasPack(for: fixture.second.character))
    }

    @Test func orphanStagingIsRemovedButAnInFlightStageAndAnUnjournaledParkedCopySurvive() throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let fileManager = FileManager.default
        try Store.save(configuration: fixture.configuration(fixture.first), projectURL: fixture.projectURL, packStore: fixture.packStore)

        // A stage this process holds (a save in flight) is never removed.
        let inFlight = try Store.stage(configuration: fixture.configuration(fixture.second), projectURL: fixture.projectURL, packStore: fixture.packStore)
        // An orphan from a crashed earlier process (nobody holds it, no journal).
        let orphan = fixture.workingDirectory.appendingPathComponent(".AvatarCharacters-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: orphan, withIntermediateDirectories: true)
        try Data("stale".utf8).write(to: orphan.appendingPathComponent("stale.bin"))
        // An unreadable journal is dropped; the directories it might have named are then plain orphans.
        let badJournal = fixture.workingDirectory.appendingPathComponent(".AvatarCharacters.commit-\(UUID().uuidString).json")
        try Data("{not json".utf8).write(to: badJournal)

        let report = Store.recoverInterruptedCommits(projectURL: fixture.projectURL)
        #expect(report.removedOrphans == 1)
        #expect(report.completedCommits == 0)
        #expect(!fileManager.fileExists(atPath: orphan.path))
        #expect(!fileManager.fileExists(atPath: badJournal.path))
        #expect(fileManager.fileExists(atPath: inFlight.temporaryDirectoryURL.path), "the in-flight stage survives recovery")
        #expect(fixture.liveCharacters() == [fixture.first.character.characterID])

        // The in-flight save then commits normally.
        try Store.commit(inFlight)
        #expect(fixture.liveCharacters() == [fixture.second.character.characterID])
        #expect(fixture.transactionLeftovers().isEmpty)

        // A parked copy with no live directory and no journal (a crash of an
        // older build between park and install) is restored as the working copy.
        let parked = fixture.workingDirectory.appendingPathComponent(".AvatarCharacters.old-\(UUID().uuidString)", isDirectory: true)
        try fileManager.moveItem(at: fixture.liveDirectory, to: parked)
        let restoredReport = Store.recoverInterruptedCommits(projectURL: fixture.projectURL)
        #expect(restoredReport.restoredPrevious == 1)
        #expect(fixture.liveCharacters() == [fixture.second.character.characterID])
        #expect(fixture.transactionLeftovers().isEmpty)

        // A synchronous failure before the journal exists discards the stage and
        // leaves the live directory untouched.
        let missing = Store.StagedSave(
            temporaryDirectoryURL: fixture.workingDirectory.appendingPathComponent(".AvatarCharacters-missing", isDirectory: true),
            destinationDirectoryURL: fixture.liveDirectory,
            files: []
        )
        #expect(throws: SpeakerAvatarPackValidationError.failedToWritePack) { try Store.commit(missing) }
        #expect(fixture.liveCharacters() == [fixture.second.character.characterID])
        #expect(fixture.transactionLeftovers().isEmpty)
    }

    /// End to end through the real save: the generation is committed, the
    /// working-set commit is interrupted at each step, and opening the project
    /// still yields the new pack because the package blobs carry it.
    @Test(arguments: Store.CommitStep.allCases)
    func aCrashDuringTheWorkingSetCommitNeverLosesTheProjectAvatars(step: Store.CommitStep) throws {
        let fixture = try makeFixture()
        defer { fixture.cleanup() }
        let fileManager = FileManager.default
        let source = fixture.root.appendingPathComponent("source.mov")
        try Data((0..<4096).map { UInt8($0 % 251) }).write(to: source)

        func snapshot(_ manifest: SpeakerAvatarPackManifest, staged: Store.StagedSave?) -> TaptionFinalierSaveSnapshot {
            var style = SubtitleStyleSettings()
            style.speakerAvatarProjectConfiguration = fixture.configuration(manifest)
            let clip = AISSProjectMappedClip(
                id: "clip-a", order: 0, kind: .video, sourceURL: source, displayName: "clip-a",
                timelineStartFrame: 0, timelineEndFrame: 100,
                timelineStart: 0, timelineEnd: FrameClockSync.time(for: 100, fps: Self.rate),
                sourceFrameCount: 100, sourceDuration: FrameClockSync.time(for: 100, fps: Self.rate),
                sourceStartFrame: 0, sourceEndFrame: 100, sourceMediaFrameCount: 1_200, fps: Self.rate,
                sourceSize: CGSize(width: 1920, height: 1080), sourceInstanceID: "instance-A"
            )
            return TaptionFinalierSaveSnapshot(
                destinationURL: fixture.projectURL,
                subtitles: [
                    SubtitleSegment(
                        id: UUID(), index: 1, start: 0.5, end: 1.5, text: "avatar", speaker: "00",
                        speakerLineAssignments: ["00"]
                    )
                ],
                clips: [clip], fps: Self.rate, totalFrames: 100,
                environment: TaptionEditEnvironment(
                    editor: TaptionEditEnvironment.EditorState(lastPlayheadFrame: 0),
                    media: TaptionEditEnvironment.MediaIdentity(mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil)
                ),
                styleSettings: style,
                stagedSpeakerAvatarAssets: staged
            )
        }

        // Generation 1 embeds the first pack.
        let firstStage = try Store.stage(configuration: fixture.configuration(fixture.first), projectURL: fixture.projectURL, packStore: fixture.packStore)
        _ = try FinalierProjectStore.publish(snapshot: snapshot(fixture.first, staged: firstStage))
        #expect(fixture.liveCharacters() == [fixture.first.character.characterID])

        // Generation 2 embeds the second pack; the working-set commit is interrupted.
        let secondStage = try Store.stage(configuration: fixture.configuration(fixture.second), projectURL: fixture.projectURL, packStore: fixture.packStore)
        Store.commitInterruption = { $0 == step }
        let outcome = try FinalierProjectStore.publish(snapshot: snapshot(fixture.second, staged: secondStage))
        Store.commitInterruption = nil
        #expect(outcome.generation.sequence == 2, "the generation itself is committed before the working set")
        #expect(outcome.generation.blobs.contains { $0.role.contains(fixture.second.character.characterID) },
                "the new pack is a blob of generation 2")

        // Opening the project (what the app does after a relaunch) rebuilds the
        // working set from the committed generation, and a fresh library
        // restores the pack from it.
        let opened = try FinalierProjectStore.open(url: fixture.projectURL)
        #expect(opened.generation.sequence == 2)
        #expect(fixture.liveCharacters() == [fixture.second.character.characterID], "step \(step)")
        #expect(fixture.transactionLeftovers().isEmpty, "step \(step): \(fixture.transactionLeftovers())")
        let emptyLibrary = SpeakerAvatarPackStore(baseDirectoryURL: fixture.root.appendingPathComponent("relaunch-\(step.rawValue)"))
        let restored = Store.restore(configuration: fixture.configuration(fixture.second), projectURL: fixture.projectURL, packStore: emptyLibrary)
        #expect(restored.missingCharacters.isEmpty, "step \(step)")
        #expect(emptyLibrary.hasPack(for: fixture.second.character))
        #expect(fileManager.fileExists(atPath: fixture.projectURL.path))
    }
}
