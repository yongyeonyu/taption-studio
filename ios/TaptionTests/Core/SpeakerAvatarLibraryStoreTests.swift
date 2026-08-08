import Foundation
import ImageIO
import Testing
@testable import Taption

struct SpeakerAvatarLibraryStoreTests {
    @Test func verticalSlicePublishesTaptyAndThreeOwnerRequestedFaceOnlyCats() {
        #expect(
            SpeakerAvatarBuiltInPacks.all
                == [
                    SpeakerAvatarBuiltInPacks.tapti,
                    SpeakerAvatarBuiltInPacks.ownerCat,
                    SpeakerAvatarBuiltInPacks.ownerCatOrange,
                    SpeakerAvatarBuiltInPacks.ownerCatBrown
                ]
        )
        #expect(SpeakerAvatarBuiltInPacks.defaultCharacter.characterID == "tapti")
        #expect(SpeakerAvatarBuiltInPacks.defaultCharacter.versionID == "1")
        #expect(SpeakerAvatarBuiltInPacks.tapti.displayName == "Tapty")
        #expect(SpeakerAvatarBuiltInPacks.tapti.category == .character)
        #expect(SpeakerAvatarBuiltInPacks.ownerCat.category == .animal)
        #expect(SpeakerAvatarBuiltInPacks.ownerCat.character.characterID == "owner-cat")
        #expect(SpeakerAvatarBuiltInPacks.ownerCatOrange.category == .animal)
        #expect(
            SpeakerAvatarBuiltInPacks.ownerCatOrange.character.characterID
                == "owner-cat-orange"
        )
        #expect(SpeakerAvatarBuiltInPacks.ownerCatBrown.category == .animal)
        #expect(
            SpeakerAvatarBuiltInPacks.ownerCatBrown.character.characterID
                == "owner-cat-brown"
        )
    }

    @Test func packGeometryContractIsExactlyFiveByFive() {
        #expect(SpeakerAvatarPackManifest.sheetPixelSize == 1_800)
        #expect(SpeakerAvatarPackManifest.gridDimension == 5)
        #expect(SpeakerAvatarPackManifest.tilePixelSize == 360)
        #expect(SpeakerAvatarTileSelection.validTileRange == 1...25)
        #expect(
            SpeakerAvatarPackManifest.gridDimension
                * SpeakerAvatarPackManifest.tilePixelSize
                == SpeakerAvatarPackManifest.sheetPixelSize
        )
    }

    @Test func builtInSheetsPassExactAlphaGridAndSafeAreaValidation() throws {
        for descriptor in SpeakerAvatarBuiltInPacks.all {
            for kind in SpeakerAvatarPackKind.allCases {
                let data = try Data(contentsOf: builtInSheetURL(kind, descriptor: descriptor))
                let validated = try SpeakerAvatarPackValidator.validate(
                    data: data,
                    kind: kind
                )

                #expect(validated.kind == kind)
                #expect(validated.pixelWidth == 1_800)
                #expect(validated.pixelHeight == 1_800)
                let source = try #require(
                    CGImageSourceCreateWithData(validated.pngData as CFData, nil)
                )
                let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                #expect(image.alphaInfo != .none)
                #expect(image.alphaInfo != .noneSkipFirst)
                #expect(image.alphaInfo != .noneSkipLast)
            }
        }
    }

    @Test func legacyBundledSingleAvatarPNGsAreRemoved() throws {
        let directory = builtInAvatarDirectoryURL()
        let filenames = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.lowercased().hasSuffix(".png") }
            .sorted()

        #expect(filenames == [
            "taption_avatar_owner_cat_brown_v1_expression.png",
            "taption_avatar_owner_cat_brown_v1_talking.png",
            "taption_avatar_owner_cat_orange_v1_expression.png",
            "taption_avatar_owner_cat_orange_v1_talking.png",
            "taption_avatar_owner_cat_v1_expression.png",
            "taption_avatar_owner_cat_v1_talking.png",
            "taption_avatar_tapti_v1_expression.png",
            "taption_avatar_tapti_v1_talking.png"
        ])
        #expect(filenames.allSatisfy { !$0.hasPrefix("speaker_avatar_") })
    }

    @Test func deprecatedSingleImageLibraryCleanupDoesNotTouchPackStore() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-legacy-cleanup")
        defer { try? FileManager.default.removeItem(at: root) }
        let legacyDirectory = root.appendingPathComponent("Avatars", isDirectory: true)
        let packDirectory = root.appendingPathComponent("AvatarPacks", isDirectory: true)
        try FileManager.default.createDirectory(
            at: legacyDirectory,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: packDirectory,
            withIntermediateDirectories: true
        )
        try Data("legacy".utf8).write(
            to: legacyDirectory.appendingPathComponent("avatar-old.png")
        )
        try Data("pack".utf8).write(
            to: packDirectory.appendingPathComponent("keep.txt")
        )

        try SpeakerAvatarLibraryStore(baseDirectoryURL: legacyDirectory)
            .removeDeprecatedSingleImageResources()

        #expect(!FileManager.default.fileExists(atPath: legacyDirectory.path))
        #expect(
            FileManager.default.fileExists(
                atPath: packDirectory.appendingPathComponent("keep.txt").path
            )
        )
    }

    @Test func frameAndTransitionTokensRoundTripCharacterVersionAndTiles() throws {
        let character = SpeakerAvatarCharacterReference(
            characterID: "Face-Male-01",
            versionID: "V2",
            isImported: true
        )
        let selection = SpeakerAvatarTileSelection(pack: .expression, tile: 17)
        let frameToken = SpeakerAvatarFrameToken.make(
            character: character,
            selection: selection
        )
        let frame = try #require(SpeakerAvatarFrameToken.parse(frameToken))

        #expect(frame.character == character)
        #expect(frame.selection == selection)

        let outgoing = SpeakerAvatarTileSelection(pack: .talking, tile: 3)
        let transitionToken = SpeakerAvatarTransitionToken.make(
            character: character,
            outgoing: outgoing,
            incoming: selection,
            progress: 0.5
        )
        let transition = try #require(
            SpeakerAvatarTransitionToken.parse(transitionToken)
        )

        #expect(transition.character == character)
        #expect(transition.outgoing == outgoing)
        #expect(transition.incoming == selection)
        #expect(transition.progressStep == 1)
    }

    @Test func twoValidatedSheetsImportAndRasterizeAtRequestedResolution() throws {
        let directory = temporaryDirectory(prefix: "speaker-avatar-pack-import")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SpeakerAvatarPackStore(baseDirectoryURL: directory)
        let manifest = try store.importPack(
            talkingURL: builtInSheetURL(.talking),
            expressionURL: builtInSheetURL(.expression),
            displayName: "Face Pack",
            category: .male
        )

        #expect(manifest.character.isImported)
        #expect(manifest.displayName == "Face Pack")
        #expect(manifest.category == .male)
        #expect(store.hasPack(for: manifest.character))
        #expect(store.importedManifests() == [manifest])

        let tile = try #require(
            SpeakerAvatarPackRasterizer.image(
                character: manifest.character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1),
                store: store,
                targetPixelSize: 144
            )
        )
        #expect(tile.width == 144)
        #expect(tile.height == 144)
    }

    @Test func projectCopyAndRestoreKeepImportedCharacterIdentity() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-project")
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("source", isDirectory: true)
        )
        let restoredStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("restored", isDirectory: true)
        )
        let manifest = try sourceStore.importPack(
            talkingURL: builtInSheetURL(.talking),
            expressionURL: builtInSheetURL(.expression),
            displayName: "Project Face",
            category: .female
        )
        let packagedRoot = root.appendingPathComponent("packaged", isDirectory: true)
        try sourceStore.copyPack(
            for: manifest.character,
            to: packagedRoot
        )
        let packagedDirectory = packagedRoot
            .appendingPathComponent(manifest.character.characterID, isDirectory: true)
            .appendingPathComponent(manifest.character.versionID, isDirectory: true)

        let restored = try restoredStore.installPackFromProject(packagedDirectory)

        #expect(restored == manifest)
        #expect(restoredStore.hasPack(for: manifest.character))
    }

    @Test func projectAssetStorePackagesAndRehydratesReferencedUserPack() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-project-assets")
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("source", isDirectory: true)
        )
        let restoredStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("restored", isDirectory: true)
        )
        let manifest = try sourceStore.importPack(
            talkingURL: builtInSheetURL(.talking),
            expressionURL: builtInSheetURL(.expression),
            displayName: "Packaged Face",
            category: .character
        )
        var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
        configuration.updateBehavior(for: 0) {
            $0.character = manifest.character
            $0.mode = .automatic
        }
        let projectURL = root.appendingPathComponent("Demo.fcpxml")

        try SpeakerAvatarProjectAssetStore.save(
            configuration: configuration,
            projectURL: projectURL,
            packStore: sourceStore
        )
        let result = SpeakerAvatarProjectAssetStore.restore(
            configuration: configuration,
            projectURL: projectURL,
            packStore: restoredStore
        )

        #expect(result.missingCharacters.isEmpty)
        #expect(result.configuration == configuration.normalized)
        #expect(restoredStore.hasPack(for: manifest.character))
    }

    @Test func missingNewPackFallsBackWithoutChangingSeedOrOtherSlots() {
        let missing = SpeakerAvatarCharacterReference(
            characterID: "missing-face-pack",
            versionID: "7",
            isImported: true
        )
        var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
        configuration.updateBehavior(for: 0) { behavior in
            behavior.character = missing
            behavior.mode = .automatic
            behavior.animationSeed = 42
        }
        let originalSecond = configuration.behavior(for: 1)
        let result = SpeakerAvatarPackAvailability.repairingMissingPacks(
            in: configuration,
            store: SpeakerAvatarPackStore(
                baseDirectoryURL: temporaryDirectory(prefix: "speaker-avatar-missing")
            )
        )

        #expect(result.missingCharacters == [missing])
        #expect(
            result.configuration.behavior(for: 0).character
                == SpeakerAvatarBuiltInPacks.defaultCharacter
        )
        #expect(result.configuration.behavior(for: 0).mode == .representative)
        #expect(result.configuration.behavior(for: 0).animationSeed == 42)
        #expect(result.configuration.behavior(for: 1) == originalSecond)
    }

    @Test func replacingPackDirectoryNeverLeavesPartialFiles() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-atomic")
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        let temporary = root.appendingPathComponent("replacement", isDirectory: true)
        try FileManager.default.createDirectory(
            at: destination,
            withIntermediateDirectories: true
        )
        try Data("old".utf8).write(
            to: destination.appendingPathComponent("old.txt")
        )
        try FileManager.default.createDirectory(
            at: temporary,
            withIntermediateDirectories: true
        )
        try Data("new".utf8).write(
            to: temporary.appendingPathComponent("new.txt")
        )

        try SpeakerAvatarAtomicDirectoryInstall.install(
            temporary: temporary,
            destination: destination
        )

        #expect(
            FileManager.default.fileExists(
                atPath: destination.appendingPathComponent("new.txt").path
            )
        )
        #expect(
            !FileManager.default.fileExists(
                atPath: destination.appendingPathComponent("old.txt").path
            )
        )
        #expect(!FileManager.default.fileExists(atPath: temporary.path))
    }

    private func builtInSheetURL(
        _ kind: SpeakerAvatarPackKind,
        descriptor: SpeakerAvatarPackDescriptor = SpeakerAvatarBuiltInPacks.tapti
    ) -> URL {
        let filename = (kind == .talking
            ? descriptor.talkingResourceName
            : descriptor.expressionResourceName) + ".png"
        return builtInAvatarDirectoryURL().appendingPathComponent(filename)
    }

    private func builtInAvatarDirectoryURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/Resources/BuiltInAvatars/png", isDirectory: true)
    }

    private func temporaryDirectory(prefix: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "\(prefix)-\(UUID().uuidString)",
            isDirectory: true
        )
    }
}
