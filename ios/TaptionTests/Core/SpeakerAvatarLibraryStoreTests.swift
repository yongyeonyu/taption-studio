import Foundation
import ImageIO
import Testing
import UIKit
@testable import Taption

@Suite(.serialized)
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
        #expect(SpeakerAvatarBuiltInPacks.ownerCat.displayName == "Hwa-rang")
        #expect(SpeakerAvatarBuiltInPacks.ownerCatOrange.category == .animal)
        #expect(
            SpeakerAvatarBuiltInPacks.ownerCatOrange.character.characterID
                == "owner-cat-orange"
        )
        #expect(SpeakerAvatarBuiltInPacks.ownerCatOrange.displayName == "Chun-Hyang")
        #expect(SpeakerAvatarBuiltInPacks.ownerCatBrown.category == .animal)
        #expect(
            SpeakerAvatarBuiltInPacks.ownerCatBrown.character.characterID
                == "owner-cat-brown"
        )
        #expect(SpeakerAvatarBuiltInPacks.ownerCatBrown.displayName == "Yun-Bok")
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

    @Test func downloadableReferenceTemplateHasExactGridCirclesAndTransparency() throws {
        let data = try #require(SpeakerAvatarReferenceTemplate.pngData())
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 1_800)
        #expect(image.height == 1_800)
        #expect(image.alphaInfo != .none)
        #expect(image.alphaInfo != .noneSkipFirst)
        #expect(image.alphaInfo != .noneSkipLast)

        let pixels = try rgbaPixels(of: image)
        let bytesPerRow = image.width * 4
        func alpha(x: Int, y: Int) -> UInt8 {
            pixels[(y * bytesPerRow) + (x * 4) + 3]
        }

        #expect(alpha(x: 180, y: 180) == 0)
        #expect((120...136).contains(alpha(x: 360, y: 90)))
        #expect(alpha(x: 361, y: 90) == 0)
        #expect(alpha(x: 180, y: 1) > 0)
        #expect((120...200).contains(alpha(x: 720, y: 450)))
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
                #expect(validated.occupiedTiles == Array(1...25))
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

    @Test func validatorDetectsOnlyPopulatedTilesAndRequiresTalkingTileOne() throws {
        let partial = try SpeakerAvatarPackValidator.validate(
            data: sparseSheetData(tiles: [1, 7, 25]),
            kind: .talking
        )
        #expect(partial.occupiedTiles == [1, 7, 25])

        #expect(throws: SpeakerAvatarPackValidationError.missingRequiredTile(.talking, tile: 1)) {
            try SpeakerAvatarPackValidator.validate(
                data: sparseSheetData(tiles: [2]),
                kind: .talking
            )
        }

        let blankExpression = try SpeakerAvatarPackValidator.transparentExpressionSheet()
        #expect(blankExpression.occupiedTiles.isEmpty)
    }

    @Test func validatorRejectsWrongDimensionsFromMetadataBeforeRasterInspection() throws {
        let image = try #require(solidImage(red: 0, green: 1, blue: 0))
        let data = try #require(UIImage(cgImage: image).pngData())

        #expect(
            throws: SpeakerAvatarPackValidationError.invalidDimensions(
                .talking,
                width: 4,
                height: 4
            )
        ) {
            try SpeakerAvatarPackValidator.validate(data: data, kind: .talking)
        }
    }

    @Test func legacyManifestWithoutTileListsDefaultsToCompletePack() throws {
        let manifest = SpeakerAvatarPackManifest(
            character: SpeakerAvatarCharacterReference(
                characterID: "legacy",
                versionID: "1",
                isImported: true
            ),
            displayName: "Legacy",
            category: .character
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var json = try #require(
            JSONSerialization.jsonObject(with: encoder.encode(manifest)) as? [String: Any]
        )
        json.removeValue(forKey: "talkingTiles")
        json.removeValue(forKey: "expressionTiles")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(
            SpeakerAvatarPackManifest.self,
            from: JSONSerialization.data(withJSONObject: json)
        )

        #expect(decoded.capabilities == .complete)
    }

    @Test func ownerCatTalkingFacesAreCenteredAndUseStableScale() throws {
        let ownerCats = [
            SpeakerAvatarBuiltInPacks.ownerCat,
            SpeakerAvatarBuiltInPacks.ownerCatOrange,
            SpeakerAvatarBuiltInPacks.ownerCatBrown
        ]

        for descriptor in ownerCats {
            let kind = SpeakerAvatarPackKind.talking
            let data = try Data(contentsOf: builtInSheetURL(kind, descriptor: descriptor))
            let source = try #require(
                CGImageSourceCreateWithData(data as CFData, nil)
            )
            let sheet = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            var referenceMaximumDimension: Int?

            for tile in 0..<25 {
                let tileImage = try tileImage(from: sheet, tile: tile)
                let geometry = try largestVisibleComponentGeometry(of: tileImage)
                let maximumDimension = max(geometry.width, geometry.height)

                #expect(
                    abs(geometry.centerX - 180) <= 4,
                    "\(descriptor.displayName) talking tile \(tile + 1) face is off center"
                )
                #expect(
                    abs(geometry.centerY - 180) <= 4,
                    "\(descriptor.displayName) talking tile \(tile + 1) face is off center"
                )
                #expect(
                    (320...348).contains(maximumDimension),
                    "\(descriptor.displayName) talking tile \(tile + 1) face is too small"
                )
                if let referenceMaximumDimension {
                    #expect(
                        abs(maximumDimension - referenceMaximumDimension) <= 5,
                        "\(descriptor.displayName) talking tile \(tile + 1) face scale changed"
                    )
                } else {
                    referenceMaximumDimension = maximumDimension
                }
            }
        }
    }

    @Test func ownerCatFaceContourStaysStableAcrossAll150Tiles() throws {
        let ownerCats = [
            SpeakerAvatarBuiltInPacks.ownerCat,
            SpeakerAvatarBuiltInPacks.ownerCatOrange,
            SpeakerAvatarBuiltInPacks.ownerCatBrown
        ]
        var checkedTileCount = 0

        for descriptor in ownerCats {
            var referenceContour: FaceContourSignature?
            var characterTileCount = 0
            for kind in SpeakerAvatarPackKind.allCases {
                let data = try Data(contentsOf: builtInSheetURL(kind, descriptor: descriptor))
                let source = try #require(
                    CGImageSourceCreateWithData(data as CFData, nil)
                )
                let sheet = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))

                for tile in 0..<25 {
                    let column = tile % SpeakerAvatarPackManifest.gridDimension
                    let row = tile / SpeakerAvatarPackManifest.gridDimension
                    let tileImage = try #require(sheet.cropping(to: CGRect(
                        x: column * SpeakerAvatarPackManifest.tilePixelSize,
                        y: row * SpeakerAvatarPackManifest.tilePixelSize,
                        width: SpeakerAvatarPackManifest.tilePixelSize,
                        height: SpeakerAvatarPackManifest.tilePixelSize
                    )))
                    let contour = try lowerFaceContourSignature(of: tileImage)
                    if let referenceContour {
                        let relativeAreaDifference = abs(
                            Double(contour.area - referenceContour.area)
                        ) / Double(referenceContour.area)
                        #expect(
                            abs(contour.centerX - referenceContour.centerX) <= 15,
                            "\(descriptor.displayName) \(kind) tile \(tile + 1) lower face is off center"
                        )
                        #expect(
                            abs(contour.meanWidth - referenceContour.meanWidth) <= 25,
                            "\(descriptor.displayName) \(kind) tile \(tile + 1) face width changed"
                        )
                        #expect(
                            contour.meanEdgeDifference(from: referenceContour) <= 17,
                            "\(descriptor.displayName) \(kind) tile \(tile + 1) face contour changed"
                        )
                        #expect(
                            relativeAreaDifference <= 0.20,
                            "\(descriptor.displayName) \(kind) tile \(tile + 1) face area changed"
                        )
                    } else {
                        referenceContour = contour
                    }
                    checkedTileCount += 1
                    characterTileCount += 1
                }
            }
            #expect(characterTileCount == 50)
        }
        #expect(checkedTileCount == 150)
    }

    @Test func everyTalkingPackContains25DistinctMotionCombinations() throws {
        for descriptor in SpeakerAvatarBuiltInPacks.all {
            let data = try Data(contentsOf: builtInSheetURL(.talking, descriptor: descriptor))
            let source = try #require(
                CGImageSourceCreateWithData(data as CFData, nil)
            )
            let sheet = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            var uniqueTiles = Set<Data>()

            for tile in 0..<25 {
                let column = tile % SpeakerAvatarPackManifest.gridDimension
                let row = tile / SpeakerAvatarPackManifest.gridDimension
                let tileImage = try #require(sheet.cropping(to: CGRect(
                    x: column * SpeakerAvatarPackManifest.tilePixelSize,
                    y: row * SpeakerAvatarPackManifest.tilePixelSize,
                    width: SpeakerAvatarPackManifest.tilePixelSize,
                    height: SpeakerAvatarPackManifest.tilePixelSize
                )))
                uniqueTiles.insert(Data(try rgbaPixels(of: tileImage)))
            }

            #expect(
                uniqueTiles.count == 25,
                "\(descriptor.displayName) talking pack contains duplicate motion tiles"
            )
        }
    }

    @Test func everyExpressionPackContains25DistinctEmotionTiles() throws {
        for descriptor in SpeakerAvatarBuiltInPacks.all {
            let data = try Data(contentsOf: builtInSheetURL(.expression, descriptor: descriptor))
            let source = try #require(
                CGImageSourceCreateWithData(data as CFData, nil)
            )
            let sheet = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            var uniqueTiles = Set<Data>()

            for tile in 0..<25 {
                let column = tile % SpeakerAvatarPackManifest.gridDimension
                let row = tile / SpeakerAvatarPackManifest.gridDimension
                let tileImage = try #require(sheet.cropping(to: CGRect(
                    x: column * SpeakerAvatarPackManifest.tilePixelSize,
                    y: row * SpeakerAvatarPackManifest.tilePixelSize,
                    width: SpeakerAvatarPackManifest.tilePixelSize,
                    height: SpeakerAvatarPackManifest.tilePixelSize
                )))
                uniqueTiles.insert(Data(try rgbaPixels(of: tileImage)))
            }

            #expect(
                uniqueTiles.count == 25,
                "\(descriptor.displayName) expression pack contains duplicate emotion tiles"
            )
        }
    }

    @Test func everyBuiltInTileStaysInsideThe348PixelArtworkSafeCircle() throws {
        let center = Double(SpeakerAvatarPackManifest.tilePixelSize) / 2
        let safeRadiusSquared = 174.0 * 174.0
        for descriptor in SpeakerAvatarBuiltInPacks.all {
            for kind in SpeakerAvatarPackKind.allCases {
                let data = try Data(contentsOf: builtInSheetURL(kind, descriptor: descriptor))
                let source = try #require(
                    CGImageSourceCreateWithData(data as CFData, nil)
                )
                let sheet = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))

                for tile in 0..<25 {
                    let column = tile % SpeakerAvatarPackManifest.gridDimension
                    let row = tile / SpeakerAvatarPackManifest.gridDimension
                    let tileImage = try #require(sheet.cropping(to: CGRect(
                        x: column * SpeakerAvatarPackManifest.tilePixelSize,
                        y: row * SpeakerAvatarPackManifest.tilePixelSize,
                        width: SpeakerAvatarPackManifest.tilePixelSize,
                        height: SpeakerAvatarPackManifest.tilePixelSize
                    )))
                    let pixels = try rgbaPixels(of: tileImage)
                    let side = SpeakerAvatarPackManifest.tilePixelSize
                    var artworkIsInsideCircle = true
                    for y in 0..<side {
                        for x in 0..<side {
                            guard pixels[((y * side + x) * 4) + 3] > 4 else {
                                continue
                            }
                            let dx = Double(x) + 0.5 - center
                            let dy = Double(y) + 0.5 - center
                            if (dx * dx) + (dy * dy) > safeRadiusSquared {
                                artworkIsInsideCircle = false
                                break
                            }
                        }
                        if !artworkIsInsideCircle { break }
                    }
                    #expect(
                        artworkIsInsideCircle,
                        "\(descriptor.displayName) \(kind) tile \(tile + 1) leaves the safe circle"
                    )
                }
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

    @Test func rasterizingAllTilesDecodesEachSheetResolutionOnce() throws {
        let directory = temporaryDirectory(prefix: "speaker-avatar-sheet-cache")
        defer {
            SpeakerAvatarPackRasterizer.resetDecodedSheetCacheForTests()
            try? FileManager.default.removeItem(at: directory)
        }
        let store = SpeakerAvatarPackStore(baseDirectoryURL: directory)
        let manifest = try store.importPack(
            talkingURL: builtInSheetURL(.talking),
            expressionURL: builtInSheetURL(.expression),
            displayName: "Cached Pack",
            category: .character
        )
        SpeakerAvatarPackRasterizer.resetDecodedSheetCacheForTests()

        for tile in SpeakerAvatarTileSelection.validTileRange {
            #expect(SpeakerAvatarPackRasterizer.image(
                character: manifest.character,
                selection: SpeakerAvatarTileSelection(pack: .talking, tile: tile),
                store: store,
                targetPixelSize: 144
            ) != nil)
        }

        #expect(SpeakerAvatarPackRasterizer.decodedSheetCountForTests == 1)
    }

    @Test func talkingTileOneAloneImportsAsStaticAndBlankRequestsFallBackToRepresentative() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-static-import")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let talkingURL = root.appendingPathComponent("Still.png")
        try sparseSheetData(tiles: [1]).write(to: talkingURL, options: .atomic)
        let store = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let manifest = try store.importPack(
            talkingURL: talkingURL,
            displayName: "Still",
            category: .character
        )
        defer {
            SpeakerAvatarPackCapabilityRegistry.shared.unregister(manifest.character)
        }

        #expect(manifest.talkingTiles == [1])
        #expect(manifest.expressionTiles.isEmpty)
        #expect(!manifest.capabilities.supportsAutomaticTalking)
        #expect(!manifest.capabilities.hasExpressions)
        #expect(store.hasPack(for: manifest.character))

        let representative = try #require(SpeakerAvatarPackRasterizer.image(
            character: manifest.character,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1),
            store: store,
            targetPixelSize: 144
        ))
        let unsupported = try #require(SpeakerAvatarPackRasterizer.image(
            character: manifest.character,
            selection: SpeakerAvatarTileSelection(pack: .expression, tile: 12),
            store: store,
            targetPixelSize: 144
        ))
        #expect(try rgbaPixels(of: representative) == rgbaPixels(of: unsupported))
    }

    @Test func imageSheetWorkspaceCreatesGuideAndNamedBuiltInSheets() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-workspace")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )

        try imageSheetStore.prepareWorkspace()

        let expectedDirectories = [
            imageSheetStore.talkingDirectoryURL,
            imageSheetStore.expressionDirectoryURL,
            imageSheetStore.guideDirectoryURL,
            imageSheetStore.basicDirectoryURL.appendingPathComponent("Talking"),
            imageSheetStore.basicDirectoryURL.appendingPathComponent("Expression")
        ]
        for directory in expectedDirectories {
            var isDirectory: ObjCBool = false
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.path,
                    isDirectory: &isDirectory
                )
            )
            #expect(isDirectory.boolValue)
        }

        let guideURL = imageSheetStore.guideDirectoryURL.appendingPathComponent(
            SpeakerAvatarImageSheetStore.guideFilename
        )
        let guideData = try Data(contentsOf: guideURL)
        #expect(guideData == SpeakerAvatarReferenceTemplate.pngData())
        #expect(
            try Data(contentsOf: imageSheetStore.guideDirectoryURL.appendingPathComponent(
                SpeakerAvatarImageSheetStore.talkingTemplateFilename
            )) == guideData
        )
        #expect(
            try Data(contentsOf: imageSheetStore.guideDirectoryURL.appendingPathComponent(
                SpeakerAvatarImageSheetStore.expressionTemplateFilename
            )) == guideData
        )

        for descriptor in SpeakerAvatarBuiltInPacks.all {
            for kind in SpeakerAvatarPackKind.allCases {
                let directory = imageSheetStore.basicDirectoryURL
                    .appendingPathComponent(kind == .talking ? "Talking" : "Expression")
                let copiedURL = directory.appendingPathComponent(
                    descriptor.displayName + ".png"
                )
                #expect(
                    try Data(contentsOf: copiedURL)
                        == Data(contentsOf: builtInSheetURL(kind, descriptor: descriptor))
                )
            }
        }
        #expect(packStore.importedManifests().isEmpty)
        #expect(!imageSheetStore.basicDirectoryURL.path.hasPrefix(imageSheetStore.rootDirectoryURL.path + "/"))
        #expect(!FileManager.default.fileExists(atPath: imageSheetStore.rootDirectoryURL.appendingPathComponent("BuiltIn").path))
        let visible = try FileManager.default.contentsOfDirectory(atPath: imageSheetStore.rootDirectoryURL.path)
        #expect(Set(visible) == ["Talking", "Expression", "Templates"])
    }

    @Test func imageSheetWorkspacePreservesOldBuiltInCopiesPrivatelyAndKeepsUserSheets() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-private-migration").resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        let publicRoot = root.appendingPathComponent("Avatars")
        let oldBasic = publicRoot.appendingPathComponent("BuiltIn/Talking/custom.png")
        try FileManager.default.createDirectory(at: oldBasic.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("previous-user-modification".utf8).write(to: oldBasic)
        let user = publicRoot.appendingPathComponent("Talking/User.png")
        try FileManager.default.createDirectory(at: user.deletingLastPathComponent(), withIntermediateDirectories: true)
        let userData = try Data(contentsOf: builtInSheetURL(.talking))
        try userData.write(to: user)
        let packStore = SpeakerAvatarPackStore(baseDirectoryURL: root.appendingPathComponent("packs"))
        let store = makeImageSheetStore(root: publicRoot, packStore: packStore)
        try store.prepareWorkspace()
        #expect(!FileManager.default.fileExists(atPath: publicRoot.appendingPathComponent("BuiltIn").path))
        #expect(try Data(contentsOf: store.privateRootDirectoryURL.appendingPathComponent("Legacy/BuiltIn/Talking/custom.png")) == Data("previous-user-modification".utf8))
        #expect(try Data(contentsOf: user) == userData)
        #expect(try store.synchronizeUserPacks().manifests.count == 1)
        try FileManager.default.removeItem(at: publicRoot)
        #expect(FileManager.default.fileExists(atPath: store.basicDirectoryURL.appendingPathComponent("Talking/Tapty.png").path))
        #expect(SpeakerAvatarPackStore.shared.hasPack(for: SpeakerAvatarBuiltInPacks.tapti.character))
        try store.prepareWorkspace()
        #expect(try Data(contentsOf: store.privateRootDirectoryURL.appendingPathComponent("Legacy/BuiltIn/Talking/custom.png")) == Data("previous-user-modification".utf8))
    }

    @Test func imageSheetWorkspaceMigratesLegacyUserPNGsOnceWithoutOverwritingNewFiles() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-migration")
        defer { try? FileManager.default.removeItem(at: root) }
        let legacyRoot = root.appendingPathComponent("Image Sheet", isDirectory: true)
        let legacyTalking = legacyRoot.appendingPathComponent("Talking", isDirectory: true)
        let legacyExpression = legacyRoot.appendingPathComponent("Expression", isDirectory: true)
        let avatarsRoot = root.appendingPathComponent("Avatars", isDirectory: true)
        let avatarsTalking = avatarsRoot.appendingPathComponent("Talking", isDirectory: true)
        try FileManager.default.createDirectory(
            at: legacyTalking,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: legacyExpression,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: avatarsTalking,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: legacyTalking.appendingPathComponent("Not-A-File.png", isDirectory: true),
            withIntermediateDirectories: true
        )
        let legacyTalkingData = try Data(contentsOf: builtInSheetURL(.talking))
        let legacyExpressionData = try Data(contentsOf: builtInSheetURL(.expression))
        let preservedTalkingData = try sparseSheetData(tiles: [1])
        try legacyTalkingData.write(
            to: legacyTalking.appendingPathComponent("Migrated.png"),
            options: .atomic
        )
        try legacyExpressionData.write(
            to: legacyExpression.appendingPathComponent("Migrated.png"),
            options: .atomic
        )
        try legacyTalkingData.write(
            to: legacyTalking.appendingPathComponent("Existing.png"),
            options: .atomic
        )
        try preservedTalkingData.write(
            to: avatarsTalking.appendingPathComponent("Existing.png"),
            options: .atomic
        )
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: avatarsRoot,
            packStore: packStore,
            legacyRoot: legacyRoot
        )

        try imageSheetStore.prepareWorkspace()

        #expect(
            try Data(contentsOf: imageSheetStore.talkingDirectoryURL
                .appendingPathComponent("Migrated.png")) == legacyTalkingData
        )
        #expect(
            try Data(contentsOf: imageSheetStore.expressionDirectoryURL
                .appendingPathComponent("Migrated.png")) == legacyExpressionData
        )
        #expect(
            try Data(contentsOf: imageSheetStore.talkingDirectoryURL
                .appendingPathComponent("Existing.png")) == preservedTalkingData
        )
        #expect(
            FileManager.default.fileExists(
                atPath: legacyTalking.appendingPathComponent("Migrated.png").path
            )
        )
        #expect(
            !FileManager.default.fileExists(
                atPath: imageSheetStore.talkingDirectoryURL
                    .appendingPathComponent("Not-A-File.png").path
            )
        )

        try FileManager.default.removeItem(
            at: imageSheetStore.talkingDirectoryURL.appendingPathComponent("Migrated.png")
        )
        try FileManager.default.removeItem(
            at: imageSheetStore.expressionDirectoryURL.appendingPathComponent("Migrated.png")
        )
        try imageSheetStore.prepareWorkspace()

        #expect(
            !FileManager.default.fileExists(
                atPath: imageSheetStore.talkingDirectoryURL
                    .appendingPathComponent("Migrated.png").path
            )
        )
        #expect(
            !FileManager.default.fileExists(
                atPath: imageSheetStore.expressionDirectoryURL
                    .appendingPathComponent("Migrated.png").path
            )
        )
    }

    @Test func imageSheetSyncReportsTheExactInvalidFilenameAndProblem() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-errors")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )
        try imageSheetStore.prepareWorkspace()

        try Data(contentsOf: builtInSheetURL(.expression)).write(
            to: imageSheetStore.expressionDirectoryURL.appendingPathComponent("Lonely.png"),
            options: .atomic
        )
        try Data("not a png".utf8).write(
            to: imageSheetStore.talkingDirectoryURL.appendingPathComponent("Broken.png"),
            options: .atomic
        )

        let result = try imageSheetStore.synchronizeUserPacks()
        #expect(result.manifests.isEmpty)
        #expect(result.rejectedNames == ["Broken.png", "Lonely.png"])
        #expect(result.rejectedIssues.contains(
            SpeakerAvatarImageSheetSyncIssue(
                filename: "Lonely.png",
                problem: .missingTalkingSheet
            )
        ))
        #expect(result.rejectedIssues.contains(
            SpeakerAvatarImageSheetSyncIssue(
                filename: "Broken.png",
                problem: .validation(.unreadableSheet(.talking))
            )
        ))
    }

    @Test func talkingFilenameRegistersWithoutExpressionAndTalkingDeletionUnregisters() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-sync")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )
        try imageSheetStore.prepareWorkspace()

        let talkingURL = imageSheetStore.talkingDirectoryURL
            .appendingPathComponent("My Cat.png")
        let expressionURL = imageSheetStore.expressionDirectoryURL
            .appendingPathComponent("my cat.PNG")
        try Data(contentsOf: builtInSheetURL(.talking)).write(
            to: talkingURL,
            options: .atomic
        )
        try Data(contentsOf: builtInSheetURL(.expression)).write(
            to: expressionURL,
            options: .atomic
        )

        let first = try imageSheetStore.synchronizeUserPacks()
        let manifest = try #require(first.manifests.first)
        #expect(first.manifests.count == 1)
        #expect(first.rejectedNames.isEmpty)
        #expect(first.rejectedIssues.isEmpty)
        #expect(manifest.displayName == "My Cat")
        #expect(manifest.sourceIdentifier == "image-sheet:my cat")
        #expect(manifest.character.isImported)
        #expect(packStore.hasPack(for: manifest.character))

        let unchanged = try imageSheetStore.synchronizeUserPacks()
        #expect(unchanged.manifests == [manifest])

        try FileManager.default.removeItem(at: expressionURL)
        let withoutExpression = try imageSheetStore.synchronizeUserPacks()
        let staticExpressionManifest = try #require(withoutExpression.manifests.first)
        #expect(withoutExpression.manifests.count == 1)
        #expect(staticExpressionManifest.talkingTiles == Array(1...25))
        #expect(staticExpressionManifest.expressionTiles.isEmpty)
        #expect(staticExpressionManifest.character.characterID == manifest.character.characterID)
        #expect(staticExpressionManifest.character.versionID != manifest.character.versionID)
        #expect(withoutExpression.removedCharacters == [manifest.character])
        #expect(!packStore.hasPack(for: manifest.character))
        #expect(packStore.hasPack(for: staticExpressionManifest.character))

        try FileManager.default.removeItem(at: talkingURL)
        let removed = try imageSheetStore.synchronizeUserPacks()
        #expect(removed.removedCharacters == [staticExpressionManifest.character])
        #expect(!packStore.hasPack(for: staticExpressionManifest.character))
    }

    @Test func sameNamedImageSheetContentCreatesAnImmutableCharacterVersion() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-version")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )
        try imageSheetStore.prepareWorkspace()
        let talkingURL = imageSheetStore.talkingDirectoryURL
            .appendingPathComponent("Same Name.png")
        try sparseSheetData(tiles: [1]).write(to: talkingURL, options: .atomic)

        let first = try #require(
            imageSheetStore.synchronizeUserPacks().manifests.first
        )
        try sparseSheetData(tiles: [1, 2]).write(to: talkingURL, options: .atomic)
        let secondResult = try imageSheetStore.synchronizeUserPacks()
        let second = try #require(secondResult.manifests.first)

        #expect(first.sourceIdentifier == second.sourceIdentifier)
        #expect(first.character.characterID == second.character.characterID)
        #expect(first.character.versionID != second.character.versionID)
        #expect(first.sourceFingerprint != second.sourceFingerprint)
        #expect(!packStore.hasPack(for: first.character))
        #expect(packStore.hasPack(for: second.character))
    }

    @Test func importerWritesTheSameFilenamePairIntoImageSheetFolders() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-import")
        defer { try? FileManager.default.removeItem(at: root) }
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )

        let manifest = try imageSheetStore.importPack(
            talkingURL: builtInSheetURL(.talking),
            expressionURL: builtInSheetURL(.expression),
            displayName: "My / Avatar"
        )

        #expect(manifest.displayName == "My - Avatar")
        #expect(
            FileManager.default.fileExists(
                atPath: imageSheetStore.talkingDirectoryURL
                    .appendingPathComponent("My - Avatar.png").path
            )
        )
        #expect(
            FileManager.default.fileExists(
                atPath: imageSheetStore.expressionDirectoryURL
                    .appendingPathComponent("My - Avatar.png").path
            )
        )
        #expect(try imageSheetStore.synchronizeUserPacks().manifests == [manifest])
    }

    @Test func importerAcceptsOneTalkingSheetAndDoesNotCreatePublicExpressionFile() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-image-sheet-one-file")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let talkingURL = root.appendingPathComponent("Solo.png")
        try sparseSheetData(tiles: [1]).write(to: talkingURL, options: .atomic)
        let packStore = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let imageSheetStore = makeImageSheetStore(
            root: root.appendingPathComponent("Avatars", isDirectory: true),
            packStore: packStore
        )

        let manifest = try imageSheetStore.importPack(
            talkingURL: talkingURL,
            displayName: "Solo"
        )
        defer {
            SpeakerAvatarPackCapabilityRegistry.shared.unregister(manifest.character)
        }

        #expect(manifest.capabilities == .representativeOnly)
        #expect(
            FileManager.default.fileExists(
                atPath: imageSheetStore.talkingDirectoryURL
                    .appendingPathComponent("Solo.png").path
            )
        )
        #expect(
            !FileManager.default.fileExists(
                atPath: imageSheetStore.expressionDirectoryURL
                    .appendingPathComponent("Solo.png").path
            )
        )
        #expect(try imageSheetStore.synchronizeUserPacks().manifests == [manifest])
    }

    @Test func transitionBlendDoesNotDipOpaqueAvatarAlpha() throws {
        let outgoing = try #require(solidImage(red: 1, green: 0, blue: 0))
        let incoming = try #require(solidImage(red: 0, green: 0, blue: 1))
        let blended = try #require(
            SpeakerAvatarPackRasterizer.blend(
                outgoing: outgoing,
                incoming: incoming,
                progress: 0.5
            )
        )

        #expect(try centerAlpha(of: blended) == 255)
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

    @Test func existingStaticPackRepairsStoredAutomaticModeWithoutChangingSeed() throws {
        let root = temporaryDirectory(prefix: "speaker-avatar-static-repair")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let talkingURL = root.appendingPathComponent("Still.png")
        try sparseSheetData(tiles: [1]).write(to: talkingURL, options: .atomic)
        let store = SpeakerAvatarPackStore(
            baseDirectoryURL: root.appendingPathComponent("packs", isDirectory: true)
        )
        let manifest = try store.importPack(
            talkingURL: talkingURL,
            displayName: "Still",
            category: .character
        )
        defer {
            SpeakerAvatarPackCapabilityRegistry.shared.unregister(manifest.character)
        }
        var configuration = SpeakerAvatarProjectConfiguration.empty.normalized
        configuration.updateBehavior(for: 0) { behavior in
            behavior.character = manifest.character
            behavior.mode = .automatic
            behavior.animationSeed = 99
        }

        let repaired = SpeakerAvatarPackAvailability.repairingMissingPacks(
            in: configuration,
            store: store
        )

        #expect(repaired.missingCharacters.isEmpty)
        #expect(repaired.configuration.behavior(for: 0).mode == .representative)
        #expect(repaired.configuration.behavior(for: 0).animationSeed == 99)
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

    private func makeImageSheetStore(
        root: URL,
        packStore: SpeakerAvatarPackStore,
        legacyRoot: URL? = nil
    ) -> SpeakerAvatarImageSheetStore {
        let builtInDirectory = builtInAvatarDirectoryURL()
        return SpeakerAvatarImageSheetStore(
            rootDirectoryURL: root,
            packStore: packStore,
            legacyRootDirectoryURL: legacyRoot,
            bundledSheetURL: { descriptor, kind in
                let resourceName = kind == .talking
                    ? descriptor.talkingResourceName
                    : descriptor.expressionResourceName
                return builtInDirectory.appendingPathComponent(resourceName + ".png")
            }
        )
    }

    private func solidImage(red: CGFloat, green: CGFloat, blue: CGFloat) -> CGImage? {
        guard let context = CGContext(
            data: nil,
            width: 4,
            height: 4,
            bitsPerComponent: 8,
            bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        return context.makeImage()
    }

    private func sparseSheetData(tiles: Set<Int>) throws -> Data {
        let side = SpeakerAvatarPackManifest.sheetPixelSize
        let tileSide = SpeakerAvatarPackManifest.tilePixelSize
        let context = try #require(CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ))
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(CGColor(red: 0.9, green: 0.2, blue: 0.4, alpha: 1))
        for tile in tiles where SpeakerAvatarTileSelection.validTileRange.contains(tile) {
            let zeroBased = tile - 1
            let column = zeroBased % SpeakerAvatarPackManifest.gridDimension
            let row = zeroBased / SpeakerAvatarPackManifest.gridDimension
            let quartzRow = SpeakerAvatarPackManifest.gridDimension - 1 - row
            context.fillEllipse(in: CGRect(
                x: column * tileSide + 140,
                y: quartzRow * tileSide + 140,
                width: 80,
                height: 80
            ))
        }
        let image = try #require(context.makeImage())
        return try #require(UIImage(cgImage: image).pngData())
    }

    private func centerAlpha(of image: CGImage) throws -> UInt8 {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        let didRender = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let address = buffer.baseAddress,
                  let context = CGContext(
                    data: address,
                    width: image.width,
                    height: image.height,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                        | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else { return false }
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: image.width, height: image.height)
            )
            return true
        }
        try #require(didRender)
        let centerX = image.width / 2
        let centerY = image.height / 2
        return pixels[(centerY * bytesPerRow) + (centerX * 4) + 3]
    }

    private struct FaceGeometry {
        let centerX: Double
        let centerY: Double
        let width: Int
        let height: Int
        let area: Int
    }

    private struct FaceContourSignature {
        let rows: [Int]
        let leftEdges: [Int]
        let rightEdges: [Int]
        let centerX: Double
        let meanWidth: Double
        let area: Int

        func meanEdgeDifference(from other: FaceContourSignature) -> Double {
            let ownEdges = Dictionary(uniqueKeysWithValues: zip(
                rows,
                zip(leftEdges, rightEdges).map { ($0.0, $0.1) }
            ))
            let otherEdges = Dictionary(uniqueKeysWithValues: zip(
                other.rows,
                zip(other.leftEdges, other.rightEdges).map { ($0.0, $0.1) }
            ))
            let commonRows = Set(rows).intersection(other.rows)
            guard commonRows.count >= 40 else { return .infinity }
            var difference = 0.0
            for row in commonRows {
                guard let own = ownEdges[row], let compared = otherEdges[row] else {
                    continue
                }
                difference += abs(
                    (Double(own.0) - centerX)
                        - (Double(compared.0) - other.centerX)
                )
                difference += abs(
                    (Double(own.1) - centerX)
                        - (Double(compared.1) - other.centerX)
                )
            }
            return difference / Double(commonRows.count * 2)
        }
    }

    private func tileImage(from sheet: CGImage, tile: Int) throws -> CGImage {
        let column = tile % SpeakerAvatarPackManifest.gridDimension
        let row = tile / SpeakerAvatarPackManifest.gridDimension
        return try #require(sheet.cropping(to: CGRect(
            x: column * SpeakerAvatarPackManifest.tilePixelSize,
            y: row * SpeakerAvatarPackManifest.tilePixelSize,
            width: SpeakerAvatarPackManifest.tilePixelSize,
            height: SpeakerAvatarPackManifest.tilePixelSize
        )))
    }

    private func largestVisibleComponentGeometry(of image: CGImage) throws -> FaceGeometry {
        let pixels = try rgbaPixels(of: image)
        var visited = [Bool](repeating: false, count: image.width * image.height)
        var largestGeometry: FaceGeometry?

        func isVisible(_ pixel: Int) -> Bool {
            pixels[(pixel * 4) + 3] > 4
        }

        for y in 0..<image.height {
            for x in 0..<image.width {
                let start = y * image.width + x
                guard !visited[start], isVisible(start) else { continue }
                visited[start] = true
                var queue = [start]
                var cursor = 0
                var minX = x
                var minY = y
                var maxX = x
                var maxY = y

                while cursor < queue.count {
                    let pixel = queue[cursor]
                    cursor += 1
                    let pixelX = pixel % image.width
                    let pixelY = pixel / image.width
                    minX = min(minX, pixelX)
                    minY = min(minY, pixelY)
                    maxX = max(maxX, pixelX)
                    maxY = max(maxY, pixelY)

                    for offsetY in -1...1 {
                        for offsetX in -1...1 where offsetX != 0 || offsetY != 0 {
                            let nextX = pixelX + offsetX
                            let nextY = pixelY + offsetY
                            guard nextX >= 0, nextX < image.width,
                                  nextY >= 0, nextY < image.height else {
                                continue
                            }
                            let next = nextY * image.width + nextX
                            guard !visited[next], isVisible(next) else { continue }
                            visited[next] = true
                            queue.append(next)
                        }
                    }
                }

                let geometry = FaceGeometry(
                    centerX: Double(minX + maxX + 1) / 2,
                    centerY: Double(minY + maxY + 1) / 2,
                    width: maxX - minX + 1,
                    height: maxY - minY + 1,
                    area: queue.count
                )
                if largestGeometry == nil || geometry.area > largestGeometry!.area {
                    largestGeometry = geometry
                }
            }
        }
        return try #require(largestGeometry)
    }

    private func lowerFaceContourSignature(
        of image: CGImage
    ) throws -> FaceContourSignature {
        let pixels = try rgbaPixels(of: image)
        var rows: [Int] = []
        var leftEdges: [Int] = []
        var rightEdges: [Int] = []
        var area = 0

        // Bitmap rows are bottom-up. This fixed band covers the cheeks and
        // chin, excluding effects plus the permitted ear/whisker movement.
        for y in 40..<180 {
            let center = image.width / 2
            func isFaceBody(_ x: Int) -> Bool {
                var visibleRows = 0
                for offsetY in -3...3 {
                    let candidateY = y + offsetY
                    guard candidateY >= 0, candidateY < image.height else { continue }
                    if pixels[((candidateY * image.width + x) * 4) + 3] > 4 {
                        visibleRows += 1
                    }
                }
                return visibleRows >= 5
            }
            guard isFaceBody(center) else { continue }
            var left = center
            var right = center
            while left > 0, isFaceBody(left - 1) { left -= 1 }
            while right + 1 < image.width, isFaceBody(right + 1) { right += 1 }
            guard right - left >= 80 else { continue }
            rows.append(y)
            leftEdges.append(left)
            rightEdges.append(right)
            area += right - left + 1
        }
        try #require(leftEdges.count >= 40)

        let centers = zip(leftEdges, rightEdges).map { pair in
            Double(pair.0 + pair.1 + 1) / 2
        }
        let widths = zip(leftEdges, rightEdges).map { pair in
            Double(pair.1 - pair.0 + 1)
        }
        return FaceContourSignature(
            rows: rows,
            leftEdges: leftEdges,
            rightEdges: rightEdges,
            centerX: centers.reduce(0, +) / Double(centers.count),
            meanWidth: widths.reduce(0, +) / Double(widths.count),
            area: area
        )
    }

    private func rgbaPixels(of image: CGImage) throws -> [UInt8] {
        let bytesPerRow = image.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * image.height)
        let didRender = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let address = buffer.baseAddress,
                  let context = CGContext(
                      data: address,
                      width: image.width,
                      height: image.height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                          | CGBitmapInfo.byteOrder32Big.rawValue
                  ) else { return false }
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: image.width, height: image.height)
            )
            return true
        }
        try #require(didRender)
        return pixels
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
