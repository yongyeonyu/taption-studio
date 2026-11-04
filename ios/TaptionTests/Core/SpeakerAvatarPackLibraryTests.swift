import Foundation
import Testing
@testable import Taption

/// FEAT-022 item 2 (`AVTPCK1104`): the `.taptionavatar` contract and the
/// library operations, with legacy image-sheet packs and projects kept intact.
@Suite(.serialized)
struct SpeakerAvatarPackLibraryTests {
    private typealias Sheets = SpeakerAvatarTestSheets

    private struct Fixture {
        let root: URL
        let packStore: SpeakerAvatarPackStore
        let sheetStore: SpeakerAvatarImageSheetStore
        let library: SpeakerAvatarPackLibrary

        func cleanup() { try? FileManager.default.removeItem(at: root) }

        /// A pack the way users make them today: a Talking PNG synced from the
        /// `Avatars/Talking` folder, identity derived from the file name and content.
        func makeImageSheetPack(named name: String, tiles: Set<Int> = Set(1...25)) throws -> SpeakerAvatarPackManifest {
            let png = try Sheets.pngData(try Sheets.squareSheet(side: 1_800, tiles: tiles))
            let url = try Sheets.write(png, named: "\(name).png", in: root.appendingPathComponent("drafts"))
            return try sheetStore.importPack(talkingURL: url, displayName: name)
        }
    }

    private func makeFixture() -> Fixture {
        let root = Sheets.temporaryDirectory(prefix: "avatar-pack-library")
        let packStore = SpeakerAvatarPackStore(baseDirectoryURL: root.appendingPathComponent("packs"))
        let sheetStore = Sheets.makeImageSheetStore(root: root.appendingPathComponent("Avatars"), packStore: packStore)
        return Fixture(
            root: root,
            packStore: packStore,
            sheetStore: sheetStore,
            library: SpeakerAvatarPackLibrary(packStore: packStore, imageSheetStore: sheetStore)
        )
    }

    @Test func exportedFileRoundTripsIntoASecondLibraryWithTheSameCharacterAndVersion() throws {
        let source = makeFixture()
        defer { source.cleanup() }
        let target = makeFixture()
        defer { target.cleanup() }
        let manifest = try source.makeImageSheetPack(named: "Round Trip", tiles: [1, 2, 3])

        let exported = try source.library.export(manifest.character, to: source.root.appendingPathComponent("export"))
        #expect(exported.lastPathComponent == "Round Trip.taptionavatar")
        #expect(!exported.lastPathComponent.lowercased().contains("taption."), "no codename in the visible name")
        let bytes = try Data(contentsOf: exported)
        #expect(bytes.prefix(8) == SpeakerAvatarPackFile.magic)

        let imported = try target.library.importPackFile(at: exported)
        #expect(imported.character == manifest.character)
        #expect(imported.displayName == "Round Trip")
        #expect(imported.talkingTiles == [1, 2, 3])
        #expect(imported.expressionTiles.isEmpty)
        #expect(target.packStore.hasPack(for: manifest.character))
        #expect(SpeakerAvatarImageSheetStore.isImageSheetSource(imported.sourceIdentifier) == false,
                "an imported file is not owned by the Talking folder sync")
        let stored = try Data(contentsOf: try #require(target.packStore.sheetURL(for: manifest.character, kind: .talking)))
        let original = try Data(contentsOf: try #require(source.packStore.sheetURL(for: manifest.character, kind: .talking)))
        #expect(stored == original, "the fingerprinted bytes are carried unchanged")

        // Importing the same file again is a no-op, and the sync never removes it.
        let again = try target.library.importPackFile(at: exported)
        #expect(again == imported)
        let sync = try target.sheetStore.synchronizeUserPacks()
        #expect(sync.removedCharacters.isEmpty)
        #expect(sync.manifests.map(\.character).contains(manifest.character))
    }

    @Test func untrustedPackFilesAreRejectedStrictly() throws {
        let fixture = makeFixture()
        defer { fixture.cleanup() }
        let manifest = try fixture.makeImageSheetPack(named: "Strict")
        let exported = try fixture.library.export(manifest.character, to: fixture.root.appendingPathComponent("export"))
        let good = try Data(contentsOf: exported)

        func expectFailure(_ data: Data, _ check: (SpeakerAvatarPackFileError) -> Bool, _ label: String) {
            do {
                _ = try fixture.library.importPackFile(data: data)
                Issue.record("\(label): accepted")
            } catch SpeakerAvatarPackLibraryError.file(let error) {
                #expect(check(error), "\(label): \(error)")
            } catch {
                Issue.record("\(label): unexpected \(error)")
            }
        }

        expectFailure(Data("not a pack".utf8), { $0 == .notAnAvatarPackFile }, "garbage")
        expectFailure(good.prefix(good.count - 100), { $0 == .corruptHeader || $0 == .truncated }, "truncated")
        expectFailure(good + Data([0]), { $0 == .corruptHeader }, "trailing bytes")
        var flipped = good
        flipped[flipped.count - 10] ^= 0xFF
        expectFailure(flipped, { $0 == .sheetHashMismatch(.expression) }, "flipped sheet byte")
        var version = good
        version[8] = 9
        expectFailure(version, { $0 == .unsupportedFormatVersion(9) }, "newer version")
        var hugeHeader = good
        hugeHeader.replaceSubrange(12..<16, with: [0xFF, 0xFF, 0xFF, 0x7F])
        expectFailure(hugeHeader, { $0 == .corruptHeader }, "oversized header length")
        var oversized = good
        oversized.append(Data(count: SpeakerAvatarPackFile.maximumFileByteCount))
        expectFailure(oversized, { if case .fileTooLarge = $0 { return true } else { return false } }, "oversized file")

        // A manifest whose character names a path, or whose version is not the
        // content fingerprint, is refused even with valid sheets.
        let talking = try Data(contentsOf: try #require(fixture.packStore.sheetURL(for: manifest.character, kind: .talking)))
        let expression = try Data(contentsOf: try #require(fixture.packStore.sheetURL(for: manifest.character, kind: .expression)))
        let traversal = SpeakerAvatarPackManifest(
            character: SpeakerAvatarCharacterReference(characterID: "../../escape", versionID: manifest.character.versionID, isImported: true),
            displayName: "Escape", category: .character, talkingTiles: manifest.talkingTiles, expressionTiles: manifest.expressionTiles
        )
        expectFailure(
            try SpeakerAvatarPackFile.encode(manifest: traversal, talkingPNG: talking, expressionPNG: expression),
            { $0 == .invalidManifest }, "path in character id"
        )
        let wrongVersion = SpeakerAvatarPackManifest(
            character: SpeakerAvatarCharacterReference(characterID: "avatar-pack-x", versionID: "0000000000000000", isImported: true),
            displayName: "Wrong", category: .character, talkingTiles: manifest.talkingTiles, expressionTiles: manifest.expressionTiles
        )
        expectFailure(
            try SpeakerAvatarPackFile.encode(manifest: wrongVersion, talkingPNG: talking, expressionPNG: expression),
            { $0 == .invalidManifest }, "version is not the fingerprint"
        )
        let wrongTiles = SpeakerAvatarPackManifest(
            character: manifest.character, displayName: "Tiles", category: .character, talkingTiles: [1], expressionTiles: []
        )
        expectFailure(
            try SpeakerAvatarPackFile.encode(manifest: wrongTiles, talkingPNG: talking, expressionPNG: expression),
            { $0 == .invalidManifest }, "tile list differs from the sheets"
        )
        let smallSheet = try Sheets.pngData(try Sheets.squareSheet(side: 500, tiles: [1]))
        let fingerprint = SpeakerAvatarImageSheetStore.fingerprint(talkingData: smallSheet, expressionData: expression)
        let badSheet = SpeakerAvatarPackManifest(
            character: SpeakerAvatarCharacterReference(characterID: "avatar-pack-small", versionID: fingerprint, isImported: true),
            displayName: "Small", category: .character, talkingTiles: [1], expressionTiles: []
        )
        expectFailure(
            try SpeakerAvatarPackFile.encode(manifest: badSheet, talkingPNG: smallSheet, expressionPNG: expression),
            { if case .validation(.invalidDimensions(.talking, width: 500, height: 500)) = $0 { return true } else { return false } },
            "non-strict sheet inside a pack file"
        )
        #expect(fixture.packStore.importedManifests().map(\.character) == [manifest.character], "nothing was installed")

        // The URL path refuses directories and missing files without reading them.
        #expect(throws: SpeakerAvatarPackLibraryError.file(.notAnAvatarPackFile)) {
            try fixture.library.importPackFile(at: fixture.root)
        }
    }

    @Test func renameKeepsTheCharacterAndDuplicateCreatesANewCharacterWithTheSameVersion() throws {
        let fixture = makeFixture()
        defer { fixture.cleanup() }
        let manifest = try fixture.makeImageSheetPack(named: "Original")

        let renamed = try fixture.library.rename(manifest.character, to: "  Better Name  ")
        #expect(renamed.character == manifest.character)
        #expect(renamed.displayName == "Better Name")
        #expect(renamed.sourceIdentifier == manifest.sourceIdentifier)
        #expect(fixture.packStore.manifest(for: manifest.character)?.displayName == "Better Name")
        #expect(throws: SpeakerAvatarPackLibraryError.emptyName) { try fixture.library.rename(manifest.character, to: "  ") }
        // The sync sees unchanged content and leaves the new name alone.
        let sync = try fixture.sheetStore.synchronizeUserPacks()
        #expect(sync.manifests.first { $0.character == manifest.character }?.displayName == "Better Name")

        let copy = try fixture.library.duplicate(manifest.character, displayName: "Copy")
        #expect(copy.character != manifest.character)
        #expect(copy.character.characterID.hasPrefix("avatar-pack-"))
        #expect(copy.character.versionID == manifest.character.versionID, "same content, same immutable version")
        #expect(copy.sourceIdentifier?.hasPrefix(SpeakerAvatarPackLibrary.sourceIdentifierPrefix) == true)
        #expect(copy.talkingTiles == manifest.talkingTiles)
        #expect(fixture.packStore.hasPack(for: copy.character))
        #expect(Set(fixture.packStore.importedManifests().map(\.character)) == [manifest.character, copy.character])
        let afterSync = try fixture.sheetStore.synchronizeUserPacks()
        #expect(afterSync.removedCharacters.isEmpty, "the sync does not own the copy")
        #expect(throws: SpeakerAvatarPackLibraryError.packNotFound) {
            try fixture.library.rename(SpeakerAvatarCharacterReference(characterID: "nope", versionID: "1", isImported: true), to: "x")
        }
    }

    @Test func deletingALibraryPackRemovesItsUserSheetAndNeverBreaksAProjectThatEmbedsIt() throws {
        let fixture = makeFixture()
        defer { fixture.cleanup() }
        let manifest = try fixture.makeImageSheetPack(named: "Embedded")
        let publicTalking = fixture.sheetStore.talkingDirectoryURL.appendingPathComponent("Embedded.png")
        #expect(FileManager.default.fileExists(atPath: publicTalking.path))

        // A project saves its own copy of the pack.
        var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
        configuration.updateBehavior(for: 0) {
            $0.character = manifest.character
            $0.mode = .automatic
        }
        let projectURL = fixture.root.appendingPathComponent("Embedding.finalier", isDirectory: true)
        defer { FinalierProjectPaths.removeState(for: projectURL) }
        try SpeakerAvatarProjectAssetStore.save(configuration: configuration, projectURL: projectURL, packStore: fixture.packStore)

        try fixture.library.delete(manifest.character)
        #expect(!fixture.packStore.hasPack(for: manifest.character))
        #expect(!FileManager.default.fileExists(atPath: publicTalking.path), "the Talking PNG is gone with the pack")
        let sync = try fixture.sheetStore.synchronizeUserPacks()
        #expect(!sync.manifests.map(\.character).contains(manifest.character), "the sync cannot bring it back")
        #expect(throws: SpeakerAvatarPackLibraryError.packNotFound) { try fixture.library.delete(manifest.character) }

        // Opening the project restores the exact version into the library.
        let restored = SpeakerAvatarProjectAssetStore.restore(
            configuration: configuration, projectURL: projectURL, packStore: fixture.packStore
        )
        #expect(restored.missingCharacters.isEmpty)
        #expect(restored.configuration == configuration.normalized)
        #expect(fixture.packStore.hasPack(for: manifest.character))
        #expect(fixture.packStore.manifest(for: manifest.character)?.character.versionID == manifest.character.versionID)
    }

    /// Migration coverage: a pack made before the library existed (synced from
    /// `Avatars/Talking`) is listed, exportable and keeps its identity; a
    /// project referencing it resolves unchanged after the new operations ran.
    @Test func legacyImageSheetPacksKeepTheirIdentityThroughTheNewLibraryOperations() throws {
        let fixture = makeFixture()
        defer { fixture.cleanup() }
        let png = try Sheets.pngData(try Sheets.squareSheet(side: 1_800, tiles: Set(1...25)))
        try FileManager.default.createDirectory(at: fixture.sheetStore.talkingDirectoryURL, withIntermediateDirectories: true)
        try png.write(to: fixture.sheetStore.talkingDirectoryURL.appendingPathComponent("Legacy Cat.png"))
        let synced = try fixture.sheetStore.synchronizeUserPacks()
        let legacy = try #require(synced.manifests.first { $0.displayName == "Legacy Cat" })
        #expect(legacy.schemaVersion == 1)
        #expect(SpeakerAvatarImageSheetStore.isImageSheetSource(legacy.sourceIdentifier))

        var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
        configuration.updateBehavior(for: 1) { $0.character = legacy.character }

        _ = try fixture.library.rename(legacy.character, to: "Legacy Cat Renamed")
        let copy = try fixture.library.duplicate(legacy.character, displayName: "Legacy Copy")
        let exported = try fixture.library.export(legacy.character, to: fixture.root.appendingPathComponent("export"))
        let decoded = try SpeakerAvatarPackFile.decode(Data(contentsOf: exported))
        #expect(decoded.manifest.character == legacy.character)

        let resync = try fixture.sheetStore.synchronizeUserPacks(preserving: [legacy.character])
        #expect(resync.removedCharacters.isEmpty)
        #expect(Set(resync.manifests.map(\.character)) == [legacy.character, copy.character])
        let availability = SpeakerAvatarPackAvailability.repairingMissingPacks(in: configuration, store: fixture.packStore)
        #expect(availability.missingCharacters.isEmpty)
        #expect(availability.configuration.speakerBehaviors[1].character == legacy.character)
        #expect(fixture.packStore.manifest(for: legacy.character)?.capabilities.supportsAutomaticTalking == true)
        #expect(fixture.packStore.manifest(for: legacy.character)?.talkingTiles == Array(1...25))
    }
}
